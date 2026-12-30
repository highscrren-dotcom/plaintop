#!/usr/bin/env python3
"""Zero-dependency smoke test for Bambu Lab local monitoring protocols.

Checks three local channels using only Python 3 standard library:
  1. MQTTS (:8883) — telemetry report subscription and pushall snapshot merge
  2. Camera (:6000) — proprietary TLS JPEG stream (P1 / A1 series)
  3. Implicit FTPS (:990) — microSD listing and optional plate_1.png extraction

All secrets are loaded from an external env file (default:
~/.config/plainprinter/relay.env, mode 0600) or process environment overrides
and are scrubbed from stdout, stderr, and saved JSON dumps.
"""
import argparse
import ftplib
import io
import json
import os
from pathlib import Path
import re
import socket
import ssl
import struct
import sys
import time
import zipfile

DEFAULT_ENV_PATH = Path.home() / ".config" / "plainprinter" / "relay.env"
DEFAULT_OUT_DIR = Path("/tmp/plainprinter-smoke")
DEFAULT_TEMPLATE_PATH = Path(__file__).resolve().parent / "relay.env.example"

MAX_CAMERA_FRAME_BYTES = 8 * 1024 * 1024
MAX_3MF_BYTES = 50 * 1024 * 1024
MAX_PLATE_PNG_BYTES = 16 * 1024 * 1024
MAX_MQTT_REMAINING_LENGTH = 268_435_455

MODEL_PREFIXES = {
    "00M": ("X1C / X1", "rtsps:322"),
    "00W": ("X1", "rtsps:322"),
    "03W": ("X1E", "rtsps:322"),
    "01S": ("P1P", "bambu_jpeg:6000"),
    "01P": ("P1S", "bambu_jpeg:6000"),
    "030": ("A1 mini", "bambu_jpeg:6000"),
    "039": ("A1", "bambu_jpeg:6000"),
    "094": ("H2D", "rtsps:322"),
}

CONNACK_REASONS = {
    1: "unsupported protocol version",
    2: "client identifier rejected",
    3: "server unavailable",
    4: "bad username or password",
    5: "not authorized",
}

SUMMARY_FIELDS = (
    "gcode_state",
    "stg_cur",
    "mc_percent",
    "mc_remaining_time",
    "layer_num",
    "total_layer_num",
    "subtask_name",
    "gcode_file",
    "nozzle_temper",
    "nozzle_target_temper",
    "bed_temper",
    "bed_target_temper",
    "chamber_temper",
    "spd_lvl",
    "cooling_fan_speed",
    "big_fan1_speed",
    "big_fan2_speed",
    "heatbreak_fan_speed",
    "lights_report",
    "hms",
    "print_error",
    "wifi_signal",
)

URL_CRED_RE = re.compile(r"(://[^/@:\s]+:)([^/@\s]+)(@)")


# ── Configuration and env handling ────────────────────────────────────────────

def load_env_file(path):
    """Parse KEY=VALUE entries from a dotenv-style file without mutating os.environ."""
    env_path = Path(path).expanduser()
    if not env_path.is_file():
        return {}
    result = {}
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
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


def _parse_port(raw, default):
    if raw is None or str(raw).strip() == "":
        return default
    try:
        port = int(str(raw).strip())
    except ValueError as exc:
        raise ValueError(f"invalid port value: {raw!r}") from exc
    if not (1 <= port <= 65535):
        raise ValueError(f"port out of range (1..65535): {port}")
    return port


def resolve_config(env_path=DEFAULT_ENV_PATH, environ=None):
    """Load env file values and overlay process environment overrides."""
    file_vars = load_env_file(env_path)
    proc_env = os.environ if environ is None else environ
    merged = dict(file_vars)
    for key in (
        "PRINTER_HOST",
        "PRINTER_ACCESS_CODE",
        "PRINTER_SERIAL",
        "PRINTER_NAME",
        "PRINTER_MODEL",
        "PRINTER_RELAY_PORT",
        "PRINTER_CAMERA_MODE",
        "PRINTER_MQTT_PORT",
        "PRINTER_CAMERA_PORT",
        "PRINTER_FTPS_PORT",
    ):
        if key in proc_env and proc_env[key] != "":
            merged[key] = proc_env[key]

    return {
        "host": merged.get("PRINTER_HOST", "192.168.1.53").strip(),
        "access_code": merged.get("PRINTER_ACCESS_CODE", "").strip(),
        "serial": merged.get("PRINTER_SERIAL", "").strip(),
        "name": merged.get("PRINTER_NAME", "").strip(),
        "model_override": merged.get("PRINTER_MODEL", "auto").strip(),
        "camera_mode": merged.get("PRINTER_CAMERA_MODE", "auto").strip(),
        "mqtt_port": _parse_port(merged.get("PRINTER_MQTT_PORT"), 8883),
        "camera_port": _parse_port(merged.get("PRINTER_CAMERA_PORT"), 6000),
        "ftps_port": _parse_port(merged.get("PRINTER_FTPS_PORT"), 990),
    }


def validate_live_config(cfg):
    """Validate mandatory credentials before opening network connections."""
    errors = []
    if not cfg["host"]:
        errors.append("PRINTER_HOST is empty")
    code = cfg["access_code"]
    if not code:
        errors.append("PRINTER_ACCESS_CODE is empty")
    else:
        try:
            raw = code.encode("ascii")
        except UnicodeEncodeError:
            errors.append("PRINTER_ACCESS_CODE must contain ASCII characters only")
        else:
            if len(raw) > 32:
                errors.append("PRINTER_ACCESS_CODE must be at most 32 ASCII bytes")
    if not cfg["serial"]:
        errors.append("PRINTER_SERIAL is empty")
    return errors


def init_env_file(target_path=DEFAULT_ENV_PATH, template_path=DEFAULT_TEMPLATE_PATH):
    """Create a 0600 env file from the tracked template without overwriting existing data."""
    target = Path(target_path).expanduser()
    if target.exists():
        print(f"File already exists, leaving untouched: {target}", file=sys.stderr)
        return False
    template = Path(template_path)
    content = template.read_text(encoding="utf-8")
    parent_existed = target.parent.exists()
    target.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    if not parent_existed:
        os.chmod(target.parent, 0o700)
    fd = os.open(str(target), os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(content)
    except Exception:
        try:
            os.close(fd)
        except OSError:
            pass
        raise
    os.chmod(target, 0o600)
    print(f"Created {target} (mode 0600).")
    print("Fill in PRINTER_ACCESS_CODE and PRINTER_SERIAL locally, then run ./printer/smoke_test.py")
    return True


def _write_private_file(path, data):
    target = Path(path)
    fd = os.open(str(target), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "wb") as handle:
        handle.write(data)
    os.chmod(target, 0o600)


# ── Model detection and secret scrubbing ──────────────────────────────────────

def detect_model(serial):
    """Infer Bambu Lab printer model and default local camera mode from serial prefix."""
    text = (serial or "").strip().upper()
    prefix = text[:3]
    if prefix in MODEL_PREFIXES:
        model, camera = MODEL_PREFIXES[prefix]
        return {"model": model, "camera": camera, "prefix": prefix}
    return {"model": "Unknown Bambu Lab", "camera": "unknown", "prefix": prefix}


def mask_serial(serial):
    """Mask serial number to avoid exposing full identifier in logs/dumps."""
    text = (serial or "").strip()
    if len(text) < 6:
        return "***"
    return f"{text[:3]}***{text[-2:]}"


def sanitize_text(text, access_code="", serial=""):
    """Scrub access code, full serial number, and embedded URL passwords from text."""
    out = str(text)
    if access_code:
        out = out.replace(access_code, "[REDACTED]")
    if serial:
        out = out.replace(serial, mask_serial(serial))
    out = URL_CRED_RE.sub(r"\1[REDACTED]\3", out)
    return out


def sanitize_obj(obj, access_code="", serial=""):
    """Recursively scrub secrets from parsed JSON-compatible objects."""
    if isinstance(obj, str):
        return sanitize_text(obj, access_code, serial)
    if isinstance(obj, dict):
        return {
            sanitize_text(k, access_code, serial) if isinstance(k, str) else k:
            sanitize_obj(v, access_code, serial)
            for k, v in obj.items()
        }
    if isinstance(obj, list):
        return [sanitize_obj(item, access_code, serial) for item in obj]
    if isinstance(obj, tuple):
        return tuple(sanitize_obj(item, access_code, serial) for item in obj)
    return obj


# ── Pure-stdlib MQTT 3.1.1 helpers ────────────────────────────────────────────

def recv_exact(sock, n):
    """Read exactly n bytes from socket or raise EOFError on premature close."""
    if n < 0:
        raise ValueError(f"negative byte count: {n}")
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise EOFError(f"connection closed after {len(buf)} of {n} bytes")
        buf.extend(chunk)
    return bytes(buf)


def encode_remaining_length(length):
    """Encode MQTT variable-byte Remaining Length (0..268,435,455)."""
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


def decode_remaining_length(sock):
    """Decode MQTT variable-byte Remaining Length from socket."""
    multiplier = 1
    value = 0
    for _ in range(4):
        encoded = recv_exact(sock, 1)[0]
        value += (encoded & 0x7F) * multiplier
        if (encoded & 0x80) == 0:
            return value
        multiplier *= 128
    raise ValueError("malformed MQTT remaining length (exceeds 4 bytes)")


def encode_mqtt_string(text):
    """Encode UTF-8 string with 2-byte big-endian length prefix."""
    raw = text.encode("utf-8")
    if len(raw) > 65535:
        raise ValueError(f"MQTT string too long: {len(raw)} bytes")
    return struct.pack("!H", len(raw)) + raw


def build_connect_packet(client_id, username, password, keepalive=60):
    """Build MQTT 3.1.1 CONNECT packet with username, password, and clean session."""
    cid = str(client_id)[:23]
    var_header = encode_mqtt_string("MQTT") + bytes([4, 0xC2]) + struct.pack("!H", keepalive)
    payload = (
        encode_mqtt_string(cid)
        + encode_mqtt_string(username)
        + encode_mqtt_string(password)
    )
    body = var_header + payload
    return bytes([0x10]) + encode_remaining_length(len(body)) + body


def build_subscribe_packet(packet_id, topic, qos=0):
    """Build MQTT 3.1.1 SUBSCRIBE packet (fixed header 0x82)."""
    var_header = struct.pack("!H", packet_id & 0xFFFF)
    payload = encode_mqtt_string(topic) + bytes([qos & 0x03])
    body = var_header + payload
    return bytes([0x82]) + encode_remaining_length(len(body)) + body


def build_publish_packet(topic, payload_bytes):
    """Build MQTT 3.1.1 QoS-0 PUBLISH packet (fixed header 0x30)."""
    raw = bytes(payload_bytes)
    body = encode_mqtt_string(topic) + raw
    return bytes([0x30]) + encode_remaining_length(len(body)) + body


def read_mqtt_packet(sock):
    """Read one MQTT packet and return (header_byte, body_bytes)."""
    header_byte = recv_exact(sock, 1)[0]
    rem_len = decode_remaining_length(sock)
    body = recv_exact(sock, rem_len)
    return header_byte, body


def parse_publish_body(header_byte, body):
    """Parse MQTT PUBLISH packet body into (topic, payload_bytes, qos, packet_id)."""
    qos = (header_byte >> 1) & 0x03
    if len(body) < 2:
        raise ValueError("PUBLISH body shorter than topic length prefix")
    topic_len = struct.unpack("!H", body[:2])[0]
    pos = 2 + topic_len
    if pos > len(body):
        raise ValueError("PUBLISH topic length exceeds packet body")
    topic = body[2:pos].decode("utf-8", errors="replace")
    packet_id = None
    if qos > 0:
        if pos + 2 > len(body):
            raise ValueError("PUBLISH missing packet identifier for QoS > 0")
        packet_id = struct.unpack("!H", body[pos:pos + 2])[0]
        pos += 2
    return topic, body[pos:], qos, packet_id


def deep_merge_state(base, delta):
    """Recursively merge dict deltas; replace lists and scalars wholesale."""
    out = dict(base)
    for key, value in delta.items():
        if isinstance(value, dict) and isinstance(out.get(key), dict):
            out[key] = deep_merge_state(out[key], value)
        else:
            out[key] = value
    return out


def _unverified_tls_context(force_tls12=False):
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    if force_tls12:
        ctx.maximum_version = ssl.TLSVersion.TLSv1_2
    return ctx


def _summarize_print_fields(print_data):
    summary = {}
    for field in SUMMARY_FIELDS:
        if field in print_data:
            val = print_data[field]
            summary[field] = {"value": val, "type": type(val).__name__}
    return summary


def _extract_push_status(merged):
    findings = []
    for section in ("pushing", "print", "info", "system"):
        block = merged.get(section)
        if not isinstance(block, dict):
            continue
        if "result" in block or "reason" in block:
            findings.append({
                "section": section,
                "command": block.get("command"),
                "result": block.get("result"),
                "reason": block.get("reason"),
            })
    return findings


def check_mqtt(host, port, access_code, serial, timeout_s=8.0):
    """Verify MQTTS :8883 connectivity, subscription, pushall, and delta merge."""
    t0 = time.monotonic()
    deadline = t0 + timeout_s
    report_topic = f"device/{serial}/report"
    request_topic = f"device/{serial}/request"
    ctx = _unverified_tls_context()
    merged = {}
    msg_count = 0
    bad_json_count = 0
    snapshot_at = None
    suback_code = None

    raw_sock = socket.create_connection((host, port), timeout=timeout_s)
    tls_sock = ctx.wrap_socket(raw_sock, server_hostname=None)
    try:
        tls_version = tls_sock.version()
        client_id = f"pp-smoke-{os.getpid() & 0xFFFF:04x}"
        tls_sock.sendall(build_connect_packet(client_id, "bblp", access_code, keepalive=60))

        pkt_hdr, pkt_body = read_mqtt_packet(tls_sock)
        if (pkt_hdr >> 4) != 2 or len(pkt_body) < 2:
            raise RuntimeError(f"expected CONNACK, got packet type {pkt_hdr >> 4}")
        rc = pkt_body[1]
        if rc != 0:
            reason = CONNACK_REASONS.get(rc, f"code {rc}")
            raise RuntimeError(f"MQTT CONNACK rejected: {reason}")

        tls_sock.sendall(build_subscribe_packet(1, report_topic, qos=0))

        def handle_publish(hdr, body):
            nonlocal merged, msg_count, bad_json_count, snapshot_at
            _topic, payload, qos, pid = parse_publish_body(hdr, body)
            if qos == 1 and pid is not None:
                tls_sock.sendall(struct.pack("!BBH", 0x40, 2, pid))
            msg_count += 1
            try:
                decoded = json.loads(payload.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                bad_json_count += 1
                return
            if isinstance(decoded, dict):
                merged = deep_merge_state(merged, decoded)
                ps = merged.get("print")
                if (
                    snapshot_at is None
                    and isinstance(ps, dict)
                    and "gcode_state" in ps
                    and "nozzle_temper" in ps
                    and len(ps) >= 15
                ):
                    snapshot_at = time.monotonic()

        while suback_code is None:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError("timed out waiting for SUBACK")
            tls_sock.settimeout(remaining)
            pkt_hdr, pkt_body = read_mqtt_packet(tls_sock)
            pkt_type = pkt_hdr >> 4
            if pkt_type == 9 and len(pkt_body) >= 3:
                suback_code = pkt_body[2]
                if suback_code == 0x80:
                    raise RuntimeError("MQTT SUBSCRIBE rejected (return code 0x80)")
            elif pkt_type == 3:
                handle_publish(pkt_hdr, pkt_body)

        pushall_payload = json.dumps(
            {"pushing": {"sequence_id": "0", "command": "pushall"}}
        ).encode("utf-8")
        tls_sock.sendall(build_publish_packet(request_topic, pushall_payload))

        while True:
            now = time.monotonic()
            if now >= deadline:
                break
            if snapshot_at is not None and (now - t0) >= 2.5 and (now - snapshot_at) >= 2.0:
                break
            wait = min(0.5, deadline - now)
            tls_sock.settimeout(max(0.05, wait))
            try:
                pkt_hdr, pkt_body = read_mqtt_packet(tls_sock)
            except (socket.timeout, TimeoutError):
                continue
            pkt_type = pkt_hdr >> 4
            if pkt_type == 3:
                handle_publish(pkt_hdr, pkt_body)
            elif pkt_type == 13:
                continue
    finally:
        try:
            tls_sock.sendall(b"\xe0\x00")
        except OSError:
            pass
        try:
            tls_sock.close()
        except OSError:
            pass

    elapsed_ms = int((time.monotonic() - t0) * 1000)
    print_data = merged.get("print") if isinstance(merged.get("print"), dict) else {}
    ams_present = isinstance(print_data.get("ams"), dict) or "ams" in print_data
    vt_tray_present = "vt_tray" in print_data
    ok = msg_count > 0
    return {
        "ok": ok,
        "tls_version": tls_version,
        "elapsed_ms": elapsed_ms,
        "message_count": msg_count,
        "bad_json_count": bad_json_count,
        "snapshot_received": snapshot_at is not None,
        "print_key_count": len(print_data),
        "top_keys": sorted(merged.keys()),
        "ams_present": ams_present,
        "vt_tray_present": vt_tray_present,
        "push_status": _extract_push_status(merged),
        "summary": _summarize_print_fields(print_data),
        "telemetry": merged,
    }


def extract_chamber_light(telemetry):
    """Extract chamber_light mode from merged Bambu telemetry, or 'unknown'."""
    if not isinstance(telemetry, dict):
        return "unknown"
    print_data = telemetry.get("print")
    if not isinstance(print_data, dict):
        return "unknown"
    lights = print_data.get("lights_report")
    if not isinstance(lights, list):
        return "unknown"
    for entry in lights:
        if isinstance(entry, dict) and entry.get("node") == "chamber_light":
            mode = str(entry.get("mode") or "").strip().lower()
            if mode:
                return mode
    return "unknown"


def build_ledctrl_payload(sequence_id, mode):
    """Build Bambu Lab ledctrl MQTT payload for chamber_light ('on' or 'off')."""
    if mode not in ("on", "off"):
        raise ValueError(f"invalid chamber_light mode: {mode!r} (expected 'on' or 'off')")
    return {
        "system": {
            "sequence_id": str(sequence_id),
            "command": "ledctrl",
            "led_node": "chamber_light",
            "led_mode": mode,
            "led_on_time": 500,
            "led_off_time": 500,
            "loop_times": 0,
            "interval_time": 0,
        }
    }


def check_mqtt_write_light(host, port, access_code, serial, timeout_s=12.0, pause_s=1.5):
    """Safe write smoke test toggling chamber_light and confirming via lights_report."""
    t0 = time.monotonic()
    overall_deadline = t0 + max(15.0, float(timeout_s))
    pause = max(0.0, float(pause_s))
    report_topic = f"device/{serial}/report"
    request_topic = f"device/{serial}/request"
    ctx = _unverified_tls_context()
    merged = {}
    transitions = []
    initial_mode = "unknown"
    final_mode = "unknown"

    raw_sock = socket.create_connection((host, port), timeout=timeout_s)
    tls_sock = ctx.wrap_socket(raw_sock, server_hostname=None)
    try:
        tls_version = tls_sock.version()
        client_id = f"pp-wsmk-{os.getpid() & 0xFFFF:04x}"
        tls_sock.sendall(build_connect_packet(client_id, "bblp", access_code, keepalive=60))

        pkt_hdr, pkt_body = read_mqtt_packet(tls_sock)
        if (pkt_hdr >> 4) != 2 or len(pkt_body) < 2:
            raise RuntimeError(f"expected CONNACK, got packet type {pkt_hdr >> 4}")
        rc = pkt_body[1]
        if rc != 0:
            reason = CONNACK_REASONS.get(rc, f"code {rc}")
            raise RuntimeError(f"MQTT CONNACK rejected: {reason}")

        tls_sock.sendall(build_subscribe_packet(1, report_topic, qos=0))

        def handle_publish(hdr, body, target_seq=None, reply_holder=None):
            nonlocal merged
            _topic, payload, qos, pid = parse_publish_body(hdr, body)
            if qos == 1 and pid is not None:
                tls_sock.sendall(struct.pack("!BBH", 0x40, 2, pid))
            try:
                decoded = json.loads(payload.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                return
            if not isinstance(decoded, dict):
                return
            merged = deep_merge_state(merged, decoded)
            if reply_holder is not None and target_seq is not None:
                sys_blk = decoded.get("system")
                if isinstance(sys_blk, dict) and str(sys_blk.get("sequence_id") or "") == str(target_seq):
                    if "result" in sys_blk or "reason" in sys_blk or "err_code" in sys_blk:
                        reply_holder["reply"] = {
                            "command": sys_blk.get("command"),
                            "result": sys_blk.get("result"),
                            "reason": sys_blk.get("reason"),
                            "err_code": sys_blk.get("err_code"),
                        }

        suback_code = None
        while suback_code is None:
            remaining = overall_deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError("timed out waiting for SUBACK")
            tls_sock.settimeout(remaining)
            pkt_hdr, pkt_body = read_mqtt_packet(tls_sock)
            pkt_type = pkt_hdr >> 4
            if pkt_type == 9 and len(pkt_body) >= 3:
                suback_code = pkt_body[2]
                if suback_code == 0x80:
                    raise RuntimeError("MQTT SUBSCRIBE rejected (return code 0x80)")
            elif pkt_type == 3:
                handle_publish(pkt_hdr, pkt_body)

        pushall_payload = json.dumps(
            {"pushing": {"sequence_id": "0", "command": "pushall"}}
        ).encode("utf-8")
        tls_sock.sendall(build_publish_packet(request_topic, pushall_payload))

        init_deadline = min(overall_deadline, time.monotonic() + 4.0)
        while time.monotonic() < init_deadline:
            initial_mode = extract_chamber_light(merged)
            if initial_mode != "unknown":
                break
            wait = min(0.4, init_deadline - time.monotonic())
            tls_sock.settimeout(max(0.05, wait))
            try:
                pkt_hdr, pkt_body = read_mqtt_packet(tls_sock)
            except (socket.timeout, TimeoutError):
                continue
            if (pkt_hdr >> 4) == 3:
                handle_publish(pkt_hdr, pkt_body)

        initial_mode = extract_chamber_light(merged)
        steps = ["off", "on", "off"] if initial_mode == "on" else ["on", "off"]

        for idx, target_mode in enumerate(steps, start=1):
            seq = str(idx)
            step_start = time.monotonic()
            reply_holder = {"reply": None}
            payload = json.dumps(build_ledctrl_payload(seq, target_mode)).encode("utf-8")
            tls_sock.sendall(build_publish_packet(request_topic, payload))

            step_deadline = min(overall_deadline, step_start + 5.0)
            fallback_pushall_sent = False
            observed = "unknown"
            while time.monotonic() < step_deadline:
                now = time.monotonic()
                if (
                    not fallback_pushall_sent
                    and reply_holder["reply"] is not None
                    and str(reply_holder["reply"].get("result") or "").lower() == "success"
                    and (now - step_start) >= 2.0
                ):
                    fallback_pushall_sent = True
                    fb_payload = json.dumps(
                        {"pushing": {"sequence_id": f"{seq}p", "command": "pushall"}}
                    ).encode("utf-8")
                    tls_sock.sendall(build_publish_packet(request_topic, fb_payload))
                wait = min(0.3, step_deadline - now)
                tls_sock.settimeout(max(0.05, wait))
                try:
                    pkt_hdr, pkt_body = read_mqtt_packet(tls_sock)
                except (socket.timeout, TimeoutError):
                    continue
                if (pkt_hdr >> 4) == 3:
                    handle_publish(pkt_hdr, pkt_body, target_seq=seq, reply_holder=reply_holder)
                    observed = extract_chamber_light(merged)
                    if observed == target_mode:
                        break
                    if reply_holder["reply"] is not None:
                        res = str(reply_holder["reply"].get("result") or "").lower()
                        if res in ("fail", "failed", "error"):
                            break

            observed = extract_chamber_light(merged)
            latency_ms = int((time.monotonic() - step_start) * 1000)
            transitions.append({
                "seq": seq,
                "target": target_mode,
                "observed": observed,
                "ok": observed == target_mode,
                "latency_ms": latency_ms,
                "reply": reply_holder["reply"],
            })
            if idx < len(steps) and pause > 0:
                pause_deadline = time.monotonic() + pause
                while time.monotonic() < pause_deadline:
                    wait = min(0.3, pause_deadline - time.monotonic())
                    tls_sock.settimeout(max(0.05, wait))
                    try:
                        pkt_hdr, pkt_body = read_mqtt_packet(tls_sock)
                    except (socket.timeout, TimeoutError):
                        continue
                    if (pkt_hdr >> 4) == 3:
                        handle_publish(pkt_hdr, pkt_body)

        final_mode = extract_chamber_light(merged)
    finally:
        try:
            tls_sock.sendall(b"\xe0\x00")
        except OSError:
            pass
        try:
            tls_sock.close()
        except OSError:
            pass

    elapsed_ms = int((time.monotonic() - t0) * 1000)
    ok = bool(transitions) and all(item["ok"] for item in transitions)
    return {
        "ok": ok,
        "tls_version": tls_version,
        "elapsed_ms": elapsed_ms,
        "initial_mode": initial_mode,
        "transitions": transitions,
        "final_mode": final_mode,
    }


# ── Camera (:6000) helpers ────────────────────────────────────────────────────

def build_camera_auth(access_code):
    """Build the 80-byte proprietary TLS auth frame for Bambu P1/A1 cameras."""
    try:
        code_bytes = access_code.encode("ascii")
    except UnicodeEncodeError as exc:
        raise ValueError("access code must be ASCII") from exc
    if not (1 <= len(code_bytes) <= 32):
        raise ValueError("access code length must be between 1 and 32 bytes")
    packet = (
        struct.pack("<IIII", 0x40, 0x3000, 0, 0)
        + b"bblp".ljust(32, b"\x00")
        + code_bytes.ljust(32, b"\x00")
    )
    return packet


def read_camera_frame(sock, max_size=MAX_CAMERA_FRAME_BYTES):
    """Read one 16-byte camera header and its bounded payload."""
    header_raw = recv_exact(sock, 16)
    header = struct.unpack("<IIII", header_raw)
    frame_size = header[0]
    if frame_size == 0 or frame_size > max_size:
        raise ValueError(f"invalid camera frame size: {frame_size} (limit {max_size})")
    payload = recv_exact(sock, frame_size)
    return header, payload


def parse_jpeg_dimensions(data):
    """Extract (width, height) from JPEG SOF0/SOF1/SOF2 marker using pure Python."""
    if len(data) < 4 or data[:2] != b"\xff\xd8":
        return None
    pos = 2
    end = len(data)
    while pos < end:
        if data[pos] != 0xFF:
            pos += 1
            continue
        while pos < end and data[pos] == 0xFF:
            pos += 1
        if pos >= end:
            break
        marker = data[pos]
        pos += 1
        if marker in (0xD9, 0xDA):
            break
        if marker == 0x01 or (0xD0 <= marker <= 0xD7):
            continue
        if pos + 2 > end:
            break
        seg_len = struct.unpack(">H", data[pos:pos + 2])[0]
        if seg_len < 2 or pos + seg_len > end:
            break
        if marker in (0xC0, 0xC1, 0xC2) and seg_len >= 7:
            height, width = struct.unpack(">HH", data[pos + 3:pos + 7])
            return width, height
        pos += seg_len
    return None


def check_camera(host, port, access_code, timeout_s=15.0):
    """Connect to camera port :6000, authenticate, read 1 JPEG frame, and close."""
    t0 = time.monotonic()
    ctx = _unverified_tls_context()
    auth_pkt = build_camera_auth(access_code)

    raw_sock = socket.create_connection((host, port), timeout=timeout_s)
    tls_sock = ctx.wrap_socket(raw_sock, server_hostname=None)
    try:
        tls_sock.settimeout(timeout_s)
        tls_version = tls_sock.version()
        tls_sock.sendall(auth_pkt)
        header, payload = read_camera_frame(tls_sock)
    finally:
        try:
            tls_sock.close()
        except OSError:
            pass

    elapsed_ms = int((time.monotonic() - t0) * 1000)
    soi_ok = payload[:2] == b"\xff\xd8"
    eoi_ok = payload[-2:] == b"\xff\xd9"
    eoi_pos = payload.find(b"\xff\xd9") if not eoi_ok else len(payload) - 2
    dims = parse_jpeg_dimensions(payload)
    ok = soi_ok and eoi_ok and dims is not None
    return {
        "ok": ok,
        "tls_version": tls_version,
        "elapsed_ms": elapsed_ms,
        "header": list(header),
        "size_bytes": len(payload),
        "soi_ok": soi_ok,
        "eoi_ok": eoi_ok,
        "trailing_bytes": (len(payload) - (eoi_pos + 2)) if eoi_pos >= 0 and not eoi_ok else 0,
        "dimensions": list(dims) if dims is not None else None,
    }, payload


# ── Implicit FTPS (:990) helpers ──────────────────────────────────────────────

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


def _list_dir_safe(ftp, path):
    try:
        entries = ftp.nlst(path)
    except ftplib.error_perm as exc:
        if "522" in str(exc):
            raise
        return None
    cleaned = []
    for entry in entries:
        name = entry.strip()
        if not name or name in (".", ".."):
            continue
        cleaned.append(name)
    return cleaned


def _extract_plate_from_ftps(ftp, candidate_path):
    t0 = time.monotonic()
    size = None
    try:
        size = ftp.size(candidate_path)
    except ftplib.error_perm:
        size = None
    if size is not None and size > MAX_3MF_BYTES:
        return {
            "ok": False,
            "path": candidate_path,
            "error": f"3mf exceeds {MAX_3MF_BYTES} bytes ({size})",
        }, None

    buf = io.BytesIO()
    total = 0

    def writer(chunk):
        nonlocal total
        total += len(chunk)
        if total > MAX_3MF_BYTES:
            raise ValueError(f"3mf download exceeded {MAX_3MF_BYTES} bytes")
        buf.write(chunk)

    ftp.retrbinary(f"RETR {candidate_path}", writer)
    buf.seek(0)
    with zipfile.ZipFile(buf, "r") as zf:
        names = zf.namelist()
        target = None
        if "Metadata/plate_1.png" in names:
            target = "Metadata/plate_1.png"
        else:
            plates = sorted(
                n for n in names if n.startswith("Metadata/plate_") and n.endswith(".png")
            )
            if plates:
                target = plates[0]
        if target is None:
            return {
                "ok": False,
                "path": candidate_path,
                "size_bytes": total,
                "error": "no Metadata/plate_*.png found inside 3mf",
            }, None
        info = zf.getinfo(target)
        if info.file_size > MAX_PLATE_PNG_BYTES:
            return {
                "ok": False,
                "path": candidate_path,
                "error": f"plate PNG exceeds {MAX_PLATE_PNG_BYTES} bytes ({info.file_size})",
            }, None
        png_bytes = zf.read(target)
        if len(png_bytes) > MAX_PLATE_PNG_BYTES:
            return {
                "ok": False,
                "path": candidate_path,
                "error": f"plate PNG exceeded {MAX_PLATE_PNG_BYTES} bytes after extract",
            }, None
    elapsed_ms = int((time.monotonic() - t0) * 1000)
    return {
        "ok": True,
        "path": candidate_path,
        "entry": target,
        "three_mf_bytes": total,
        "png_bytes": len(png_bytes),
        "png_sig_ok": png_bytes.startswith(b"\x89PNG\r\n\x1a\n"),
        "elapsed_ms": elapsed_ms,
    }, png_bytes


def _try_ftps_once(host, port, access_code, timeout_s, force_tls12, extract_plate):
    t0 = time.monotonic()
    ctx = _unverified_tls_context(force_tls12=force_tls12)
    ftp = ImplicitFTP_TLS(context=ctx)
    plate_info = None
    plate_bytes = None
    try:
        ftp.connect(host=host, port=port, timeout=timeout_s)
        ftp.login("bblp", access_code)
        ftp.prot_p()
        tls_version = ftp.sock.version() if isinstance(ftp.sock, ssl.SSLSocket) else "unknown"

        root_entries = _list_dir_safe(ftp, "/")
        if root_entries is None:
            root_entries = _list_dir_safe(ftp, "")
        root_entries = root_entries or []
        cache_entries = _list_dir_safe(ftp, "/cache")
        timelapse_entries = _list_dir_safe(ftp, "/timelapse")

        def pick_3mf(entries, prefix):
            if not entries:
                return []
            out = []
            for item in entries:
                base = item.rsplit("/", 1)[-1]
                if base.lower().endswith(".3mf"):
                    out.append(item if item.startswith("/") else f"{prefix}{base}")
            return out

        cache_3mf = pick_3mf(cache_entries, "/cache/")
        root_3mf = pick_3mf(root_entries, "/")
        all_3mf = cache_3mf + root_3mf

        if extract_plate and all_3mf:
            plate_info, plate_bytes = _extract_plate_from_ftps(ftp, all_3mf[0])
        elif extract_plate:
            plate_info = {"ok": False, "error": "no .3mf files found in /cache or /"}
    finally:
        try:
            ftp.quit()
        except Exception:
            try:
                ftp.close()
            except Exception:
                pass

    elapsed_ms = int((time.monotonic() - t0) * 1000)
    return {
        "ok": True,
        "tls_version": tls_version,
        "tls12_fallback": force_tls12,
        "elapsed_ms": elapsed_ms,
        "root_count": len(root_entries),
        "cache_count": len(cache_entries) if cache_entries is not None else None,
        "timelapse_count": len(timelapse_entries) if timelapse_entries is not None else None,
        "sample_3mf": all_3mf[:5],
        "plate": plate_info,
    }, plate_bytes


def check_ftps(host, port, access_code, timeout_s=12.0, extract_plate=False):
    """Verify Implicit FTPS :990 listing and optional plate_1.png extraction."""
    try:
        return _try_ftps_once(host, port, access_code, timeout_s, False, extract_plate)
    except (ssl.SSLError, ftplib.error_perm) as exc:
        if isinstance(exc, ftplib.error_perm) and "522" not in str(exc):
            raise
        return _try_ftps_once(host, port, access_code, timeout_s, True, extract_plate)


# ── CLI formatting and entrypoint ─────────────────────────────────────────────

def _print_mqtt_report(result):
    status = "PASS" if result["ok"] else "FAIL"
    print(f"\n[MQTT :8883] {status} ({result['elapsed_ms']} ms, {result['tls_version']})")
    print(
        f"  messages={result['message_count']} bad_json={result['bad_json_count']} "
        f"snapshot={result['snapshot_received']} print_keys={result['print_key_count']} "
        f"top_keys={result['top_keys']}"
    )
    print(f"  ams_present={result['ams_present']} vt_tray_present={result['vt_tray_present']}")
    if result["push_status"]:
        print(f"  push/cmd status: {result['push_status']}")
    for field, meta in result["summary"].items():
        val = meta["value"]
        typ = meta["type"]
        print(f"  - {field} ({typ}): {val!r}")


def _print_camera_report(result):
    status = "PASS" if result["ok"] else "FAIL"
    print(f"\n[Camera :6000] {status} ({result['elapsed_ms']} ms, {result['tls_version']})")
    print(
        f"  header={result['header']} size={result['size_bytes']} B "
        f"dimensions={result['dimensions']} soi_ok={result['soi_ok']} "
        f"eoi_ok={result['eoi_ok']} trailing_bytes={result['trailing_bytes']}"
    )


def _print_ftps_report(result):
    status = "PASS" if result["ok"] else "FAIL"
    fallback = " (TLS 1.2 fallback)" if result["tls12_fallback"] else ""
    print(f"\n[FTPS :990] {status} ({result['elapsed_ms']} ms, {result['tls_version']}{fallback})")
    print(
        f"  root={result['root_count']} cache={result['cache_count']} "
        f"timelapse={result['timelapse_count']}"
    )
    if result["sample_3mf"]:
        print(f"  sample .3mf: {result['sample_3mf']}")
    plate = result.get("plate")
    if plate is not None:
        if plate.get("ok"):
            print(
                f"  plate extract: PASS ({plate['entry']}, {plate['png_bytes']} B PNG "
                f"from {plate['three_mf_bytes']} B .3mf in {plate['elapsed_ms']} ms, "
                f"sig_ok={plate['png_sig_ok']})"
            )
        else:
            print(f"  plate extract: FAIL ({plate.get('error')})")


def _print_write_light_report(result):
    status = "PASS" if result["ok"] else "FAIL"
    print(f"\n[MQTT Write Test: ledctrl chamber_light] {status} ({result['elapsed_ms']} ms, {result['tls_version']})")
    print(f"  initial_mode={result['initial_mode']} final_mode={result['final_mode']}")
    for step in result["transitions"]:
        step_status = "PASS" if step["ok"] else "FAIL"
        reply_txt = f" reply={step['reply']}" if step.get("reply") is not None else ""
        print(
            f"  - seq={step['seq']} target={step['target']} observed={step['observed']} "
            f"[{step_status}, {step['latency_ms']} ms]{reply_txt}"
        )


def build_parser():
    parser = argparse.ArgumentParser(
        description="Read-only smoke test for Bambu Lab local MQTTS (:8883), camera (:6000), and FTPS (:990)."
    )
    parser.add_argument(
        "--env",
        default=str(DEFAULT_ENV_PATH),
        help=f"Path to env file (default: {DEFAULT_ENV_PATH})",
    )
    parser.add_argument(
        "--init-env",
        action="store_true",
        help="Create env file from printer/relay.env.example with mode 0600 and exit",
    )
    parser.add_argument(
        "--out-dir",
        default=str(DEFAULT_OUT_DIR),
        help=f"Directory for redacted telemetry and snapshots (default: {DEFAULT_OUT_DIR})",
    )
    parser.add_argument("--mqtt-timeout", type=float, default=8.0, help="MQTT wait timeout in seconds")
    parser.add_argument("--camera-timeout", type=float, default=15.0, help="Camera capture timeout in seconds")
    parser.add_argument("--ftps-timeout", type=float, default=12.0, help="FTPS timeout in seconds")
    parser.add_argument("--skip-mqtt", action="store_true", help="Skip MQTTS :8883 check")
    parser.add_argument("--skip-camera", action="store_true", help="Skip camera :6000 check")
    parser.add_argument("--skip-ftps", action="store_true", help="Skip FTPS :990 check")
    parser.add_argument(
        "--extract-plate",
        action="store_true",
        help="Also download first .3mf and extract Metadata/plate_1.png over FTPS",
    )
    parser.add_argument(
        "--test-write-light",
        action="store_true",
        help="Opt-in safe write check: toggle chamber_light via ledctrl and confirm in lights_report",
    )
    parser.add_argument(
        "--light-pause",
        type=float,
        default=1.5,
        help="Pause in seconds between chamber_light transitions (default: 1.5)",
    )
    return parser


def main(argv=None):
    parser = build_parser()
    args = parser.parse_args(argv)

    if args.init_env:
        init_env_file(args.env)
        return 0

    try:
        cfg = resolve_config(args.env)
    except ValueError as exc:
        print(f"Configuration error: {exc}", file=sys.stderr)
        return 2

    errors = validate_live_config(cfg)
    if errors:
        print("Missing or invalid configuration:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        print(f"Env path checked: {Path(args.env).expanduser()}", file=sys.stderr)
        print("Run ./printer/smoke_test.py --init-env to create the template file.", file=sys.stderr)
        return 2

    access_code = cfg["access_code"]
    serial = cfg["serial"]
    host = cfg["host"]
    model_info = detect_model(serial)
    out_dir = Path(args.out_dir).expanduser()
    out_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
    os.chmod(out_dir, 0o700)

    print(
        f"Target: {host} | Serial: {mask_serial(serial)} | "
        f"Detected: {model_info['model']} (camera: {model_info['camera']})"
    )

    executed = 0
    failed = 0

    if args.skip_mqtt:
        print("\n[MQTT :8883] SKIP")
    else:
        executed += 1
        try:
            mqtt_res = check_mqtt(host, cfg["mqtt_port"], access_code, serial, args.mqtt_timeout)
            sanitized_telemetry = sanitize_obj(mqtt_res.pop("telemetry"), access_code, serial)
            mqtt_res["summary"] = sanitize_obj(mqtt_res["summary"], access_code, serial)
            mqtt_res["push_status"] = sanitize_obj(mqtt_res["push_status"], access_code, serial)
            _write_private_file(
                out_dir / "telemetry.json",
                json.dumps(sanitized_telemetry, ensure_ascii=False, indent=2).encode("utf-8"),
            )
            _print_mqtt_report(mqtt_res)
            print(f"  saved: {out_dir / 'telemetry.json'} (mode 0600, redacted)")
            if not mqtt_res["ok"]:
                failed += 1
        except Exception as exc:
            failed += 1
            print(f"\n[MQTT :8883] FAIL: {sanitize_text(exc, access_code, serial)}")

    if args.skip_camera:
        print("\n[Camera :6000] SKIP")
    else:
        executed += 1
        try:
            cam_res, jpeg_bytes = check_camera(host, cfg["camera_port"], access_code, args.camera_timeout)
            _write_private_file(out_dir / "snapshot.jpg", jpeg_bytes)
            _print_camera_report(cam_res)
            print(f"  saved: {out_dir / 'snapshot.jpg'} (mode 0600)")
            if not cam_res["ok"]:
                failed += 1
        except Exception as exc:
            failed += 1
            print(f"\n[Camera :6000] FAIL: {sanitize_text(exc, access_code, serial)}")

    if args.skip_ftps:
        print("\n[FTPS :990] SKIP")
    else:
        executed += 1
        try:
            ftps_res, plate_bytes = check_ftps(
                host,
                cfg["ftps_port"],
                access_code,
                args.ftps_timeout,
                extract_plate=args.extract_plate,
            )
            ftps_res["sample_3mf"] = sanitize_obj(ftps_res["sample_3mf"], access_code, serial)
            if ftps_res.get("plate") is not None:
                ftps_res["plate"] = sanitize_obj(ftps_res["plate"], access_code, serial)
            _print_ftps_report(ftps_res)
            if plate_bytes is not None:
                _write_private_file(out_dir / "plate_1.png", plate_bytes)
                print(f"  saved: {out_dir / 'plate_1.png'} (mode 0600)")
            if args.extract_plate and not (ftps_res.get("plate") or {}).get("ok"):
                failed += 1
        except Exception as exc:
            failed += 1
            print(f"\n[FTPS :990] FAIL: {sanitize_text(exc, access_code, serial)}")

    if args.test_write_light:
        executed += 1
        try:
            write_res = check_mqtt_write_light(
                host,
                cfg["mqtt_port"],
                access_code,
                serial,
                timeout_s=max(12.0, args.mqtt_timeout + 4.0),
                pause_s=args.light_pause,
            )
            write_res["transitions"] = sanitize_obj(write_res["transitions"], access_code, serial)
            _print_write_light_report(write_res)
            if not write_res["ok"]:
                failed += 1
        except Exception as exc:
            failed += 1
            print(f"\n[MQTT Write Test: ledctrl chamber_light] FAIL: {sanitize_text(exc, access_code, serial)}")

    print(f"\nSummary: {executed - failed}/{executed} checks passed.")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
