import importlib.util
from pathlib import Path
import socket
import stat
import struct
import tempfile
import threading
import unittest

REPO_ROOT = Path(__file__).resolve().parent.parent
MODULE_PATH = REPO_ROOT / "printer" / "smoke_test.py"

spec = importlib.util.spec_from_file_location("printer_smoke_test", MODULE_PATH)
smoke = importlib.util.module_from_spec(spec)
spec.loader.exec_module(smoke)


def _send_fragmented(sock, data, chunk_size=3):
    for i in range(0, len(data), chunk_size):
        sock.sendall(data[i:i + chunk_size])


def _make_synthetic_jpeg(width, height, sof_marker=0xC0):
    app0 = b"\xff\xe0" + struct.pack(">H", 6) + b"JFIF"
    sof_payload = struct.pack(">BHHB", 8, height, width, 3) + b"\x01\x11\x00"
    sof = bytes([0xFF, sof_marker]) + struct.pack(">H", 2 + len(sof_payload)) + sof_payload
    return b"\xff\xd8" + app0 + sof + b"\xff\xda\x00\x02\x00\x00\xff\xd9"


class EnvConfigTests(unittest.TestCase):
    def test_load_env_file_parses_variants(self):
        with tempfile.TemporaryDirectory() as tmp:
            env_path = Path(tmp) / "relay.env"
            env_path.write_text(
                "\n".join([
                    "# Leading comment",
                    "",
                    "PRINTER_HOST=192.168.1.53",
                    "export PRINTER_ACCESS_CODE='ab#cd123'",
                    'PRINTER_SERIAL="01P00A000000001"',
                    "PRINTER_NAME=Workshop P1S # main",
                    "INVALID_LINE_WITHOUT_EQUALS",
                    "   =ignored",
                ]),
                encoding="utf-8",
            )
            parsed = smoke.load_env_file(env_path)
            self.assertEqual(parsed["PRINTER_HOST"], "192.168.1.53")
            self.assertEqual(parsed["PRINTER_ACCESS_CODE"], "ab#cd123")
            self.assertEqual(parsed["PRINTER_SERIAL"], "01P00A000000001")
            self.assertEqual(parsed["PRINTER_NAME"], "Workshop P1S # main")
            self.assertNotIn("INVALID_LINE_WITHOUT_EQUALS", parsed)

    def test_load_env_file_missing_returns_empty(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(smoke.load_env_file(Path(tmp) / "missing.env"), {})

    def test_resolve_config_env_overrides_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            env_path = Path(tmp) / "relay.env"
            env_path.write_text(
                "PRINTER_HOST=192.168.1.53\n"
                "PRINTER_ACCESS_CODE=11223344\n"
                "PRINTER_SERIAL=01P00A123456789\n"
                "PRINTER_MQTT_PORT=8884\n",
                encoding="utf-8",
            )
            cfg = smoke.resolve_config(
                env_path,
                environ={"PRINTER_HOST": "192.168.1.215", "PRINTER_CAMERA_PORT": "6001"},
            )
            self.assertEqual(cfg["host"], "192.168.1.215")
            self.assertEqual(cfg["access_code"], "11223344")
            self.assertEqual(cfg["mqtt_port"], 8884)
            self.assertEqual(cfg["camera_port"], 6001)
            self.assertEqual(cfg["ftps_port"], 990)

    def test_resolve_config_rejects_bad_port(self):
        with tempfile.TemporaryDirectory() as tmp:
            env_path = Path(tmp) / "relay.env"
            env_path.write_text("PRINTER_MQTT_PORT=99999\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                smoke.resolve_config(env_path, environ={})

    def test_validate_live_config(self):
        valid = {"host": "192.168.1.53", "access_code": "12345678", "serial": "01P00A123456"}
        self.assertEqual(smoke.validate_live_config(valid), [])

        bad = {"host": "", "access_code": "пароль", "serial": ""}
        errs = smoke.validate_live_config(bad)
        self.assertEqual(len(errs), 3)

        too_long = {"host": "192.168.1.53", "access_code": "a" * 33, "serial": "01P123"}
        self.assertTrue(any("32" in e for e in smoke.validate_live_config(too_long)))

    def test_init_env_file_permissions_and_no_overwrite(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "cfg" / "relay.env"
            created = smoke.init_env_file(target)
            self.assertTrue(created)
            self.assertTrue(target.is_file())
            self.assertEqual(stat.S_IMODE(target.stat().st_mode), 0o600)
            self.assertEqual(stat.S_IMODE(target.parent.stat().st_mode), 0o700)

            target.write_text("PRINTER_HOST=custom\n", encoding="utf-8")
            created_again = smoke.init_env_file(target)
            self.assertFalse(created_again)
            self.assertEqual(target.read_text(encoding="utf-8"), "PRINTER_HOST=custom\n")


class ModelAndRedactionTests(unittest.TestCase):
    def test_detect_model(self):
        self.assertEqual(smoke.detect_model("01P00A000000001")["model"], "P1S")
        self.assertEqual(smoke.detect_model("01p00a000000001")["camera"], "bambu_jpeg:6000")
        self.assertEqual(smoke.detect_model("00M00A000000001")["camera"], "rtsps:322")
        self.assertEqual(smoke.detect_model("01S00A000000001")["model"], "P1P")
        self.assertEqual(smoke.detect_model("03000A000000001")["model"], "A1 mini")
        self.assertEqual(smoke.detect_model("03900A000000001")["model"], "A1")
        self.assertEqual(smoke.detect_model("09400A000000001")["model"], "H2D")
        self.assertEqual(smoke.detect_model("99X00A000000001")["model"], "Unknown Bambu Lab")

    def test_mask_serial(self):
        self.assertEqual(smoke.mask_serial("01P00A123456789"), "01P***89")
        self.assertEqual(smoke.mask_serial("12345"), "***")
        self.assertEqual(smoke.mask_serial(""), "***")

    def test_sanitize_obj_scrubs_secrets_and_url_creds(self):
        raw = {
            "print": {
                "rtsp_url": "rtsps://bblp:TopSecret99@192.168.1.53:322/streaming/live/1",
                "serial": "01P00A123456789",
                "note": "code=TopSecret99",
                "items": ["TopSecret99", ("01P00A123456789", 42)],
            },
            "01P00A123456789": "key-check",
        }
        cleaned = smoke.sanitize_obj(raw, "TopSecret99", "01P00A123456789")
        self.assertEqual(
            cleaned["print"]["rtsp_url"],
            "rtsps://bblp:[REDACTED]@192.168.1.53:322/streaming/live/1",
        )
        self.assertEqual(cleaned["print"]["serial"], "01P***89")
        self.assertEqual(cleaned["print"]["note"], "code=[REDACTED]")
        self.assertEqual(cleaned["print"]["items"], ["[REDACTED]", ("01P***89", 42)])
        self.assertIn("01P***89", cleaned)
        self.assertNotIn("01P00A123456789", cleaned)


class MqttTests(unittest.TestCase):
    def test_remaining_length_round_trip(self):
        values = [0, 127, 128, 16383, 16384, 65535, 2097152]
        for val in values:
            encoded = smoke.encode_remaining_length(val)
            a, b = socket.socketpair()
            try:
                t = threading.Thread(target=a.sendall, args=(encoded,))
                t.start()
                decoded = smoke.decode_remaining_length(b)
                t.join(timeout=2)
                self.assertEqual(decoded, val)
            finally:
                a.close()
                b.close()

        with self.assertRaises(ValueError):
            smoke.encode_remaining_length(-1)
        with self.assertRaises(ValueError):
            smoke.encode_remaining_length(smoke.MAX_MQTT_REMAINING_LENGTH + 1)

        a, b = socket.socketpair()
        try:
            a.sendall(b"\x80\x80\x80\x80\x01")
            with self.assertRaises(ValueError):
                smoke.decode_remaining_length(b)
        finally:
            a.close()
            b.close()

    def test_packet_builders_and_fragmented_round_trip(self):
        connect_pkt = smoke.build_connect_packet("x" * 40, "bblp", "12345678", keepalive=60)
        sub_pkt = smoke.build_subscribe_packet(7, "device/01P123/report", qos=0)
        pub_pkt = smoke.build_publish_packet("device/01P123/request", b'{"a":1}')

        self.assertEqual(connect_pkt[0], 0x10)
        self.assertEqual(sub_pkt[0], 0x82)
        self.assertEqual(pub_pkt[0], 0x30)

        a, b = socket.socketpair()
        try:
            blob = connect_pkt + sub_pkt + pub_pkt
            t = threading.Thread(target=_send_fragmented, args=(a, blob, 2))
            t.start()

            h1, body1 = smoke.read_mqtt_packet(b)
            self.assertEqual(h1, 0x10)
            self.assertIn(b"MQTT", body1)
            self.assertIn(b"x" * 23, body1)
            self.assertNotIn(b"x" * 24, body1)
            self.assertEqual(body1[6:8], bytes([4, 0xC2]))

            h2, body2 = smoke.read_mqtt_packet(b)
            self.assertEqual(h2, 0x82)
            self.assertEqual(struct.unpack("!H", body2[:2])[0], 7)

            h3, body3 = smoke.read_mqtt_packet(b)
            topic, payload, qos, pid = smoke.parse_publish_body(h3, body3)
            self.assertEqual(topic, "device/01P123/request")
            self.assertEqual(payload, b'{"a":1}')
            self.assertEqual(qos, 0)
            self.assertIsNone(pid)

            t.join(timeout=2)
        finally:
            a.close()
            b.close()

    def test_parse_publish_qos1(self):
        topic_bytes = b"device/01P/report"
        body = struct.pack("!H", len(topic_bytes)) + topic_bytes + struct.pack("!H", 42) + b"{}"
        topic, payload, qos, pid = smoke.parse_publish_body(0x32, body)
        self.assertEqual(topic, "device/01P/report")
        self.assertEqual(payload, b"{}")
        self.assertEqual(qos, 1)
        self.assertEqual(pid, 42)

    def test_deep_merge_state_replaces_lists(self):
        base = {
            "print": {
                "gcode_state": "RUNNING",
                "nozzle_temper": 220.0,
                "hms": [{"attr": 1, "code": 2}],
                "ams": {"humidity": "3", "ams": [{"id": "0"}]},
            }
        }
        delta = {
            "print": {
                "mc_percent": 55,
                "hms": [],
                "ams": {"humidity": "2"},
            }
        }
        merged = smoke.deep_merge_state(base, delta)
        self.assertEqual(merged["print"]["gcode_state"], "RUNNING")
        self.assertEqual(merged["print"]["nozzle_temper"], 220.0)
        self.assertEqual(merged["print"]["mc_percent"], 55)
        self.assertEqual(merged["print"]["hms"], [])
        self.assertEqual(merged["print"]["ams"], {"humidity": "2", "ams": [{"id": "0"}]})
        # Original dict remains untouched
        self.assertEqual(len(base["print"]["hms"]), 1)


class CameraAndFtpsTests(unittest.TestCase):
    def test_build_camera_auth_layout(self):
        pkt = smoke.build_camera_auth("87654321")
        self.assertEqual(len(pkt), 80)
        self.assertEqual(struct.unpack("<IIII", pkt[:16]), (0x40, 0x3000, 0, 0))
        self.assertEqual(pkt[16:48], b"bblp".ljust(32, b"\x00"))
        self.assertEqual(pkt[48:80], b"87654321".ljust(32, b"\x00"))

        with self.assertRaises(ValueError):
            smoke.build_camera_auth("")
        with self.assertRaises(ValueError):
            smoke.build_camera_auth("a" * 33)
        with self.assertRaises(ValueError):
            smoke.build_camera_auth("код")

    def test_read_camera_frame_valid_and_errors(self):
        payload = _make_synthetic_jpeg(640, 480)
        frame = struct.pack("<IIII", len(payload), 0, 1, 0) + payload
        a, b = socket.socketpair()
        try:
            t = threading.Thread(target=_send_fragmented, args=(a, frame, 5))
            t.start()
            hdr, body = smoke.read_camera_frame(b, max_size=4096)
            t.join(timeout=2)
            self.assertEqual(hdr[0], len(payload))
            self.assertEqual(body, payload)
        finally:
            a.close()
            b.close()

        # Oversized frame rejected
        a, b = socket.socketpair()
        try:
            a.sendall(struct.pack("<IIII", 5000, 0, 0, 0))
            with self.assertRaises(ValueError):
                smoke.read_camera_frame(b, max_size=1024)
        finally:
            a.close()
            b.close()

        # Truncated EOF rejected
        a, b = socket.socketpair()
        try:
            a.sendall(struct.pack("<IIII", 100, 0, 0, 0) + b"short")
            a.shutdown(socket.SHUT_WR)
            with self.assertRaises(EOFError):
                smoke.read_camera_frame(b, max_size=1024)
        finally:
            a.close()
            b.close()

    def test_parse_jpeg_dimensions(self):
        self.assertEqual(smoke.parse_jpeg_dimensions(_make_synthetic_jpeg(1280, 720, 0xC0)), (1280, 720))
        self.assertEqual(smoke.parse_jpeg_dimensions(_make_synthetic_jpeg(1920, 1080, 0xC2)), (1920, 1080))
        self.assertIsNone(smoke.parse_jpeg_dimensions(b"not a jpeg"))
        self.assertIsNone(smoke.parse_jpeg_dimensions(b"\xff\xd8\xff\xd9"))

    def test_implicit_ftps_init_does_not_fail(self):
        ctx = smoke._unverified_tls_context()
        client = smoke.ImplicitFTP_TLS(context=ctx)
        self.assertIsNone(client.sock)
        self.assertTrue(client._implicit_tls_ready)


class WriteLightHelperTests(unittest.TestCase):
    def test_extract_chamber_light(self):
        self.assertEqual(
            smoke.extract_chamber_light({"print": {"lights_report": [{"node": "chamber_light", "mode": "ON"}]}}),
            "on",
        )
        self.assertEqual(
            smoke.extract_chamber_light({"print": {"lights_report": [{"node": "work_light", "mode": "on"}, {"node": "chamber_light", "mode": "off"}]}}),
            "off",
        )
        self.assertEqual(smoke.extract_chamber_light({"print": {"lights_report": []}}), "unknown")
        self.assertEqual(smoke.extract_chamber_light({}), "unknown")

    def test_build_ledctrl_payload_and_validation(self):
        payload = smoke.build_ledctrl_payload(3, "on")
        self.assertEqual(
            payload,
            {
                "system": {
                    "sequence_id": "3",
                    "command": "ledctrl",
                    "led_node": "chamber_light",
                    "led_mode": "on",
                    "led_on_time": 500,
                    "led_off_time": 500,
                    "loop_times": 0,
                    "interval_time": 0,
                }
            },
        )
        with self.assertRaises(ValueError):
            smoke.build_ledctrl_payload(1, "flashing")


if __name__ == "__main__":
    unittest.main()
