#!/usr/bin/env python3
"""Zero-terminal setup helper for the plainprinter Plasma 6 plasmoid.

Pure Python 3 stdlib. Subcommands emit a single JSON object on stdout and
never print PRINTER_ACCESS_CODE or unmasked PRINTER_SERIAL.

  prepare-inbox                    ensure ~/.config/plainprinter (0700), clear inbox.ini
  status [--env PATH]              report non-secret config, relay service, and /health state
  discover [--timeout 3.5]         best-effort Bambu Lab SSDP LAN discovery (ports 2021/1990)
  apply [--env PATH] [--inbox PATH] [--no-systemd]
                                   consume hex-encoded inbox.ini, write 0600 relay.env,
                                   install/restart plainprinter-relay.service, verify /health
"""
import argparse
import configparser
import json
import os
from pathlib import Path
import re
import shutil
import socket
import struct
import subprocess
import sys
import time
from urllib.request import urlopen

CONFIG_DIR = Path.home() / ".config" / "plainprinter"
ENV_FILE = CONFIG_DIR / "relay.env"
INBOX_FILE = CONFIG_DIR / "inbox.ini"
RELAY_DEST = Path.home() / ".local" / "share" / "plainprinter"
UNIT_DEST = Path.home() / ".config" / "systemd" / "user"
UNIT_NAME = "plainprinter-relay.service"
HERE = Path(__file__).resolve().parent

MODEL_PREFIXES = {
    "00M": ("X1C", "rtsps"),
    "00W": ("X1", "rtsps"),
    "03W": ("X1E", "rtsps"),
    "01S": ("P1P", "bambu_jpeg"),
    "01P": ("P1S", "bambu_jpeg"),
    "030": ("A1 mini", "bambu_jpeg"),
    "039": ("A1", "bambu_jpeg"),
    "094": ("H2D", "rtsps"),
}

SSDP_GROUP = "239.255.255.250"
SSDP_PORTS = (2021, 1990)
SSDP_MSEARCH = (
    "M-SEARCH * HTTP/1.1\r\n"
    f"HOST: {SSDP_GROUP}:1990\r\n"
    'MAN: "ssdp:discover"\r\n'
    "MX: 2\r\n"
    "ST: urn:bambulab-com:device:3dprinter:1\r\n"
    "\r\n"
).encode("ascii")


def _ensure_private_dir(path):
    d = Path(path).expanduser()
    d.mkdir(parents=True, exist_ok=True, mode=0o700)
    os.chmod(d, 0o700)
    return d


def _detect_model(serial):
    prefix = (serial or "").strip().upper()[:3]
    return MODEL_PREFIXES.get(prefix, ("Bambu Lab", "bambu_jpeg"))


def _mask_serial(serial):
    text = (serial or "").strip()
    if len(text) < 6:
        return "***" if text else ""
    return f"{text[:3]}***{text[-2:]}"


def load_env_file(path):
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


def _parse_port(raw, default=8789):
    try:
        port = int(str(raw).strip())
    except (TypeError, ValueError):
        return default
    return port if 1024 <= port <= 65535 else default


def _parse_bool(raw, default=False):
    if raw is None or str(raw).strip() == "":
        return default
    return str(raw).strip().lower() in ("1", "true", "yes", "on")


def _sanitize_env_value(val):
    return str(val or "").replace("\r", "").replace("\n", "").strip()


def _format_env(vars_dict):
    lines = [
        "# Настройки подключения к принтеру Bambu Lab (права 0600).",
        "# Файл управляется диалогом настроек plainprinter или вручную.",
        f"PRINTER_HOST={_sanitize_env_value(vars_dict.get('PRINTER_HOST', '192.168.1.53'))}",
        f"PRINTER_ACCESS_CODE={_sanitize_env_value(vars_dict.get('PRINTER_ACCESS_CODE', ''))}",
        f"PRINTER_SERIAL={_sanitize_env_value(vars_dict.get('PRINTER_SERIAL', ''))}",
        f"PRINTER_NAME={_sanitize_env_value(vars_dict.get('PRINTER_NAME', ''))}",
        f"PRINTER_RELAY_PORT={_sanitize_env_value(vars_dict.get('PRINTER_RELAY_PORT', '8789'))}",
        f"PRINTER_ALLOW_CONTROL={_sanitize_env_value(vars_dict.get('PRINTER_ALLOW_CONTROL', '0'))}",
    ]
    # Preserve any optional advanced keys the user may have added manually.
    known = {
        "PRINTER_HOST",
        "PRINTER_ACCESS_CODE",
        "PRINTER_SERIAL",
        "PRINTER_NAME",
        "PRINTER_RELAY_PORT",
        "PRINTER_ALLOW_CONTROL",
    }
    for key in sorted(vars_dict.keys()):
        if key not in known and re.fullmatch(r"[A-Z0-9_]+", key):
            lines.append(f"{key}={_sanitize_env_value(vars_dict[key])}")
    return "\n".join(lines) + "\n"


def _write_env_atomic(env_path, content):
    target = Path(env_path).expanduser()
    _ensure_private_dir(target.parent)
    tmp_path = target.with_name(f".{target.name}.{os.getpid()}.tmp")
    fd = os.open(str(tmp_path), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(content)
    except Exception:
        try:
            tmp_path.unlink()
        except OSError:
            pass
        raise
    os.chmod(tmp_path, 0o600)
    os.replace(tmp_path, target)
    os.chmod(target, 0o600)


def decode_inbox_ini(path):
    """Read and hex-decode entries from the [setup] section of inbox.ini."""
    inbox = Path(path).expanduser()
    if not inbox.is_file():
        return {}
    parser = configparser.RawConfigParser()
    parser.optionxform = str
    parser.read(inbox, encoding="utf-8")
    if not parser.has_section("setup"):
        return {}
    out = {}
    for key, raw in parser.items("setup"):
        text = str(raw or "").strip()
        if not text:
            out[key] = ""
            continue
        try:
            out[key] = bytes.fromhex(text).decode("utf-8")
        except ValueError as exc:
            raise ValueError(f"invalid hex encoding for field {key!r}") from exc
    return out


def parse_ssdp_packet(raw_text, sender_ip=""):
    """Parse one Bambu Lab SSDP announce/reply packet into a discovery entry."""
    if not raw_text:
        return None
    headers = {}
    for line in raw_text.splitlines():
        if ":" not in line:
            continue
        k, v = line.split(":", 1)
        headers[k.strip().lower()] = v.strip()

    usn = headers.get("usn", "")
    st = headers.get("st", headers.get("nt", ""))
    location = headers.get("location", "")
    dev_model = headers.get("devmodel.bambu.com", "")
    dev_name = headers.get("devname.bambu.com", "")
    is_bambu = (
        "bambulab" in st.lower()
        or "bambu" in raw_text.lower()
        or bool(dev_model)
        or bool(dev_name)
    )
    if not is_bambu:
        return None

    host = sender_ip.strip()
    if location and not host:
        host = location.strip()
    elif location:
        m = re.match(r"^(?:https?://)?([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+|[A-Za-z0-9.-]+)", location.strip())
        if m:
            host = m.group(1)

    serial = ""
    if usn:
        candidate = usn.strip()
        if candidate.lower().startswith("uuid:"):
            candidate = candidate[5:]
        candidate = candidate.split("::", 1)[0].strip()
        if candidate:
            serial = candidate

    if not host and not serial:
        return None

    model_name, camera_mode = _detect_model(serial)
    return {
        "host": host,
        "serial": serial,
        "serial_masked": _mask_serial(serial),
        "model": dev_model or model_name,
        "camera": camera_mode,
        "name": dev_name or f"Bambu {model_name}",
    }


def _check_systemd_unit():
    unit_file = UNIT_DEST / UNIT_NAME
    installed = unit_file.is_file()
    active = False
    if shutil.which("systemctl") is not None:
        res = subprocess.run(
            ["systemctl", "--user", "is-active", UNIT_NAME],
            capture_output=True,
            text=True,
            timeout=5,
        )
        active = res.returncode == 0 and res.stdout.strip() == "active"
    return installed, active


def _probe_health(port, timeout=1.5):
    try:
        with urlopen(f"http://127.0.0.1:{port}/health", timeout=timeout) as resp:
            if resp.status == 200:
                return json.loads(resp.read().decode("utf-8"))
    except Exception:
        return None
    return None


def _emit(obj):
    print(json.dumps(obj, ensure_ascii=False))


def cmd_prepare_inbox(args):
    inbox = Path(args.inbox).expanduser()
    _ensure_private_dir(inbox.parent)
    if inbox.exists():
        try:
            inbox.unlink()
        except OSError:
            pass
    _emit({"ok": True, "inbox": str(inbox)})
    return 0


def cmd_status(args):
    env_vars = load_env_file(args.env)
    serial = env_vars.get("PRINTER_SERIAL", "").strip()
    model, camera = _detect_model(serial)
    port = _parse_port(env_vars.get("PRINTER_RELAY_PORT"), 8789)
    installed, active = _check_systemd_unit()
    health = _probe_health(port) if active else None
    _emit({
        "ok": True,
        "host": env_vars.get("PRINTER_HOST", "192.168.1.53").strip() or "192.168.1.53",
        "name": env_vars.get("PRINTER_NAME", "").strip(),
        "relay_port": port,
        "allow_control": _parse_bool(env_vars.get("PRINTER_ALLOW_CONTROL"), False),
        "has_serial": bool(serial),
        "serial_masked": _mask_serial(serial),
        "has_access_code": bool(env_vars.get("PRINTER_ACCESS_CODE", "").strip()),
        "model": model,
        "camera": camera,
        "ffmpeg_installed": shutil.which("ffmpeg") is not None,
        "service_installed": installed,
        "service_active": active,
        "connection": (health or {}).get("connection", "offline" if not active else "connecting"),
    })
    return 0


def cmd_discover(args):
    timeout_s = max(0.5, min(10.0, float(args.timeout)))
    sockets = []
    found = {}
    try:
        for port in SSDP_PORTS:
            sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            try:
                sock.bind(("", port))
                mreq = struct.pack("4sl", socket.inet_aton(SSDP_GROUP), socket.INADDR_ANY)
                sock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, mreq)
            except OSError:
                pass
            sock.settimeout(0.3)
            sockets.append(sock)

        # Also send an active M-SEARCH probe from an ephemeral UDP socket.
        try:
            probe = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
            probe.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 2)
            probe.settimeout(0.3)
            probe.sendto(SSDP_MSEARCH, (SSDP_GROUP, 1990))
            sockets.append(probe)
        except OSError:
            pass

        deadline = time.monotonic() + timeout_s
        while time.monotonic() < deadline:
            for sock in sockets:
                try:
                    data, addr = sock.recvfrom(4096)
                except OSError:
                    continue
                text = data.decode("utf-8", errors="replace")
                entry = parse_ssdp_packet(text, addr[0] if addr else "")
                if entry:
                    key = entry["serial"] or entry["host"]
                    if key not in found:
                        found[key] = entry
    finally:
        for sock in sockets:
            try:
                sock.close()
            except OSError:
                pass

    _emit({"ok": True, "printers": list(found.values())})
    return 0


def _install_and_restart_systemd():
    relay_src = HERE / "relay.py"
    unit_src = HERE / UNIT_NAME
    if not relay_src.is_file() or not unit_src.is_file():
        raise FileNotFoundError("bundled relay.py or plainprinter-relay.service not found next to setup.py")
    RELAY_DEST.mkdir(parents=True, exist_ok=True)
    UNIT_DEST.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(relay_src, RELAY_DEST / "relay.py")
    os.chmod(RELAY_DEST / "relay.py", 0o755)
    shutil.copyfile(unit_src, UNIT_DEST / UNIT_NAME)
    os.chmod(UNIT_DEST / UNIT_NAME, 0o644)
    subprocess.run(["systemctl", "--user", "daemon-reload"], check=True, timeout=15)
    subprocess.run(["systemctl", "--user", "enable", "--now", UNIT_NAME], check=True, timeout=15)
    subprocess.run(["systemctl", "--user", "restart", UNIT_NAME], check=True, timeout=15)


def cmd_apply(args):
    inbox = Path(args.inbox).expanduser()
    env_path = Path(args.env).expanduser()
    try:
        incoming = decode_inbox_ini(inbox)
    except Exception as exc:
        _emit({"ok": False, "error": str(exc)})
        return 1
    finally:
        if inbox.exists():
            try:
                inbox.unlink()
            except OSError:
                pass

    existing = load_env_file(env_path)
    merged = dict(existing)

    host = _sanitize_env_value(incoming.get("host")) or existing.get("PRINTER_HOST", "").strip()
    serial = _sanitize_env_value(incoming.get("serial")) or existing.get("PRINTER_SERIAL", "").strip()
    access_code = _sanitize_env_value(incoming.get("access_code")) or existing.get("PRINTER_ACCESS_CODE", "").strip()
    name = _sanitize_env_value(incoming["name"]) if "name" in incoming else existing.get("PRINTER_NAME", "").strip()
    port_raw = _sanitize_env_value(incoming.get("relay_port")) or existing.get("PRINTER_RELAY_PORT", "8789")
    allow_raw = incoming.get("allow_control")
    if allow_raw is None or str(allow_raw).strip() == "":
        allow_control = _parse_bool(existing.get("PRINTER_ALLOW_CONTROL"), False)
    else:
        allow_control = _parse_bool(allow_raw, False)

    errors = []
    if not host:
        errors.append("Printer host / IP is required")
    if not serial:
        errors.append("Serial number (SN) is required")
    if not access_code:
        errors.append("LAN Access Code is required")
    else:
        try:
            raw_code = access_code.encode("ascii")
        except UnicodeEncodeError:
            errors.append("LAN Access Code must contain ASCII characters only")
        else:
            if len(raw_code) > 32:
                errors.append("LAN Access Code must be at most 32 ASCII bytes")
    try:
        port = int(str(port_raw).strip())
    except ValueError:
        port = -1
    if not (1024 <= port <= 65535):
        errors.append("Relay port must be between 1024 and 65535")

    if errors:
        _emit({"ok": False, "error": "; ".join(errors)})
        return 2

    merged["PRINTER_HOST"] = host
    merged["PRINTER_SERIAL"] = serial
    merged["PRINTER_ACCESS_CODE"] = access_code
    merged["PRINTER_NAME"] = name
    merged["PRINTER_RELAY_PORT"] = str(port)
    merged["PRINTER_ALLOW_CONTROL"] = "1" if allow_control else "0"

    _write_env_atomic(env_path, _format_env(merged))

    service_active = False
    connection = "unverified"
    message = "Saved relay.env (mode 0600)"

    if not args.no_systemd:
        try:
            _install_and_restart_systemd()
        except Exception as exc:
            _emit({"ok": False, "error": f"Saved relay.env, but failed to start systemd service: {exc}"})
            return 1
        _installed, service_active = _check_systemd_unit()
        deadline = time.monotonic() + 5.0
        health = None
        while time.monotonic() < deadline:
            health = _probe_health(port, timeout=1.0)
            if health and health.get("connection") == "online":
                break
            time.sleep(0.4)
        connection = (health or {}).get("connection", "offline" if not service_active else "connecting")
        message = "Relay started and connected" if connection == "online" else f"Relay started (state: {connection})"

    model, camera = _detect_model(serial)
    _emit({
        "ok": True,
        "host": host,
        "name": name,
        "relay_port": port,
        "allow_control": allow_control,
        "serial_masked": _mask_serial(serial),
        "has_serial": True,
        "has_access_code": True,
        "model": model,
        "camera": camera,
        "ffmpeg_needed": camera == "rtsps" and shutil.which("ffmpeg") is None,
        "service_active": service_active,
        "connection": connection,
        "message": message,
    })
    return 0


def build_parser():
    parser = argparse.ArgumentParser(description="Setup helper for plainprinter.")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_prep = sub.add_parser("prepare-inbox")
    p_prep.add_argument("--inbox", default=str(INBOX_FILE))

    p_stat = sub.add_parser("status")
    p_stat.add_argument("--env", default=str(ENV_FILE))

    p_disc = sub.add_parser("discover")
    p_disc.add_argument("--timeout", type=float, default=3.5)

    p_apply = sub.add_parser("apply")
    p_apply.add_argument("--env", default=str(ENV_FILE))
    p_apply.add_argument("--inbox", default=str(INBOX_FILE))
    p_apply.add_argument("--no-systemd", action="store_true")
    return parser


def main(argv=None):
    args = build_parser().parse_args(argv)
    if args.cmd == "prepare-inbox":
        return cmd_prepare_inbox(args)
    if args.cmd == "status":
        return cmd_status(args)
    if args.cmd == "discover":
        return cmd_discover(args)
    if args.cmd == "apply":
        return cmd_apply(args)
    return 2


if __name__ == "__main__":
    sys.exit(main())
