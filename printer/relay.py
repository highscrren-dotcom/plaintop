#!/usr/bin/env python3
"""Local HTTP relay for Bambu Lab 3D printers (pure Python 3 stdlib).

Bridges read-only local printer channels to http://127.0.0.1:8789 for the
org.s1dd1.plainprinter Plasma 6 plasmoid (and any local client):
  - MQTTS (:8883) — single persistent connection with pushall + delta merge
  - Camera (:6000 for P1/A1, RTSPS :322 via optional ffmpeg for X1/H2D) —
    strictly on-demand, at most one active socket, closed after idle timeout
  - Implicit FTPS (:990) — background extractor for Metadata/plate_1.png
    with persistent disk cache so each .3mf is downloaded at most once

Secrets live exclusively in ~/.config/plainprinter/relay.env (mode 0600) or
process environment overrides and are never returned over HTTP or logged.
"""
import ftplib
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import io
import ipaddress
import json
import os
from pathlib import Path
import re
import shutil
import signal
import socket
import ssl
import struct
import subprocess
import sys
import threading
import time
from urllib.parse import urlparse
import zipfile

DEFAULT_ENV_PATH = Path.home() / ".config" / "plainprinter" / "relay.env"
DEFAULT_CACHE_DIR = Path.home() / ".cache" / "plainprinter"

MAX_CAMERA_FRAME_BYTES = 8 * 1024 * 1024
MAX_3MF_BYTES = 50 * 1024 * 1024
MAX_PLATE_PNG_BYTES = 16 * 1024 * 1024
MAX_PLATE_CACHE_FILES = 32
MAX_MQTT_REMAINING_LENGTH = 268_435_455

MODEL_PROFILES = {
    "00M": {"model": "X1C", "camera": "rtsps", "has_chamber_sensor": True, "has_aux_fan": True, "has_chamber_fan": True, "nozzle_max": 300, "bed_max": 110},
    "00W": {"model": "X1", "camera": "rtsps", "has_chamber_sensor": True, "has_aux_fan": True, "has_chamber_fan": True, "nozzle_max": 300, "bed_max": 110},
    "03W": {"model": "X1E", "camera": "rtsps", "has_chamber_sensor": True, "has_aux_fan": True, "has_chamber_fan": True, "nozzle_max": 320, "bed_max": 120},
    "01S": {"model": "P1P", "camera": "bambu_jpeg", "has_chamber_sensor": False, "has_aux_fan": False, "has_chamber_fan": False, "nozzle_max": 300, "bed_max": 100},
    "01P": {"model": "P1S", "camera": "bambu_jpeg", "has_chamber_sensor": False, "has_aux_fan": True, "has_chamber_fan": True, "nozzle_max": 300, "bed_max": 100},
    "030": {"model": "A1 mini", "camera": "bambu_jpeg", "has_chamber_sensor": False, "has_aux_fan": False, "has_chamber_fan": False, "nozzle_max": 300, "bed_max": 80},
    "039": {"model": "A1", "camera": "bambu_jpeg", "has_chamber_sensor": False, "has_aux_fan": False, "has_chamber_fan": False, "nozzle_max": 300, "bed_max": 100},
    "094": {"model": "H2D", "camera": "rtsps", "has_chamber_sensor": True, "has_aux_fan": True, "has_chamber_fan": True, "nozzle_max": 350, "bed_max": 120},
}
FALLBACK_PROFILE = {
    "model": "Bambu Lab",
    "camera": "bambu_jpeg",
    "has_chamber_sensor": False,
    "has_aux_fan": True,
    "has_chamber_fan": True,
    "nozzle_max": 300,
    "bed_max": 100,
}

FAN_P_INDICES = {
    "cooling": 1,
    "aux": 2,
    "chamber": 3,
}

STAGE_NAMES = {
    -1: "",
    0: "",
    1: "Auto bed leveling",
    2: "Heatbed preheating",
    3: "Sweeping XY mech mode",
    4: "Changing filament",
    5: "M400 pause",
    6: "Paused (filament runout)",
    7: "Heating hotend",
    8: "Calibrating extrusion",
    9: "Scanning bed surface",
    10: "Inspecting first layer",
    11: "Identifying build plate",
    12: "Calibrating Micro Lidar",
    13: "Homing toolhead",
    14: "Cleaning nozzle tip",
    15: "Checking extruder temp",
    16: "Paused by user",
    17: "Paused (front cover open)",
    18: "Calibrating Micro Lidar",
    19: "Calibrating extrusion flow",
    20: "Paused (nozzle temp error)",
    21: "Paused (heatbed temp error)",
    22: "Filament unloading",
    23: "Paused (step loss)",
    24: "Filament loading",
    25: "Calibrating motor noise",
    26: "Paused (AMS lost)",
    27: "Paused (heat break fan)",
    28: "Paused (chamber temp)",
    29: "Cooling chamber",
    30: "Paused by G-code",
    31: "Motor noise showoff",
    32: "Nozzle wrapping check",
    33: "Paused (cutter error)",
    34: "Paused (first layer error)",
    35: "Paused (nozzle clog)",
    255: "",
}

SPEED_NAMES = {
    1: "Silent",
    2: "Standard",
    3: "Sport",
    4: "Ludicrous",
}

HMS_SEVERITY = {
    1: "fatal",
    2: "serious",
    3: "common",
    4: "info",
}

HMS_MODULES = {
    0x0300: "MC",
    0x0500: "AP",
    0x0700: "AMS",
    0x0C00: "XCam",
    0x1200: "AMS Slot",
}

CONNACK_REASONS = {
    1: "unsupported protocol version",
    2: "client identifier rejected",
    3: "server unavailable",
    4: "bad username or password",
    5: "not authorized",
}

WIFI_DBM_RE = re.compile(r"(-?\d+)")
HEX6_RE = re.compile(r"^[0-9A-Fa-f]{6}$")
URL_CRED_RE = re.compile(r"(://[^/@:\s]+:)([^/@\s]+)(@)")


# ── Configuration, profiles, and redaction ────────────────────────────────────

def load_env_file(path):
    """Parse KEY=VALUE entries from a dotenv-style file without mutating os.environ."""
    env_path = Path(path).expanduser()
    if not env_path.is_file():
        return {}
    result = {}
    for raw_line in env_path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("export "):
            line = line[len("export "):].lstrip()
        if "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        if not key:
            continue
        val = val.strip()
        if len(val) >= 2 and val[0] == val[-1] and val[0] in ("'", '"'):
            val = val[1:-1]
        result[key] = val
    return result


def _parse_int(raw, default, lo=None, hi=None):
    try:
        val = int(str(raw).strip())
    except (TypeError, ValueError, AttributeError):
        val = default
    if lo is not None:
        val = max(lo, val)
    if hi is not None:
        val = min(hi, val)
    return val


def _parse_bool(raw, default=False):
    if raw is None or str(raw).strip() == "":
        return default
    return str(raw).strip().lower() in ("1", "true", "yes", "on")


def resolve_profile(serial="", model_override="auto"):
    """Select Bambu Lab capability profile from explicit override or serial prefix."""
    ov = (model_override or "").strip().lower()
    if ov and ov != "auto":
        norm = ov.replace("_", " ").replace("-", " ")
        for prof in MODEL_PROFILES.values():
            if prof["model"].lower() == norm:
                return dict(prof)
    prefix = (serial or "").strip().upper()[:3]
    if prefix in MODEL_PROFILES:
        return dict(MODEL_PROFILES[prefix])
    return dict(FALLBACK_PROFILE)


def sanitize_bind_host(host, allow_control=False):
    """Restrict HTTP bind address to loopback/private LAN/WG when control is enabled."""
    raw = str(host or "").strip() or "127.0.0.1"
    if not allow_control:
        return raw
    if raw.lower() == "localhost":
        return "127.0.0.1"
    try:
        addr = ipaddress.ip_address(raw)
    except ValueError:
        _log_err(f"Refusing non-IP bind host {raw!r} with control enabled; falling back to 127.0.0.1")
        return "127.0.0.1"
    if addr.is_unspecified or not (addr.is_loopback or addr.is_private):
        _log_err(f"Refusing non-LAN bind host {raw!r} with control enabled; falling back to 127.0.0.1")
        return "127.0.0.1"
    return raw


def load_config(env_path=None, environ=None):
    """Build runtime config from env file overlaid with process environment."""
    proc_env = os.environ if environ is None else environ
    target_env = Path(env_path or proc_env.get("PRINTER_ENV_FILE") or DEFAULT_ENV_PATH).expanduser()
    merged = load_env_file(target_env)
    for key in (
        "PRINTER_HOST",
        "PRINTER_ACCESS_CODE",
        "PRINTER_SERIAL",
        "PRINTER_NAME",
        "PRINTER_MODEL",
        "PRINTER_RELAY_HOST",
        "PRINTER_RELAY_PORT",
        "PRINTER_MQTT_PORT",
        "PRINTER_CAMERA_PORT",
        "PRINTER_FTPS_PORT",
        "PRINTER_CAMERA_MODE",
        "PRINTER_CAMERA_IDLE_SEC",
        "PRINTER_FTPS_ENABLED",
        "PRINTER_PUSHALL_INTERVAL_SEC",
        "PRINTER_ALLOW_CONTROL",
        "PRINTER_CACHE_DIR",
    ):
        if key in proc_env and proc_env[key] != "":
            merged[key] = proc_env[key]

    cam_mode = merged.get("PRINTER_CAMERA_MODE", "auto").strip().lower()
    if cam_mode not in ("auto", "bambu_jpeg", "rtsps", "off"):
        cam_mode = "auto"

    allow_control = _parse_bool(merged.get("PRINTER_ALLOW_CONTROL"), False)
    relay_host = sanitize_bind_host(merged.get("PRINTER_RELAY_HOST", "127.0.0.1"), allow_control)

    return {
        "env_path": str(target_env),
        "host": merged.get("PRINTER_HOST", "192.168.1.53").strip(),
        "access_code": merged.get("PRINTER_ACCESS_CODE", "").strip(),
        "serial": merged.get("PRINTER_SERIAL", "").strip(),
        "name": merged.get("PRINTER_NAME", "").strip(),
        "model_override": merged.get("PRINTER_MODEL", "auto").strip(),
        "relay_host": relay_host,
        "relay_port": _parse_int(merged.get("PRINTER_RELAY_PORT"), 8789, 1, 65535),
        "mqtt_port": _parse_int(merged.get("PRINTER_MQTT_PORT"), 8883, 1, 65535),
        "camera_port": _parse_int(merged.get("PRINTER_CAMERA_PORT"), 6000, 1, 65535),
        "ftps_port": _parse_int(merged.get("PRINTER_FTPS_PORT"), 990, 1, 65535),
        "camera_mode": cam_mode,
        "camera_idle_sec": _parse_int(merged.get("PRINTER_CAMERA_IDLE_SEC"), 12, 5, 120),
        "ftps_enabled": _parse_bool(merged.get("PRINTER_FTPS_ENABLED"), True),
        "pushall_interval_sec": _parse_int(merged.get("PRINTER_PUSHALL_INTERVAL_SEC"), 300, 300, 3600),
        "allow_control": allow_control,
        "cache_dir": str(Path(merged.get("PRINTER_CACHE_DIR") or DEFAULT_CACHE_DIR).expanduser()),
    }


def is_configured(cfg):
    code = cfg.get("access_code", "")
    if not (cfg.get("host") and cfg.get("serial") and code):
        return False
    try:
        raw = code.encode("ascii")
    except UnicodeEncodeError:
        return False
    return 1 <= len(raw) <= 32


def mask_serial(serial):
    text = (serial or "").strip()
    if len(text) < 6:
        return "***"
    return f"{text[:3]}***{text[-2:]}"


def sanitize_text(text, access_code="", serial=""):
    out = str(text)
    if access_code:
        out = out.replace(access_code, "[REDACTED]")
    if serial:
        out = out.replace(serial, mask_serial(serial))
    return URL_CRED_RE.sub(r"\1[REDACTED]\3", out)


def _log_err(msg, cfg=None):
    code = cfg.get("access_code", "") if cfg else ""
    serial = cfg.get("serial", "") if cfg else ""
    print(f"[plainprinter-relay] {sanitize_text(msg, code, serial)}", file=sys.stderr, flush=True)


# ── Telemetry normalization ───────────────────────────────────────────────────

def _to_float(val, default=None):
    if val is None or isinstance(val, bool):
        return default
    if isinstance(val, (int, float)):
        return float(val)
    text = str(val).strip()
    if not text:
        return default
    try:
        return float(text)
    except ValueError:
        return default


def _to_int(val, default=None):
    if val is None or isinstance(val, bool):
        return default
    if isinstance(val, int):
        return val
    fval = _to_float(val, None)
    if fval is None:
        return default
    return int(round(fval))


def parse_fan_pct(val):
    """Convert Bambu fan speed (0..15 step scale or 0..100%) to integer percentage."""
    num = _to_int(val, None)
    if num is None:
        return None
    if num <= 0:
        return 0
    if num <= 15:
        return max(0, min(100, round(num * 100 / 15)))
    return max(0, min(100, num))


def _parse_wifi_dbm(raw):
    if raw is None:
        return None
    match = WIFI_DBM_RE.search(str(raw))
    return int(match.group(1)) if match else None


def _parse_color_hex(raw):
    text = str(raw or "").strip().lstrip("#")
    if len(text) >= 8 and text[:8] == "00000000":
        return ""
    if len(text) >= 6 and HEX6_RE.match(text[:6]):
        return f"#{text[:6].upper()}"
    return ""


def _clean_job_name(subtask_name, gcode_file):
    raw = str(subtask_name or "").strip() or str(gcode_file or "").strip()
    if not raw:
        return ""
    name = raw.replace("\\", "/").rsplit("/", 1)[-1]
    for suffix in (".gcode.3mf", ".3mf", ".gcode"):
        if name.lower().endswith(suffix):
            name = name[:-len(suffix)]
            break
    return name


def decode_hms_entry(entry):
    """Decode one Bambu Lab HMS item into formatted code, severity, and module."""
    if not isinstance(entry, dict):
        return None
    attr = _to_int(entry.get("attr"), None)
    code = _to_int(entry.get("code"), None)
    if attr is None or code is None:
        return None
    attr_hi = (attr >> 16) & 0xFFFF
    attr_lo = attr & 0xFFFF
    code_hi = (code >> 16) & 0xFFFF
    code_lo = code & 0xFFFF
    formatted = f"{attr_hi:04X}-{attr_lo:04X}-{code_hi:04X}-{code_lo:04X}"
    severity = HMS_SEVERITY.get(code_hi, "unknown")
    module = HMS_MODULES.get(attr_hi)
    if module is None:
        base_mod = attr_hi & 0xFF00
        module = HMS_MODULES.get(base_mod, f"{attr_hi:04X}")
    return {"code": formatted, "severity": severity, "module": module}


def _normalize_tray(tray, unit_idx=None, tray_now=255):
    if not isinstance(tray, dict):
        return None
    raw_id = _to_int(tray.get("id"), 0)
    if unit_idx is None:
        global_id = raw_id
    else:
        global_id = unit_idx * 4 + raw_id
    tray_type = str(tray.get("tray_type") or "").strip()
    tray_info_idx = str(tray.get("tray_info_idx") or "").strip()
    sub_brand = str(tray.get("tray_sub_brands") or "").strip()
    empty = not tray_type and not tray_info_idx
    remain_raw = _to_int(tray.get("remain"), None)
    if remain_raw is None or remain_raw < 0 or empty:
        remain = None
    else:
        remain = max(0, min(100, remain_raw))
    return {
        "id": raw_id,
        "global_id": global_id,
        "active": (global_id == tray_now) and not empty,
        "empty": empty,
        "type": tray_type,
        "sub_brand": sub_brand,
        "color": "" if empty else _parse_color_hex(tray.get("tray_color")),
        "remain": remain,
    }


def _normalize_ams(raw_print):
    ams_root = raw_print.get("ams")
    tray_now = 255
    units_out = []
    if isinstance(ams_root, dict):
        tray_now = _to_int(ams_root.get("tray_now"), 255)
        raw_units = ams_root.get("ams")
        if isinstance(raw_units, list) and len(raw_units) > 0:
            for idx, unit in enumerate(raw_units):
                if not isinstance(unit, dict):
                    continue
                unit_id = str(unit.get("id", idx))
                unit_idx = _to_int(unit_id, idx)
                hum_lvl = _to_int(unit.get("humidity"), None)
                if hum_lvl is not None and not (1 <= hum_lvl <= 5):
                    hum_lvl = None
                hum_pct_val = _to_float(unit.get("humidity_raw"), None)
                hum_pct = round(hum_pct_val, 1) if (hum_pct_val is not None and hum_pct_val > 0) else None
                temp_val = _to_float(unit.get("temp"), None)
                temp = round(temp_val, 1) if (temp_val is not None and temp_val > 0) else None
                dry_time = _to_int(unit.get("dry_time"), 0)
                if dry_time is None or dry_time < 0:
                    dry_time = 0
                trays_out = []
                for tray in unit.get("tray") or []:
                    norm_t = _normalize_tray(tray, unit_idx=unit_idx, tray_now=tray_now)
                    if norm_t is not None:
                        trays_out.append(norm_t)
                units_out.append({
                    "id": unit_id,
                    "humidity_level": hum_lvl,
                    "humidity_pct": hum_pct,
                    "temp": temp,
                    "dry_time_min": dry_time,
                    "drying": dry_time > 0,
                    "trays": trays_out,
                })
    vt_raw = raw_print.get("vt_tray")
    ext_spool = _normalize_tray(vt_raw, unit_idx=None, tray_now=tray_now) if isinstance(vt_raw, dict) else None
    if ext_spool is not None:
        ext_spool["active"] = (tray_now == 254) and not ext_spool["empty"]
    return {
        "present": len(units_out) > 0,
        "tray_now": tray_now,
        "units": units_out,
    }, ext_spool


def _normalize_light(lights_report):
    if not isinstance(lights_report, list):
        return "unknown"
    for item in lights_report:
        if isinstance(item, dict) and item.get("node") == "chamber_light":
            mode = str(item.get("mode") or "").strip().lower()
            if mode in ("on", "off", "flashing"):
                return mode
    return "unknown"


def normalize_telemetry(raw_print, profile, meta):
    """Transform merged Bambu print JSON into a secret-free normalized status dict."""
    ps = raw_print if isinstance(raw_print, dict) else {}
    conn = meta.get("connection", "offline")
    model = profile.get("model", "Bambu Lab")
    name = (meta.get("name") or "").strip() or f"Bambu {model}"
    has_data = len(ps) > 0

    gcode_state = str(ps.get("gcode_state") or "").strip().upper()
    if not gcode_state:
        gcode_state = "OFFLINE" if conn in ("offline", "unconfigured") else "IDLE"

    stg_cur = _to_int(ps.get("stg_cur"), -1)
    if stg_cur is None:
        stg_cur = -1
    stage_name = STAGE_NAMES.get(stg_cur, f"Stage {stg_cur}")

    subtask_name = str(ps.get("subtask_name") or "").strip()
    gcode_file = str(ps.get("gcode_file") or "").strip()
    job_name = _clean_job_name(subtask_name, gcode_file)

    nozzle_actual = _to_float(ps.get("nozzle_temper"), None)
    nozzle_target = _to_float(ps.get("nozzle_target_temper"), None)
    bed_actual = _to_float(ps.get("bed_temper"), None)
    bed_target = _to_float(ps.get("bed_target_temper"), None)
    chamber_actual = _to_float(ps.get("chamber_temper"), None)
    chamber_target = _to_float(ps.get("chamber_target_temper"), None)
    chamber_supported = bool(profile.get("has_chamber_sensor")) or (
        chamber_target is not None and chamber_target > 0
    )

    fans = {
        "cooling": parse_fan_pct(ps.get("cooling_fan_speed")) if "cooling_fan_speed" in ps else None,
        "aux": parse_fan_pct(ps.get("big_fan1_speed")) if (profile.get("has_aux_fan") and "big_fan1_speed" in ps) else None,
        "chamber": parse_fan_pct(ps.get("big_fan2_speed")) if (profile.get("has_chamber_fan") and "big_fan2_speed" in ps) else None,
        "heatbreak": parse_fan_pct(ps.get("heatbreak_fan_speed")) if "heatbreak_fan_speed" in ps else None,
    }

    spd_lvl = _to_int(ps.get("spd_lvl"), 0)
    spd_mag = _to_int(ps.get("spd_mag"), None)

    print_error = _to_int(ps.get("print_error"), 0) or 0
    hms_list = []
    raw_hms = ps.get("hms")
    if isinstance(raw_hms, list):
        for entry in raw_hms:
            decoded = decode_hms_entry(entry)
            if decoded is not None:
                hms_list.append(decoded)

    wifi_raw = str(ps.get("wifi_signal") or "").strip()
    ams_info, ext_spool = _normalize_ams(ps)

    printer_block = ps.get("printer") if isinstance(ps.get("printer"), dict) else {}
    upgrade_block = ps.get("upgrade_state") if isinstance(ps.get("upgrade_state"), dict) else {}
    new_ver_list = upgrade_block.get("new_ver_list")
    fw_update = bool(upgrade_block.get("force_upgrade")) or (
        isinstance(new_ver_list, list) and len(new_ver_list) > 0
    )

    return {
        "connection": conn,
        "read_only": not bool(meta.get("allow_control", False)),
        "last_seen_ts": float(meta.get("last_seen_ts", 0.0)),
        "updated_ts": float(meta.get("updated_ts", time.time())),
        "has_telemetry": has_data,
        "printer": {
            "name": name,
            "model": model,
            "serial_masked": mask_serial(meta.get("serial", "")),
            "nozzle_diameter": str(ps.get("nozzle_diameter") or "").strip(),
            "nozzle_type": str(ps.get("nozzle_type") or "").strip(),
            "print_hours": _to_int(printer_block.get("print_time"), None),
            "firmware_update": fw_update,
        },
        "job": {
            "state": gcode_state,
            "stage_id": stg_cur,
            "stage_name": stage_name,
            "name": job_name,
            "subtask_name": subtask_name,
            "gcode_file": gcode_file,
            "percent": max(0, min(100, _to_int(ps.get("mc_percent"), 0) or 0)),
            "remaining_min": max(0, _to_int(ps.get("mc_remaining_time"), 0) or 0),
            "layer": max(0, _to_int(ps.get("layer_num"), 0) or 0),
            "total_layers": max(0, _to_int(ps.get("total_layer_num"), 0) or 0),
        },
        "temps": {
            "nozzle": {
                "actual": round(nozzle_actual, 1) if nozzle_actual is not None else None,
                "target": round(nozzle_target, 1) if nozzle_target is not None else None,
            },
            "bed": {
                "actual": round(bed_actual, 1) if bed_actual is not None else None,
                "target": round(bed_target, 1) if bed_target is not None else None,
            },
            "chamber": {
                "actual": round(chamber_actual, 1) if (chamber_supported and chamber_actual is not None) else None,
                "target": round(chamber_target, 1) if (chamber_supported and chamber_target is not None) else None,
                "supported": chamber_supported,
            },
        },
        "mechanics": {
            "fans": fans,
            "speed_level": spd_lvl,
            "speed_mag": spd_mag,
            "speed_name": SPEED_NAMES.get(spd_lvl, ""),
            "light": _normalize_light(ps.get("lights_report")),
        },
        "diagnostics": {
            "wifi_signal": wifi_raw,
            "wifi_dbm": _parse_wifi_dbm(wifi_raw),
            "print_error": print_error,
            "print_error_hex": f"{print_error:08X}" if print_error else "",
            "hms": hms_list,
        },
        "ams": ams_info,
        "external_spool": ext_spool,
        "limits": {
            "nozzle_max": int(profile.get("nozzle_max", 300)),
            "bed_max": int(profile.get("bed_max", 100)),
            "fan_pwm_max": 255,
            "ams_dry_temp_min": 45,
            "ams_dry_temp_max": 65,
            "ams_dry_hours_min": 1,
            "ams_dry_hours_max": 24,
        },
        "camera": dict(meta.get("camera") or {"mode": "off", "available": False, "active": False, "reason": ""}),
        "plate": dict(meta.get("plate") or {"available": False, "loading": False, "etag": "", "job_file": ""}),
    }


def deep_merge_state(base, delta):
    """Recursively merge dict deltas; replace lists and scalars wholesale."""
    out = dict(base)
    for key, value in delta.items():
        if isinstance(value, dict) and isinstance(out.get(key), dict):
            out[key] = deep_merge_state(out[key], value)
        else:
            out[key] = value
    return out


# ── Pure-stdlib MQTT 3.1.1 primitives ─────────────────────────────────────────

def _unverified_tls_context(force_tls12=False):
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    if force_tls12:
        ctx.maximum_version = ssl.TLSVersion.TLSv1_2
    return ctx


def _recv_exact(sock, n):
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise EOFError(f"closed after {len(buf)}/{n} bytes")
        buf.extend(chunk)
    return bytes(buf)


def _encode_remaining_length(length):
    if not (0 <= length <= MAX_MQTT_REMAINING_LENGTH):
        raise ValueError(f"MQTT remaining length out of range: {length}")
    out = bytearray()
    while True:
        byte = length % 128
        length //= 128
        if length > 0:
            byte |= 0x80
        out.append(byte)
        if length == 0:
            break
    return bytes(out)


def _decode_remaining_length(sock):
    multiplier = 1
    value = 0
    for _ in range(4):
        encoded = _recv_exact(sock, 1)[0]
        value += (encoded & 0x7F) * multiplier
        if (encoded & 0x80) == 0:
            return value
        multiplier *= 128
    raise ValueError("malformed MQTT remaining length")


def _encode_mqtt_string(text):
    raw = text.encode("utf-8")
    return struct.pack("!H", len(raw)) + raw


def _build_connect(client_id, username, password, keepalive=60):
    cid = str(client_id)[:23]
    var_hdr = _encode_mqtt_string("MQTT") + bytes([4, 0xC2]) + struct.pack("!H", keepalive)
    payload = _encode_mqtt_string(cid) + _encode_mqtt_string(username) + _encode_mqtt_string(password)
    body = var_hdr + payload
    return bytes([0x10]) + _encode_remaining_length(len(body)) + body


def _build_subscribe(packet_id, topic, qos=0):
    body = struct.pack("!H", packet_id & 0xFFFF) + _encode_mqtt_string(topic) + bytes([qos & 0x03])
    return bytes([0x82]) + _encode_remaining_length(len(body)) + body


def _build_publish(topic, payload_bytes):
    body = _encode_mqtt_string(topic) + bytes(payload_bytes)
    return bytes([0x30]) + _encode_remaining_length(len(body)) + body


def _read_mqtt_packet(sock):
    hdr = _recv_exact(sock, 1)[0]
    rem = _decode_remaining_length(sock)
    return hdr, _recv_exact(sock, rem)


def _parse_publish(hdr, body):
    qos = (hdr >> 1) & 0x03
    topic_len = struct.unpack("!H", body[:2])[0]
    pos = 2 + topic_len
    topic = body[2:pos].decode("utf-8", errors="replace")
    pid = None
    if qos > 0:
        pid = struct.unpack("!H", body[pos:pos + 2])[0]
        pos += 2
    return topic, body[pos:], qos, pid


# ── Shared state store ────────────────────────────────────────────────────────

class RelayState:
    """Thread-safe container for live config, merged telemetry, and status snapshots."""

    def __init__(self, cfg):
        self._lock = threading.Lock()
        self.started_ts = time.time()
        self.cfg = dict(cfg)
        self.profile = resolve_profile(cfg["serial"], cfg["model_override"])
        self.connection = "connecting" if is_configured(cfg) else "unconfigured"
        self.last_seen_ts = 0.0
        self.updated_ts = time.time()
        self.merged_print = {}

    def update_config(self, cfg):
        with self._lock:
            self.cfg = dict(cfg)
            self.profile = resolve_profile(cfg["serial"], cfg["model_override"])
            if not is_configured(cfg):
                self.connection = "unconfigured"
                self.merged_print = {}

    def get_config(self):
        with self._lock:
            return dict(self.cfg)

    def get_profile(self):
        with self._lock:
            return dict(self.profile)

    def set_connection(self, status):
        with self._lock:
            self.connection = status
            self.updated_ts = time.time()

    def merge_payload(self, payload):
        if not isinstance(payload, dict):
            return
        now = time.time()
        with self._lock:
            ps_delta = payload.get("print")
            if isinstance(ps_delta, dict):
                self.merged_print = deep_merge_state(self.merged_print, ps_delta)
            self.connection = "online"
            self.last_seen_ts = now
            self.updated_ts = now

    def get_raw_snapshot(self):
        with self._lock:
            return (
                dict(self.merged_print),
                dict(self.profile),
                dict(self.cfg),
                self.connection,
                self.last_seen_ts,
                self.updated_ts,
            )

    def build_status(self, camera_info, plate_info):
        raw_print, profile, cfg, conn, last_seen, updated = self.get_raw_snapshot()
        return normalize_telemetry(raw_print, profile, {
            "connection": conn,
            "name": cfg.get("name", ""),
            "serial": cfg.get("serial", ""),
            "allow_control": cfg.get("allow_control", False),
            "last_seen_ts": last_seen,
            "updated_ts": updated,
            "camera": camera_info,
            "plate": plate_info,
        })


# ── Workers: MQTT, on-demand Camera, background FTPS Plate Cache ──────────────

class MqttWorker:
    """Single persistent MQTTS :8883 client with pushall throttling and backoff."""

    def __init__(self, state, stop_event):
        self.state = state
        self.stop_event = stop_event
        self._thread = None
        self._cmd_lock = threading.Lock()
        self._pending_cmds = []
        self._inflight = {}
        self._active_actions = set()
        self._recent_actions = {}
        self._seq_counter = 0

    def send_command(self, action_key, payload_builder, verify_fn=None, reply_section="print", timeout=3.5, cooldown_s=0.8):
        """Queue a typed command on the MQTT thread with double-click dedup and report verification."""
        if self.state.get_raw_snapshot()[3] != "online":
            return False, 503, "printer offline", {}
        event = threading.Event()
        now = time.monotonic()
        with self._cmd_lock:
            if action_key in self._active_actions or (now - self._recent_actions.get(action_key, -1e9)) < cooldown_s:
                return False, 409, "command already in progress", {}
            self._seq_counter += 1
            seq = str(self._seq_counter)
            payload = payload_builder(seq)
            entry = {
                "seq": seq,
                "action_key": action_key,
                "payload": payload,
                "reply_section": reply_section,
                "verify_fn": verify_fn,
                "event": event,
                "result": None,
                "reason": "",
                "accepted": False,
                "confirmed": False,
            }
            self._active_actions.add(action_key)
            self._pending_cmds.append(entry)
        try:
            event.wait(timeout=timeout)
        finally:
            with self._cmd_lock:
                self._inflight.pop(seq, None)
                if entry in self._pending_cmds:
                    self._pending_cmds.remove(entry)
                self._active_actions.discard(action_key)
                self._recent_actions[action_key] = time.monotonic()
        res = entry["result"]
        meta = {
            "confirmed": bool(entry["confirmed"]),
            "accepted": bool(entry["accepted"]),
            "sequence_id": seq,
        }
        if res is not None and str(res).strip().lower() in ("fail", "failed", "error"):
            reason = str(entry["reason"] or res).strip()
            return False, 502, f"printer rejected command: {reason}", meta
        return True, 200, "", meta

    def send_job(self, action, timeout=3.5):
        """Pause, resume, or stop the current print job."""
        if action not in ("pause", "resume", "stop"):
            return False, 400, "action must be pause, resume, or stop", {}

        def _verify(ps):
            st = str(ps.get("gcode_state") or "").upper()
            if action == "pause":
                return st == "PAUSE"
            if action == "resume":
                return st in ("RUNNING", "PREPARE")
            return st in ("IDLE", "FAILED", "FINISH")

        return self.send_command(
            action_key="job",
            payload_builder=lambda seq: {"print": {"sequence_id": seq, "command": action}},
            verify_fn=_verify,
            reply_section="print",
            timeout=timeout,
        )

    def send_light(self, mode, timeout=3.5):
        """Turn chamber_light on or off via ledctrl and confirm in lights_report."""
        if mode not in ("on", "off"):
            return False, 400, "mode must be on or off", {}
        return self.send_command(
            action_key="light",
            payload_builder=lambda seq: {
                "system": {
                    "sequence_id": seq,
                    "command": "ledctrl",
                    "led_node": "chamber_light",
                    "led_mode": mode,
                    "led_on_time": 500,
                    "led_off_time": 500,
                    "loop_times": 0,
                    "interval_time": 0,
                }
            },
            verify_fn=lambda ps: _normalize_light(ps.get("lights_report")) == mode,
            reply_section="system",
            timeout=timeout,
        )

    def send_speed(self, level, timeout=3.5):
        """Set print speed profile (1..4)."""
        if not isinstance(level, int) or isinstance(level, bool) or level not in (1, 2, 3, 4):
            return False, 400, "level must be 1..4", {}
        return self.send_command(
            action_key="speed",
            payload_builder=lambda seq: {"print": {"sequence_id": seq, "command": "print_speed", "param": str(level)}},
            verify_fn=lambda ps: _to_int(ps.get("spd_lvl"), 0) == level,
            reply_section="print",
            timeout=timeout,
        )

    def send_temp(self, target, temp, timeout=3.5):
        """Set nozzle or bed target temperature using strictly validated M104/M140."""
        if target not in ("nozzle", "bed"):
            return False, 400, "target must be nozzle or bed", {}
        if not isinstance(temp, int) or isinstance(temp, bool):
            return False, 400, "temp must be an integer", {}
        profile = self.state.get_profile()
        max_temp = int(profile.get("nozzle_max", 300) if target == "nozzle" else profile.get("bed_max", 100))
        if not (0 <= temp <= max_temp):
            return False, 400, f"{target} temp must be 0..{max_temp}", {}
        gcode = f"M104 S{temp}\n" if target == "nozzle" else f"M140 S{temp}\n"
        key = "nozzle_target_temper" if target == "nozzle" else "bed_target_temper"
        return self.send_command(
            action_key=f"temp:{target}",
            payload_builder=lambda seq: {"print": {"sequence_id": seq, "command": "gcode_line", "param": gcode}},
            verify_fn=lambda ps: round(_to_float(ps.get(key), -1)) == temp,
            reply_section="print",
            timeout=timeout,
        )

    def send_fan(self, fan, pwm, timeout=3.5):
        """Set part/aux/chamber fan PWM (0..255) using strictly validated M106."""
        if fan not in FAN_P_INDICES:
            return False, 400, "fan must be cooling, aux, or chamber", {}
        profile = self.state.get_profile()
        if fan == "aux" and not profile.get("has_aux_fan"):
            return False, 400, "aux fan not supported on this model", {}
        if fan == "chamber" and not profile.get("has_chamber_fan"):
            return False, 400, "chamber fan not supported on this model", {}
        if not isinstance(pwm, int) or isinstance(pwm, bool) or not (0 <= pwm <= 255):
            return False, 400, "pwm must be 0..255", {}
        p_idx = FAN_P_INDICES[fan]
        gcode = f"M106 P{p_idx} S{pwm}\n"
        raw_key = {"cooling": "cooling_fan_speed", "aux": "big_fan1_speed", "chamber": "big_fan2_speed"}[fan]
        target_pct = round(pwm * 100 / 255)
        return self.send_command(
            action_key=f"fan:{fan}",
            payload_builder=lambda seq: {"print": {"sequence_id": seq, "command": "gcode_line", "param": gcode}},
            verify_fn=lambda ps: raw_key in ps and abs((parse_fan_pct(ps.get(raw_key)) or 0) - target_pct) <= 7,
            reply_section="print",
            timeout=timeout,
        )

    def send_ams_dry(self, ams_id, mode, temp=55, duration=6, cooling_temp=None, rotate_tray=False, timeout=3.5):
        """Start or stop AMS 2 Pro filament drying with strict temperature/duration bounds."""
        if not isinstance(ams_id, int) or isinstance(ams_id, bool) or not (0 <= ams_id <= 3):
            return False, 400, "ams_id must be 0..3", {}
        if not isinstance(mode, int) or isinstance(mode, bool) or mode not in (0, 1):
            return False, 400, "mode must be 0 or 1", {}
        if not isinstance(rotate_tray, bool):
            return False, 400, "rotate_tray must be boolean", {}
        raw_print = self.state.get_raw_snapshot()[0]
        ams_units = ((raw_print.get("ams") or {}).get("ams")) if isinstance(raw_print.get("ams"), dict) else None
        connected_ids = {_to_int(u.get("id"), -1) for u in (ams_units or []) if isinstance(u, dict)}
        if ams_id not in connected_ids:
            return False, 400, "AMS unit not connected", {}
        if mode == 1:
            if not isinstance(temp, int) or isinstance(temp, bool) or not (45 <= temp <= 65):
                return False, 400, "drying temp must be 45..65", {}
            if not isinstance(duration, int) or isinstance(duration, bool) or not (1 <= duration <= 24):
                return False, 400, "drying duration must be 1..24 hours", {}
            if cooling_temp is None:
                cooling_temp = min(45, temp)
            if not isinstance(cooling_temp, int) or isinstance(cooling_temp, bool) or not (35 <= cooling_temp <= temp):
                return False, 400, f"cooling_temp must be 35..{temp}", {}
            dry_temp = temp
            dry_cool = cooling_temp
            dry_hours = duration
        else:
            dry_temp = 0
            dry_cool = 0
            dry_hours = 0

        def _verify(ps):
            ams_blk = ps.get("ams") if isinstance(ps.get("ams"), dict) else {}
            for unit in ams_blk.get("ams") or []:
                if isinstance(unit, dict) and _to_int(unit.get("id"), -1) == ams_id:
                    dt = _to_int(unit.get("dry_time"), 0) or 0
                    return dt > 0 if mode == 1 else dt == 0
            return False

        return self.send_command(
            action_key=f"ams_dry:{ams_id}",
            payload_builder=lambda seq: {
                "print": {
                    "sequence_id": seq,
                    "command": "ams_filament_drying",
                    "ams_id": ams_id,
                    "mode": mode,
                    "temp": dry_temp,
                    "cooling_temp": dry_cool,
                    "duration": dry_hours,
                    "humidity": 0,
                    "rotate_tray": bool(rotate_tray),
                }
            },
            verify_fn=_verify,
            reply_section="print",
            timeout=timeout,
        )

    def start(self):
        if self._thread is not None and self._thread.is_alive():
            return
        self._thread = threading.Thread(target=self._run, name="mqtt-worker", daemon=True)
        self._thread.start()

    def _run(self):
        backoff = 2.0
        while not self.stop_event.is_set():
            cfg = load_config(self.state.get_config().get("env_path"))
            self.state.update_config(cfg)
            if not is_configured(cfg):
                self.state.set_connection("unconfigured")
                self.stop_event.wait(5.0)
                continue

            connected_once = False
            try:
                connected_once = self._session(cfg)
            except Exception as exc:
                if not self.stop_event.is_set():
                    _log_err(f"MQTT disconnected: {exc}", cfg)
            if self.stop_event.is_set():
                break
            self.state.set_connection("offline")
            if connected_once:
                backoff = 2.0
            self.stop_event.wait(backoff)
            backoff = min(60.0, backoff * 2.0)

    def _session(self, cfg):
        serial = cfg["serial"]
        report_topic = f"device/{serial}/report"
        request_topic = f"device/{serial}/request"
        ctx = _unverified_tls_context()
        raw_sock = socket.create_connection((cfg["host"], cfg["mqtt_port"]), timeout=10.0)
        tls_sock = ctx.wrap_socket(raw_sock, server_hostname=None)
        connected = False
        try:
            tls_sock.settimeout(10.0)
            client_id = f"pp-relay-{os.getpid() & 0xFFFF:04x}"
            tls_sock.sendall(_build_connect(client_id, "bblp", cfg["access_code"], keepalive=60))
            hdr, body = _read_mqtt_packet(tls_sock)
            if (hdr >> 4) != 2 or len(body) < 2:
                raise RuntimeError(f"unexpected CONNACK type {hdr >> 4}")
            if body[1] != 0:
                reason = CONNACK_REASONS.get(body[1], f"code {body[1]}")
                raise RuntimeError(f"CONNACK rejected: {reason}")

            tls_sock.sendall(_build_subscribe(1, report_topic, qos=0))
            sub_deadline = time.monotonic() + 10.0
            suback = False
            while not suback and not self.stop_event.is_set():
                rem = sub_deadline - time.monotonic()
                if rem <= 0:
                    raise TimeoutError("timed out waiting for SUBACK")
                tls_sock.settimeout(rem)
                hdr, body = _read_mqtt_packet(tls_sock)
                ptype = hdr >> 4
                if ptype == 9 and len(body) >= 3:
                    if body[2] == 0x80:
                        raise RuntimeError("SUBSCRIBE rejected (0x80)")
                    suback = True
                elif ptype == 3:
                    self._handle_publish(tls_sock, hdr, body)

            connected = True
            self.state.set_connection("online")
            pushall_pkt = _build_publish(
                request_topic,
                json.dumps({"pushing": {"sequence_id": "0", "command": "pushall"}}).encode("utf-8"),
            )
            tls_sock.sendall(pushall_pkt)
            last_pushall = time.monotonic()
            last_ping = time.monotonic()
            last_rx = time.monotonic()
            push_interval = cfg["pushall_interval_sec"]

            while not self.stop_event.is_set():
                now = time.monotonic()
                if now - last_rx > 75.0:
                    raise TimeoutError("broker silent > 75s")
                if now - last_ping >= 30.0:
                    tls_sock.sendall(b"\xc0\x00")
                    last_ping = now
                if now - last_pushall >= push_interval:
                    tls_sock.sendall(pushall_pkt)
                    last_pushall = now
                with self._cmd_lock:
                    to_send = self._pending_cmds[:]
                    self._pending_cmds.clear()
                    for entry in to_send:
                        self._inflight[entry["seq"]] = entry
                for entry in to_send:
                    cmd_payload = json.dumps(entry["payload"]).encode("utf-8")
                    tls_sock.sendall(_build_publish(request_topic, cmd_payload))
                tls_sock.settimeout(0.25)
                try:
                    hdr, body = _read_mqtt_packet(tls_sock)
                except (socket.timeout, TimeoutError):
                    continue
                last_rx = time.monotonic()
                ptype = hdr >> 4
                if ptype == 3:
                    self._handle_publish(tls_sock, hdr, body)
                elif ptype == 13:
                    continue
        finally:
            with self._cmd_lock:
                for entry in list(self._pending_cmds) + list(self._inflight.values()):
                    entry["result"] = "fail"
                    entry["reason"] = "disconnected"
                    entry["event"].set()
                self._pending_cmds.clear()
                self._inflight.clear()
            try:
                tls_sock.sendall(b"\xe0\x00")
            except OSError:
                pass
            try:
                tls_sock.close()
            except OSError:
                pass
        return connected

    def _handle_publish(self, sock, hdr, body):
        _topic, payload, qos, pid = _parse_publish(hdr, body)
        if qos == 1 and pid is not None:
            sock.sendall(struct.pack("!BBH", 0x40, 2, pid))
        try:
            decoded = json.loads(payload.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            return
        if not isinstance(decoded, dict):
            return
        self.state.merge_payload(decoded)
        merged_print = self.state.get_raw_snapshot()[0]
        with self._cmd_lock:
            inflight_items = list(self._inflight.items())
        for seq, entry in inflight_items:
            sec = decoded.get(entry.get("reply_section", "print"))
            if isinstance(sec, dict) and str(sec.get("sequence_id") or "") == seq:
                if "result" in sec:
                    res_val = str(sec.get("result") or "").strip().lower()
                    if res_val in ("fail", "failed", "error"):
                        entry["result"] = "fail"
                        entry["reason"] = str(sec.get("reason") or res_val)
                        with self._cmd_lock:
                            self._inflight.pop(seq, None)
                        entry["event"].set()
                        continue
                    if res_val == "success":
                        entry["accepted"] = True
                        entry["result"] = "success"
                elif sec.get("command") == entry.get("payload", {}).get(entry.get("reply_section", "print"), {}).get("command"):
                    if "reason" in sec and sec.get("reason") and str(sec.get("reason")).strip().lower() != "success":
                        entry["result"] = "fail"
                        entry["reason"] = str(sec.get("reason"))
                        with self._cmd_lock:
                            self._inflight.pop(seq, None)
                        entry["event"].set()
                        continue
                    if sec.get("msg") not in (None, 0, "0"):
                        entry["result"] = "fail"
                        entry["reason"] = f"msg {sec.get('msg')}"
                        with self._cmd_lock:
                            self._inflight.pop(seq, None)
                        entry["event"].set()
                        continue
                    entry["accepted"] = True
                    entry["result"] = "success"

            verify_fn = entry.get("verify_fn")
            if verify_fn is not None:
                try:
                    matched = bool(verify_fn(merged_print))
                except Exception:
                    matched = False
                if matched:
                    entry["confirmed"] = True
                    entry["result"] = entry["result"] or "success"
                    with self._cmd_lock:
                        self._inflight.pop(seq, None)
                    entry["event"].set()
            elif entry["accepted"]:
                with self._cmd_lock:
                    self._inflight.pop(seq, None)
                entry["event"].set()


def _build_camera_auth(access_code):
    code_bytes = access_code.encode("ascii")
    return (
        struct.pack("<IIII", 0x40, 0x3000, 0, 0)
        + b"bblp".ljust(32, b"\x00")
        + code_bytes.ljust(32, b"\x00")
    )


def _read_camera_frame(sock, max_size=MAX_CAMERA_FRAME_BYTES):
    header = struct.unpack("<IIII", _recv_exact(sock, 16))
    size = header[0]
    if size == 0 or size > max_size:
        raise ValueError(f"invalid camera frame size: {size}")
    payload = _recv_exact(sock, size)
    return payload


class CameraManager:
    """Strictly on-demand single-connection camera snapshot manager."""

    def __init__(self, state, stop_event, frame_fetcher=None):
        self.state = state
        self.stop_event = stop_event
        self._frame_fetcher = frame_fetcher
        self._cond = threading.Condition()
        self._frame = None
        self._frame_ts = 0.0
        self._frame_seq = 0
        self._last_demand = 0.0
        self._worker = None
        self._last_error = ""
        self._last_rtsps_attempt = 0.0

    def _effective_mode(self):
        cfg = self.state.get_config()
        prof = self.state.get_profile()
        mode = cfg.get("camera_mode", "auto")
        if mode == "auto":
            return prof.get("camera", "bambu_jpeg")
        return mode

    def status_info(self):
        cfg = self.state.get_config()
        mode = self._effective_mode()
        with self._cond:
            active = self._worker is not None and self._worker.is_alive()
            last_err = self._last_error
        if mode == "off":
            return {"mode": "off", "available": False, "active": False, "reason": "disabled"}
        if not is_configured(cfg):
            return {"mode": mode, "available": False, "active": False, "reason": "unconfigured"}
        if mode == "rtsps" and shutil.which("ffmpeg") is None and self._frame_fetcher is None:
            return {"mode": "rtsps", "available": False, "active": False, "reason": "ffmpeg required for RTSPS"}
        return {"mode": mode, "available": True, "active": active, "reason": last_err}

    def get_snapshot(self, timeout=5.0):
        """Return fresh JPEG bytes (<= 4s old), starting the single worker on demand."""
        cfg = self.state.get_config()
        mode = self._effective_mode()
        if mode == "off":
            return None, "camera disabled"
        if not is_configured(cfg):
            return None, "printer unconfigured"
        if mode == "rtsps":
            return self._get_rtsps_snapshot(cfg, timeout)

        now = time.monotonic()
        with self._cond:
            self._last_demand = now
            if self._frame is not None and (now - self._frame_ts) < 4.0:
                return self._frame, ""
            prev_seq = self._frame_seq
            if self._worker is None or not self._worker.is_alive():
                self._worker = threading.Thread(target=self._run_worker, name="camera-worker", daemon=True)
                self._worker.start()
            deadline = time.monotonic() + timeout
            while self._frame_seq == prev_seq and not self.stop_event.is_set():
                rem = deadline - time.monotonic()
                if rem <= 0:
                    break
                self._cond.wait(timeout=rem)
            if self._frame is not None and (time.monotonic() - self._frame_ts) < 15.0:
                return self._frame, ""
            return None, self._last_error or "camera timeout"

    def _get_rtsps_snapshot(self, cfg, timeout):
        now = time.monotonic()
        with self._cond:
            if self._frame is not None and (now - self._frame_ts) < 4.0:
                return self._frame, ""
            if (now - self._last_rtsps_attempt) < 2.0:
                return self._frame, self._last_error
            self._last_rtsps_attempt = now
        if self._frame_fetcher is not None:
            data = self._frame_fetcher(cfg)
            if data:
                with self._cond:
                    self._frame = data
                    self._frame_ts = time.monotonic()
                    self._frame_seq += 1
                    self._last_error = ""
                return data, ""
            return None, "camera unavailable"
        ffmpeg = shutil.which("ffmpeg")
        if not ffmpeg:
            with self._cond:
                self._last_error = "ffmpeg required for RTSPS"
            return None, "ffmpeg required for RTSPS"
        url = f"rtsps://bblp:{cfg['access_code']}@{cfg['host']}:322/streaming/live/1"
        try:
            proc = subprocess.run(
                [ffmpeg, "-hide_banner", "-loglevel", "error", "-rtsp_transport", "tcp",
                 "-i", url, "-frames:v", "1", "-f", "image2pipe", "-vcodec", "mjpeg", "pipe:1"],
                capture_output=True,
                timeout=max(3.0, min(15.0, timeout)),
            )
            data = proc.stdout
            if proc.returncode == 0 and data.startswith(b"\xff\xd8") and data.endswith(b"\xff\xd9"):
                with self._cond:
                    self._frame = data
                    self._frame_ts = time.monotonic()
                    self._frame_seq += 1
                    self._last_error = ""
                return data, ""
            err = sanitize_text(proc.stderr.decode("utf-8", errors="replace").strip(), cfg["access_code"], cfg["serial"])
            with self._cond:
                self._last_error = err or f"ffmpeg exited {proc.returncode}"
            return None, self._last_error
        except Exception as exc:
            err = sanitize_text(str(exc), cfg["access_code"], cfg["serial"])
            with self._cond:
                self._last_error = err
            return None, err

    def _run_worker(self):
        cfg = self.state.get_config()
        idle_sec = cfg.get("camera_idle_sec", 12)
        if self._frame_fetcher is not None:
            while not self.stop_event.is_set():
                with self._cond:
                    if (time.monotonic() - self._last_demand) > idle_sec:
                        break
                try:
                    data = self._frame_fetcher(cfg)
                except Exception as exc:
                    with self._cond:
                        self._last_error = sanitize_text(exc, cfg["access_code"], cfg["serial"])
                        self._cond.notify_all()
                    break
                if data and data.startswith(b"\xff\xd8") and data.endswith(b"\xff\xd9"):
                    with self._cond:
                        self._frame = data
                        self._frame_ts = time.monotonic()
                        self._frame_seq += 1
                        self._last_error = ""
                        self._cond.notify_all()
                self.stop_event.wait(0.2)
            return

        tls_sock = None
        try:
            ctx = _unverified_tls_context()
            raw = socket.create_connection((cfg["host"], cfg["camera_port"]), timeout=8.0)
            tls_sock = ctx.wrap_socket(raw, server_hostname=None)
            tls_sock.settimeout(4.0)
            tls_sock.sendall(_build_camera_auth(cfg["access_code"]))
            while not self.stop_event.is_set():
                with self._cond:
                    if (time.monotonic() - self._last_demand) > idle_sec:
                        break
                try:
                    payload = _read_camera_frame(tls_sock)
                except (socket.timeout, TimeoutError):
                    continue
                if payload.startswith(b"\xff\xd8") and payload.endswith(b"\xff\xd9"):
                    with self._cond:
                        self._frame = payload
                        self._frame_ts = time.monotonic()
                        self._frame_seq += 1
                        self._last_error = ""
                        self._cond.notify_all()
        except Exception as exc:
            err = sanitize_text(exc, cfg["access_code"], cfg["serial"])
            with self._cond:
                self._last_error = err
                self._cond.notify_all()
            _log_err(f"Camera worker stopped: {err}", cfg)
        finally:
            if tls_sock is not None:
                try:
                    tls_sock.close()
                except OSError:
                    pass


class ImplicitFTP_TLS(ftplib.FTP_TLS):
    """FTP_TLS subclass for implicit TLS on connect with data-channel session reuse."""

    def __init__(self, *args, **kwargs):
        self._sock = None
        self._implicit_tls_ready = False
        super().__init__(*args, **kwargs)
        self._implicit_tls_ready = True

    @property
    def sock(self):
        return self._sock

    @sock.setter
    def sock(self, value):
        if (
            value is not None
            and getattr(self, "_implicit_tls_ready", False)
            and not isinstance(value, ssl.SSLSocket)
        ):
            value = self.context.wrap_socket(value)
        self._sock = value

    def ntransfercmd(self, cmd, rest=None):
        conn, size = ftplib.FTP.ntransfercmd(self, cmd, rest)
        if self._prot_p:
            conn = self.context.wrap_socket(
                conn,
                server_hostname=self.host,
                session=self.sock.session,
            )
        return conn, size


def _candidate_3mf_paths(subtask_name, gcode_file):
    candidates = []
    for raw in (gcode_file, subtask_name):
        text = str(raw or "").strip()
        if not text:
            continue
        if text.startswith("/"):
            candidates.append(text)
        base = text.replace("\\", "/").rsplit("/", 1)[-1]
        if base.lower().endswith(".3mf"):
            candidates.extend([f"/cache/{base}", f"/{base}"])
        else:
            stem = base[:-6] if base.lower().endswith(".gcode") else base
            if stem:
                candidates.extend([f"/cache/{stem}.3mf", f"/{stem}.3mf"])
    seen = set()
    out = []
    for item in candidates:
        if item not in seen:
            seen.add(item)
            out.append(item)
    return out


class PlateCacheManager:
    """Background FTPS plate_1.png extractor with persistent bounded disk cache."""

    def __init__(self, state, stop_event, ftps_fetcher=None):
        self.state = state
        self.stop_event = stop_event
        self._ftps_fetcher = ftps_fetcher
        self._lock = threading.Lock()
        self._thread = None
        self._active_job_key = ""
        self._current_path = None
        self._current_etag = ""
        self._current_job_file = ""
        self._loading = False
        self._failed_until = {}

    def _cache_dir(self):
        cfg = self.state.get_config()
        d = Path(cfg["cache_dir"]) / "plates"
        d.mkdir(parents=True, exist_ok=True, mode=0o700)
        os.chmod(d, 0o700)
        return d

    def start(self):
        if self._thread is not None and self._thread.is_alive():
            return
        self._thread = threading.Thread(target=self._run, name="plate-worker", daemon=True)
        self._thread.start()

    def status_info(self):
        with self._lock:
            return {
                "available": self._current_path is not None and self._current_path.is_file(),
                "loading": self._loading,
                "etag": self._current_etag,
                "job_file": self._current_job_file,
            }

    def get_plate_bytes(self):
        with self._lock:
            path = self._current_path
            etag = self._current_etag
        if path is None or not path.is_file():
            return None, ""
        try:
            return path.read_bytes(), etag
        except OSError:
            return None, ""

    def _cache_file_for(self, serial, remote_path, size):
        digest = hashlib.sha256(f"{serial}:{remote_path}:{size}".encode("utf-8")).hexdigest()[:24]
        return self._cache_dir() / f"{digest}.png", digest

    def _prune_cache(self):
        cache_dir = self._cache_dir()
        files = [p for p in cache_dir.glob("*.png") if p.is_file()]
        if len(files) <= MAX_PLATE_CACHE_FILES:
            return
        files.sort(key=lambda p: p.stat().st_mtime)
        for old in files[:-MAX_PLATE_CACHE_FILES]:
            try:
                old.unlink()
            except OSError:
                pass

    def _store_png(self, cache_path, png_bytes):
        tmp_path = cache_path.with_suffix(".tmp")
        fd = os.open(str(tmp_path), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "wb") as handle:
            handle.write(png_bytes)
        os.chmod(tmp_path, 0o600)
        os.replace(tmp_path, cache_path)
        self._prune_cache()

    def sync_once(self):
        """Perform one check/fetch pass for the currently reported job."""
        raw_print, _profile, cfg, conn, _last_seen, _updated = self.state.get_raw_snapshot()
        if not cfg.get("ftps_enabled", True) or not is_configured(cfg) or conn != "online":
            return
        subtask = str(raw_print.get("subtask_name") or "").strip()
        gcode_file = str(raw_print.get("gcode_file") or "").strip()
        candidates = _candidate_3mf_paths(subtask, gcode_file)
        if not candidates:
            return
        job_key = f"{cfg['serial']}|{gcode_file}|{subtask}"
        with self._lock:
            if job_key == self._active_job_key and self._current_path is not None and self._current_path.is_file():
                return
            if time.monotonic() < self._failed_until.get(job_key, 0.0):
                return
            self._loading = True
        try:
            if self._ftps_fetcher is not None:
                found = self._ftps_fetcher(cfg, candidates)
                if found is None:
                    raise FileNotFoundError("no matching .3mf preview")
                remote_path, size, png_bytes = found
                cache_path, etag = self._cache_file_for(cfg["serial"], remote_path, size)
                if not cache_path.is_file():
                    self._store_png(cache_path, png_bytes)
                else:
                    os.utime(cache_path, None)
            else:
                remote_path, cache_path, etag = self._fetch_via_ftps(cfg, candidates)

            with self._lock:
                self._active_job_key = job_key
                self._current_path = cache_path
                self._current_etag = etag
                self._current_job_file = remote_path
                self._failed_until.pop(job_key, None)
        except Exception as exc:
            _log_err(f"Plate preview fetch failed: {exc}", cfg)
            with self._lock:
                self._failed_until[job_key] = time.monotonic() + 120.0
        finally:
            with self._lock:
                self._loading = False

    def _fetch_via_ftps(self, cfg, candidates):
        try:
            return self._fetch_via_ftps_once(cfg, candidates, force_tls12=False)
        except (ssl.SSLError, ftplib.error_perm) as exc:
            if isinstance(exc, ftplib.error_perm) and "522" not in str(exc):
                raise
            return self._fetch_via_ftps_once(cfg, candidates, force_tls12=True)

    def _fetch_via_ftps_once(self, cfg, candidates, force_tls12=False):
        ctx = _unverified_tls_context(force_tls12=force_tls12)
        ftp = ImplicitFTP_TLS(context=ctx)
        try:
            ftp.connect(host=cfg["host"], port=cfg["ftps_port"], timeout=12.0)
            ftp.login("bblp", cfg["access_code"])
            ftp.prot_p()

            chosen_path = None
            chosen_size = None
            for cand in candidates:
                try:
                    sz = ftp.size(cand)
                except ftplib.error_perm as exc:
                    if "522" in str(exc):
                        raise
                    continue
                if sz is not None and 0 < sz <= MAX_3MF_BYTES:
                    chosen_path = cand
                    chosen_size = sz
                    break
            if chosen_path is None:
                raise FileNotFoundError("no matching .3mf on printer microSD")

            cache_path, etag = self._cache_file_for(cfg["serial"], chosen_path, chosen_size)
            if cache_path.is_file():
                os.utime(cache_path, None)
                return chosen_path, cache_path, etag

            buf = io.BytesIO()
            total = 0

            def writer(chunk):
                nonlocal total
                total += len(chunk)
                if total > MAX_3MF_BYTES:
                    raise ValueError(".3mf exceeded size limit")
                buf.write(chunk)

            ftp.retrbinary(f"RETR {chosen_path}", writer)
            buf.seek(0)
            with zipfile.ZipFile(buf, "r") as zf:
                names = zf.namelist()
                target = "Metadata/plate_1.png" if "Metadata/plate_1.png" in names else None
                if target is None:
                    plates = sorted(n for n in names if n.startswith("Metadata/plate_") and n.endswith(".png"))
                    target = plates[0] if plates else None
                if target is None:
                    raise FileNotFoundError("no Metadata/plate_*.png inside .3mf")
                info = zf.getinfo(target)
                if info.file_size > MAX_PLATE_PNG_BYTES:
                    raise ValueError("plate PNG exceeded size limit")
                png_bytes = zf.read(target)
                if len(png_bytes) > MAX_PLATE_PNG_BYTES or not png_bytes.startswith(b"\x89PNG\r\n\x1a\n"):
                    raise ValueError("invalid plate PNG payload")
            self._store_png(cache_path, png_bytes)
            return chosen_path, cache_path, etag
        finally:
            try:
                ftp.quit()
            except Exception:
                try:
                    ftp.close()
                except Exception:
                    pass

    def _run(self):
        while not self.stop_event.is_set():
            self.sync_once()
            self.stop_event.wait(5.0)


# ── Local HTTP server ─────────────────────────────────────────────────────────

def make_http_server(bind_host, bind_port, state, camera, plates, mqtt=None):
    """Create a ThreadingHTTPServer bound to localhost serving normalized printer data."""

    class RelayHandler(BaseHTTPRequestHandler):
        def log_message(self, format, *args):  # noqa: A002
            # Suppress noisy polling logs; errors are emitted via _log_err.
            return

        def _check_origin(self):
            origin = self.headers.get("Origin", "").strip()
            if origin:
                self._send_json(403, {"error": "cross-origin requests denied"})
                return False
            return True

        def _send_bytes(self, code, content_type, data, extra_headers=None):
            self.send_response(code)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            if extra_headers:
                for key, val in extra_headers.items():
                    self.send_header(key, val)
            self.end_headers()
            try:
                self.wfile.write(data)
            except BrokenPipeError:
                pass

        def _send_json(self, code, obj):
            body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
            self._send_bytes(code, "application/json; charset=utf-8", body)

        def do_GET(self):  # noqa: N802
            if not self._check_origin():
                return
            path = urlparse(self.path).path
            if path == "/health":
                _raw, profile, _cfg, conn, _last, _upd = state.get_raw_snapshot()
                self._send_json(200, {
                    "ok": True,
                    "connection": conn,
                    "model": profile.get("model", "Bambu Lab"),
                    "uptime_sec": round(time.time() - state.started_ts, 1),
                })
                return
            if path == "/status":
                status = state.build_status(camera.status_info(), plates.status_info())
                self._send_json(200, status)
                return
            if path == "/snapshot.jpg":
                data, err = camera.get_snapshot()
                if data is not None:
                    self._send_bytes(200, "image/jpeg", data)
                else:
                    self._send_json(503, {"error": err or "camera unavailable"})
                return
            if path == "/plate.png":
                data, etag = plates.get_plate_bytes()
                if data is not None:
                    hdrs = {"ETag": f'"{etag}"'} if etag else None
                    self._send_bytes(200, "image/png", data, extra_headers=hdrs)
                else:
                    self._send_json(404, {"error": "plate preview unavailable"})
                return
            self._send_json(404, {"error": "not found"})

        def _reject_write(self):
            if not self._check_origin():
                return
            cfg = state.get_config()
            if not cfg.get("allow_control", False):
                self._send_json(403, {"error": "read-only mode (enable PRINTER_ALLOW_CONTROL=1 for LAN + Developer Mode)"})
                return
            self._send_json(501, {"error": "control not implemented"})

        def _unpack_cmd_result(self, res):
            if len(res) == 4:
                return res
            ok, code, err = res
            return ok, code, err, {}

        def do_POST(self):  # noqa: N802
            if not self._check_origin():
                return
            cfg = state.get_config()
            if not cfg.get("allow_control", False):
                self._send_json(403, {"error": "read-only mode (enable PRINTER_ALLOW_CONTROL=1 for LAN + Developer Mode)"})
                return
            path = urlparse(self.path).path
            allowed_paths = (
                "/control/job",
                "/control/light",
                "/control/speed",
                "/control/temp",
                "/control/fan",
                "/control/ams-dry",
            )
            if path not in allowed_paths:
                self._send_json(404, {"error": "not found"})
                return
            try:
                length = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                self._send_json(400, {"error": "invalid Content-Length"})
                return
            if length < 0 or length > 4096:
                self._send_json(400, {"error": "request body too large"})
                return
            raw_body = self.rfile.read(length) if length > 0 else b"{}"
            try:
                body = json.loads(raw_body.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                self._send_json(400, {"error": "invalid JSON"})
                return
            if not isinstance(body, dict):
                self._send_json(400, {"error": "JSON object expected"})
                return
            if mqtt is None:
                self._send_json(503, {"error": "mqtt worker unavailable"})
                return

            if path == "/control/job":
                action = body.get("action")
                if action not in ("pause", "resume", "stop"):
                    self._send_json(400, {"error": "action must be pause, resume, or stop"})
                    return
                ok, code, err, meta = self._unpack_cmd_result(mqtt.send_job(action))
                extra = {"action": action}
            elif path == "/control/light":
                mode = body.get("mode")
                if mode not in ("on", "off"):
                    self._send_json(400, {"error": "mode must be on or off"})
                    return
                ok, code, err, meta = self._unpack_cmd_result(mqtt.send_light(mode))
                extra = {"mode": mode}
            elif path == "/control/speed":
                level = body.get("level")
                if not isinstance(level, int) or isinstance(level, bool) or level not in (1, 2, 3, 4):
                    self._send_json(400, {"error": "level must be 1..4"})
                    return
                ok, code, err, meta = self._unpack_cmd_result(mqtt.send_speed(level))
                extra = {"level": level}
            elif path == "/control/temp":
                target = body.get("target")
                temp = body.get("temp")
                if target not in ("nozzle", "bed"):
                    self._send_json(400, {"error": "target must be nozzle or bed"})
                    return
                if not isinstance(temp, int) or isinstance(temp, bool):
                    self._send_json(400, {"error": "temp must be an integer"})
                    return
                ok, code, err, meta = self._unpack_cmd_result(mqtt.send_temp(target, temp))
                extra = {"target": target, "temp": temp}
            elif path == "/control/fan":
                fan = body.get("fan")
                if fan not in FAN_P_INDICES:
                    self._send_json(400, {"error": "fan must be cooling, aux, or chamber"})
                    return
                if "pwm" in body and body.get("pwm") is not None:
                    pwm = body.get("pwm")
                    if not isinstance(pwm, int) or isinstance(pwm, bool) or not (0 <= pwm <= 255):
                        self._send_json(400, {"error": "pwm must be 0..255"})
                        return
                elif "percent" in body and body.get("percent") is not None:
                    pct = body.get("percent")
                    if not isinstance(pct, int) or isinstance(pct, bool) or not (0 <= pct <= 100):
                        self._send_json(400, {"error": "percent must be 0..100"})
                        return
                    pwm = round(pct * 255 / 100)
                else:
                    self._send_json(400, {"error": "pwm (0..255) or percent (0..100) required"})
                    return
                ok, code, err, meta = self._unpack_cmd_result(mqtt.send_fan(fan, pwm))
                extra = {"fan": fan, "pwm": pwm}
            else:  # /control/ams-dry
                ams_id = body.get("ams_id", 0)
                mode = body.get("mode")
                temp = body.get("temp", 55)
                duration = body.get("duration", 6)
                cooling_temp = body.get("cooling_temp", None)
                rotate_tray = body.get("rotate_tray", False)
                ok, code, err, meta = self._unpack_cmd_result(
                    mqtt.send_ams_dry(
                        ams_id=ams_id,
                        mode=mode,
                        temp=temp,
                        duration=duration,
                        cooling_temp=cooling_temp,
                        rotate_tray=rotate_tray,
                    )
                )
                extra = {"ams_id": ams_id, "mode": mode}

            if ok:
                payload = {"ok": True}
                payload.update(extra)
                if isinstance(meta, dict):
                    payload.update(meta)
                self._send_json(200, payload)
            else:
                self._send_json(code, {"error": err})

        def do_PUT(self):  # noqa: N802
            self._reject_write()

        def do_DELETE(self):  # noqa: N802
            self._reject_write()

    return ThreadingHTTPServer((bind_host, bind_port), RelayHandler)


def main():
    cfg = load_config()
    state = RelayState(cfg)
    stop_event = threading.Event()
    camera = CameraManager(state, stop_event)
    plates = PlateCacheManager(state, stop_event)
    mqtt = MqttWorker(state, stop_event)

    server = make_http_server(cfg["relay_host"], cfg["relay_port"], state, camera, plates, mqtt=mqtt)

    def handle_signal(_signum, _frame):
        stop_event.set()
        threading.Thread(target=server.shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, handle_signal)
    signal.signal(signal.SIGINT, handle_signal)

    mqtt.start()
    plates.start()
    print(
        f"[plainprinter-relay] listening on http://{cfg['relay_host']}:{cfg['relay_port']} "
        f"(model={state.get_profile()['model']}, read_only={not cfg['allow_control']})",
        flush=True,
    )
    try:
        server.serve_forever(poll_interval=0.5)
    finally:
        stop_event.set()
        server.server_close()


if __name__ == "__main__":
    main()
