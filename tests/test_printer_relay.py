import importlib.util
import json
import os
from pathlib import Path
import tempfile
import threading
import time
import unittest
from urllib.error import HTTPError
from urllib.request import Request, urlopen

REPO_ROOT = Path(__file__).resolve().parent.parent
MODULE_PATH = REPO_ROOT / "printer" / "relay.py"

spec = importlib.util.spec_from_file_location("printer_relay", MODULE_PATH)
relay = importlib.util.module_from_spec(spec)
spec.loader.exec_module(relay)

SAMPLE_JPEG = b"\xff\xd8\xff\xe0\x00\x04JF\xff\xd9"
SAMPLE_PNG = b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"


class ProfileAndNormalizationTests(unittest.TestCase):
    def test_resolve_profiles_universal(self):
        p1s = relay.resolve_profile("01P00A123456789")
        self.assertEqual(p1s["model"], "P1S")
        self.assertEqual(p1s["camera"], "bambu_jpeg")
        self.assertFalse(p1s["has_chamber_sensor"])
        self.assertTrue(p1s["has_aux_fan"])
        self.assertTrue(p1s["has_chamber_fan"])

        x1c = relay.resolve_profile("00M00A123456789")
        self.assertEqual(x1c["model"], "X1C")
        self.assertEqual(x1c["camera"], "rtsps")
        self.assertTrue(x1c["has_chamber_sensor"])

        a1 = relay.resolve_profile("03900A123456789")
        self.assertEqual(a1["model"], "A1")
        self.assertFalse(a1["has_aux_fan"])
        self.assertFalse(a1["has_chamber_fan"])

        h2d = relay.resolve_profile("09400A123456789")
        self.assertEqual(h2d["model"], "H2D")
        self.assertEqual(h2d["camera"], "rtsps")

        override = relay.resolve_profile("99X00A000000001", model_override="A1_mini")
        self.assertEqual(override["model"], "A1 mini")

        fallback = relay.resolve_profile("99X00A000000001")
        self.assertEqual(fallback["model"], "Bambu Lab")

    def test_real_p1s_payload_normalization(self):
        raw_print = {
            "nozzle_temper": 32.15625,
            "nozzle_target_temper": 0,
            "bed_temper": 28.3125,
            "bed_target_temper": 0,
            "chamber_temper": 5,
            "heatbreak_fan_speed": "0",
            "cooling_fan_speed": "15",
            "big_fan1_speed": "8",
            "big_fan2_speed": "5",
            "mc_percent": 100,
            "mc_remaining_time": 0,
            "spd_mag": 100,
            "spd_lvl": 2,
            "print_error": 0,
            "wifi_signal": "-51dBm",
            "gcode_state": "FINISH",
            "subtask_name": "HyperSnap_Launcher_(No_AMS_single_colour)_plate_2",
            "gcode_file": "",
            "stg_cur": 255,
            "layer_num": 25,
            "total_layer_num": 25,
            "nozzle_diameter": "0.4",
            "nozzle_type": "stainless_steel",
            "printer": {"print_time": 14},
            "hms": [{"attr": 50336000, "code": 131073, "action": 0}],
            "ams": {"ams": [], "tray_now": "254"},
            "vt_tray": {"id": "254", "tray_type": "", "tray_color": "00000000", "remain": 0},
            "lights_report": [{"node": "chamber_light", "mode": "on"}],
        }
        norm = relay.normalize_telemetry(
            raw_print,
            relay.resolve_profile("01P00A123456789"),
            {"connection": "online", "serial": "01P00A123456789", "allow_control": False},
        )
        self.assertTrue(norm["read_only"])
        self.assertEqual(norm["printer"]["model"], "P1S")
        self.assertEqual(norm["printer"]["serial_masked"], "01P***89")
        self.assertEqual(norm["printer"]["print_hours"], 14)
        self.assertEqual(norm["job"]["state"], "FINISH")
        self.assertEqual(norm["job"]["name"], "HyperSnap_Launcher_(No_AMS_single_colour)_plate_2")
        self.assertEqual(norm["job"]["stage_name"], "")
        self.assertFalse(norm["temps"]["chamber"]["supported"])
        self.assertIsNone(norm["temps"]["chamber"]["actual"])
        self.assertEqual(norm["mechanics"]["fans"]["cooling"], 100)
        self.assertEqual(norm["mechanics"]["fans"]["aux"], 53)
        self.assertEqual(norm["mechanics"]["fans"]["chamber"], 33)
        self.assertEqual(norm["mechanics"]["light"], "on")
        self.assertEqual(norm["diagnostics"]["wifi_dbm"], -51)
        self.assertEqual(
            norm["diagnostics"]["hms"],
            [{"code": "0300-1100-0002-0001", "severity": "serious", "module": "MC"}],
        )
        self.assertFalse(norm["ams"]["present"])
        self.assertEqual(norm["ams"]["units"], [])
        self.assertTrue(norm["external_spool"]["empty"])

    def test_x1c_shows_chamber_and_a1_hides_aux_chamber_fans(self):
        raw_print = {
            "chamber_temper": 43.4,
            "cooling_fan_speed": "10",
            "big_fan1_speed": "12",
            "big_fan2_speed": "6",
        }
        x1c = relay.normalize_telemetry(raw_print, relay.resolve_profile("00M123"), {"connection": "online"})
        self.assertTrue(x1c["temps"]["chamber"]["supported"])
        self.assertEqual(x1c["temps"]["chamber"]["actual"], 43.4)
        self.assertEqual(x1c["mechanics"]["fans"]["aux"], 80)
        self.assertEqual(x1c["mechanics"]["fans"]["chamber"], 40)

        a1 = relay.normalize_telemetry(raw_print, relay.resolve_profile("039123"), {"connection": "online"})
        self.assertFalse(a1["temps"]["chamber"]["supported"])
        self.assertIsNone(a1["mechanics"]["fans"]["aux"])
        self.assertIsNone(a1["mechanics"]["fans"]["chamber"])

    def test_ams_2_pro_normalization(self):
        raw_print = {
            "gcode_state": "RUNNING",
            "ams": {
                "tray_now": "1",
                "ams": [
                    {
                        "id": "0",
                        "humidity": "4",
                        "humidity_raw": "22",
                        "temp": "45.5",
                        "dry_time": 192,
                        "tray": [
                            {"id": "0", "tray_type": "PLA", "tray_color": "FF3344FF", "remain": 85},
                            {"id": "1", "tray_type": "PETG", "tray_color": "112233FF", "remain": 60},
                            {"id": "2", "tray_type": "ABS", "tray_color": "FFFFFF", "remain": -1},
                            {"id": "3", "tray_type": "", "tray_info_idx": "", "tray_color": "00000000", "remain": 0},
                        ],
                    },
                    {
                        "id": "1",
                        "humidity": "2",
                        "humidity_raw": "0",
                        "temp": "0.0",
                        "dry_time": 0,
                        "tray": [
                            {"id": "0", "tray_type": "TPU", "tray_color": "00FF00FF", "remain": 40},
                        ],
                    },
                ],
            },
            "vt_tray": {"id": "254", "tray_type": "PLA", "tray_color": "123456FF", "remain": 50},
        }
        norm = relay.normalize_telemetry(raw_print, relay.resolve_profile("01P123"), {"connection": "online"})
        self.assertTrue(norm["ams"]["present"])
        self.assertEqual(len(norm["ams"]["units"]), 2)
        u0 = norm["ams"]["units"][0]
        self.assertEqual(u0["humidity_level"], 4)
        self.assertEqual(u0["humidity_pct"], 22.0)
        self.assertEqual(u0["temp"], 45.5)
        self.assertTrue(u0["drying"])
        self.assertEqual(u0["dry_time_min"], 192)
        self.assertFalse(u0["trays"][0]["active"])
        self.assertEqual(u0["trays"][0]["color"], "#FF3344")
        self.assertTrue(u0["trays"][1]["active"])
        self.assertEqual(u0["trays"][1]["remain"], 60)
        self.assertIsNone(u0["trays"][2]["remain"])
        self.assertTrue(u0["trays"][3]["empty"])

        u1 = norm["ams"]["units"][1]
        self.assertIsNone(u1["humidity_pct"])
        self.assertIsNone(u1["temp"])
        self.assertFalse(u1["drying"])

        self.assertFalse(norm["external_spool"]["empty"])
        self.assertFalse(norm["external_spool"]["active"])

    def test_deep_merge_replaces_hms_list(self):
        base = {"hms": [{"attr": 1, "code": 2}], "nozzle_temper": 200.0}
        merged = relay.deep_merge_state(base, {"hms": []})
        self.assertEqual(merged["hms"], [])
        self.assertEqual(merged["nozzle_temper"], 200.0)

    def test_sanitize_bind_host_and_model_limits(self):
        self.assertEqual(relay.sanitize_bind_host("127.0.0.1", allow_control=True), "127.0.0.1")
        self.assertEqual(relay.sanitize_bind_host("localhost", allow_control=True), "127.0.0.1")
        self.assertEqual(relay.sanitize_bind_host("192.168.1.10", allow_control=True), "192.168.1.10")
        self.assertEqual(relay.sanitize_bind_host("10.8.0.2", allow_control=True), "10.8.0.2")
        self.assertEqual(relay.sanitize_bind_host("0.0.0.0", allow_control=True), "127.0.0.1")
        self.assertEqual(relay.sanitize_bind_host("::", allow_control=True), "127.0.0.1")
        self.assertEqual(relay.sanitize_bind_host("8.8.8.8", allow_control=True), "127.0.0.1")
        self.assertEqual(relay.sanitize_bind_host("0.0.0.0", allow_control=False), "0.0.0.0")

        p1s = relay.normalize_telemetry({}, relay.resolve_profile("01P123"), {"connection": "online"})
        self.assertEqual(p1s["limits"]["nozzle_max"], 300)
        self.assertEqual(p1s["limits"]["bed_max"], 100)
        a1m = relay.normalize_telemetry({}, relay.resolve_profile("030123"), {"connection": "online"})
        self.assertEqual(a1m["limits"]["bed_max"], 80)
        h2d = relay.normalize_telemetry({}, relay.resolve_profile("094123"), {"connection": "online"})
        self.assertEqual(h2d["limits"]["nozzle_max"], 350)
        self.assertEqual(h2d["limits"]["bed_max"], 120)


class LifecycleAndHttpTests(unittest.TestCase):
    def _make_cfg(self, cache_dir):
        return {
            "env_path": str(Path(cache_dir) / "relay.env"),
            "host": "192.168.1.53",
            "access_code": "UltraSecret8",
            "serial": "01P00A123456789",
            "name": "Test P1S",
            "model_override": "auto",
            "relay_host": "127.0.0.1",
            "relay_port": 0,
            "mqtt_port": 8883,
            "camera_port": 6000,
            "ftps_port": 990,
            "camera_mode": "auto",
            "camera_idle_sec": 1,
            "ftps_enabled": True,
            "pushall_interval_sec": 300,
            "allow_control": False,
            "cache_dir": str(cache_dir),
        }

    def test_camera_on_demand_and_idle_shutdown(self):
        with tempfile.TemporaryDirectory() as tmp:
            state = relay.RelayState(self._make_cfg(tmp))
            stop = threading.Event()
            calls = []

            def fake_fetch(_cfg):
                calls.append(time.monotonic())
                return SAMPLE_JPEG

            cam = relay.CameraManager(state, stop, frame_fetcher=fake_fetch)
            self.assertFalse(cam.status_info()["active"])
            frame, err = cam.get_snapshot(timeout=2.0)
            self.assertEqual(err, "")
            self.assertEqual(frame, SAMPLE_JPEG)
            self.assertTrue(cam.status_info()["active"])
            time.sleep(1.4)
            self.assertFalse(cam.status_info()["active"])
            stop.set()

    def test_plate_cache_hit_and_lru_eviction(self):
        with tempfile.TemporaryDirectory() as tmp:
            state = relay.RelayState(self._make_cfg(tmp))
            state.merge_payload({"print": {"subtask_name": "model_plate_1", "gcode_file": ""}})
            stop = threading.Event()
            fetches = []

            def fake_ftps(_cfg, candidates):
                fetches.append(candidates[0])
                return "/cache/model_plate_1.3mf", 12345, SAMPLE_PNG

            plates = relay.PlateCacheManager(state, stop, ftps_fetcher=fake_ftps)
            plates.sync_once()
            self.assertTrue(plates.status_info()["available"])
            data, etag = plates.get_plate_bytes()
            self.assertEqual(data, SAMPLE_PNG)
            self.assertTrue(len(etag) == 24)
            self.assertEqual(len(fetches), 1)

            # Second sync for same job hits memory/disk cache without fetching
            plates.sync_once()
            self.assertEqual(len(fetches), 1)

            # LRU eviction keeps at most MAX_PLATE_CACHE_FILES files
            cache_dir = plates._cache_dir()
            for idx in range(relay.MAX_PLATE_CACHE_FILES + 5):
                p = cache_dir / f"old_{idx:02d}.png"
                p.write_bytes(SAMPLE_PNG)
                os.utime(p, (1000 + idx, 1000 + idx))
            plates._prune_cache()
            remaining = list(cache_dir.glob("*.png"))
            self.assertLessEqual(len(remaining), relay.MAX_PLATE_CACHE_FILES)

    def test_http_server_endpoints_security_and_no_secret_leak(self):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = self._make_cfg(tmp)
            state = relay.RelayState(cfg)
            state.merge_payload({
                "print": {
                    "gcode_state": "RUNNING",
                    "mc_percent": 42,
                    "subtask_name": "benchy",
                    "nozzle_temper": 215.2,
                    "nozzle_target_temper": 220,
                    "bed_temper": 60.1,
                    "bed_target_temper": 60,
                    "chamber_temper": 5,
                    "cooling_fan_speed": "15",
                    "ams": {"ams": []},
                }
            })
            stop = threading.Event()
            cam = relay.CameraManager(state, stop, frame_fetcher=lambda _c: SAMPLE_JPEG)
            plates = relay.PlateCacheManager(
                state, stop, ftps_fetcher=lambda _c, _cands: ("/cache/benchy.3mf", 99, SAMPLE_PNG)
            )
            plates.sync_once()

            server = relay.make_http_server("127.0.0.1", 0, state, cam, plates)
            port = server.server_address[1]
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                base = f"http://127.0.0.1:{port}"
                health_raw = urlopen(f"{base}/health", timeout=2).read().decode("utf-8")
                health = json.loads(health_raw)
                self.assertTrue(health["ok"])
                self.assertEqual(health["model"], "P1S")
                self.assertNotIn("UltraSecret8", health_raw)

                status_raw = urlopen(f"{base}/status", timeout=2).read().decode("utf-8")
                status = json.loads(status_raw)
                self.assertEqual(status["job"]["percent"], 42)
                self.assertFalse(status["ams"]["present"])
                self.assertFalse(status["temps"]["chamber"]["supported"])
                self.assertNotIn("UltraSecret8", status_raw)
                self.assertNotIn("01P00A123456789", status_raw)

                snap = urlopen(f"{base}/snapshot.jpg", timeout=2).read()
                self.assertEqual(snap, SAMPLE_JPEG)

                plate_resp = urlopen(f"{base}/plate.png", timeout=2)
                self.assertEqual(plate_resp.read(), SAMPLE_PNG)
                self.assertTrue(plate_resp.headers.get("ETag"))

                # Read-only POST rejected with 403
                with self.assertRaises(HTTPError) as ctx_post:
                    urlopen(Request(f"{base}/status", data=b"{}", method="POST"), timeout=2)
                self.assertEqual(ctx_post.exception.code, 403)
                ctx_post.exception.close()

                # Cross-origin request rejected with 403
                with self.assertRaises(HTTPError) as ctx_origin:
                    urlopen(Request(f"{base}/status", headers={"Origin": "https://evil.example"}), timeout=2)
                self.assertEqual(ctx_origin.exception.code, 403)
                ctx_origin.exception.close()

                # Read-only speed control rejected with 403
                with self.assertRaises(HTTPError) as ctx_spd_ro:
                    urlopen(
                        Request(f"{base}/control/speed", data=b'{"level":2}', headers={"Content-Type": "application/json"}, method="POST"),
                        timeout=2,
                    )
                self.assertEqual(ctx_spd_ro.exception.code, 403)
                ctx_spd_ro.exception.close()
            finally:
                stop.set()
                server.shutdown()
                server.server_close()
                thread.join(timeout=2)

    def test_speed_control_when_enabled(self):
        class StubMqtt:
            def __init__(self, reply):
                self.reply = reply
                self.calls = []

            def send_speed(self, level):
                self.calls.append(level)
                return self.reply

        with tempfile.TemporaryDirectory() as tmp:
            cfg = self._make_cfg(tmp)
            cfg["allow_control"] = True
            state = relay.RelayState(cfg)
            stop = threading.Event()
            cam = relay.CameraManager(state, stop, frame_fetcher=lambda _c: SAMPLE_JPEG)
            plates = relay.PlateCacheManager(state, stop, ftps_fetcher=lambda _c, _cands: None)
            stub = StubMqtt((True, 200, ""))
            server = relay.make_http_server("127.0.0.1", 0, state, cam, plates, mqtt=stub)
            port = server.server_address[1]
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                base = f"http://127.0.0.1:{port}"
                # Invalid levels & malformed JSON -> 400
                for bad in (b'{"level":0}', b'{"level":5}', b'not-json'):
                    with self.assertRaises(HTTPError) as ctx_bad:
                        urlopen(
                            Request(f"{base}/control/speed", data=bad, headers={"Content-Type": "application/json"}, method="POST"),
                            timeout=2,
                        )
                    self.assertEqual(ctx_bad.exception.code, 400)
                    ctx_bad.exception.close()

                # Valid level -> 200
                with urlopen(
                    Request(f"{base}/control/speed", data=b'{"level":3}', headers={"Content-Type": "application/json"}, method="POST"),
                    timeout=2,
                ) as resp:
                    self.assertEqual(resp.status, 200)
                    self.assertEqual(json.loads(resp.read().decode("utf-8")), {"ok": True, "level": 3})
                self.assertEqual(stub.calls, [3])

                # Printer rejection -> 502
                stub.reply = (False, 502, "printer rejected command: ACS")
                with self.assertRaises(HTTPError) as ctx_rej:
                    urlopen(
                        Request(f"{base}/control/speed", data=b'{"level":4}', headers={"Content-Type": "application/json"}, method="POST"),
                        timeout=2,
                    )
                self.assertEqual(ctx_rej.exception.code, 502)
                ctx_rej.exception.close()

                # No raw gcode endpoint allowed -> 404
                with self.assertRaises(HTTPError) as ctx_raw:
                    urlopen(
                        Request(f"{base}/control/gcode", data=b'{"gcode":"G28"}', headers={"Content-Type": "application/json"}, method="POST"),
                        timeout=2,
                    )
                self.assertEqual(ctx_raw.exception.code, 404)
                ctx_raw.exception.close()
            finally:
                stop.set()
                server.shutdown()
                server.server_close()
                thread.join(timeout=2)

    def test_mqtt_worker_payloads_validation_and_cooldown(self):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = self._make_cfg(tmp)
            cfg["allow_control"] = True
            state = relay.RelayState(cfg)
            state.merge_payload({
                "print": {
                    "gcode_state": "RUNNING",
                    "nozzle_target_temper": 220,
                    "bed_target_temper": 55,
                    "cooling_fan_speed": "0",
                    "big_fan1_speed": "0",
                    "big_fan2_speed": "9",
                    "lights_report": [{"node": "chamber_light", "mode": "off"}],
                    "ams": {"ams": [{"id": "0", "dry_time": 0, "tray": []}]},
                }
            })
            stop = threading.Event()
            worker = relay.MqttWorker(state, stop)

            # Intercept send_command to inspect exact payloads and verify_fn without live sockets
            captured = []

            def fake_send(action_key, payload_builder, verify_fn=None, reply_section="print", timeout=3.5, cooldown_s=0.8):
                seq = str(len(captured) + 1)
                payload = payload_builder(seq)
                captured.append((action_key, payload, reply_section, verify_fn))
                return True, 200, "", {"confirmed": True, "accepted": True, "sequence_id": seq}

            worker.send_command = fake_send

            self.assertEqual(worker.send_job("pause")[1], 200)
            self.assertEqual(worker.send_job("stop")[1], 200)
            self.assertEqual(worker.send_job("destroy")[1], 400)
            self.assertEqual(worker.send_light("on")[1], 200)
            self.assertEqual(worker.send_light("blink")[1], 400)
            self.assertEqual(worker.send_temp("nozzle", 220)[1], 200)
            self.assertEqual(worker.send_temp("nozzle", 301)[1], 400)
            self.assertEqual(worker.send_temp("nozzle", True)[1], 400)
            self.assertEqual(worker.send_temp("bed", 60)[1], 200)
            self.assertEqual(worker.send_temp("bed", 101)[1], 400)
            self.assertEqual(worker.send_fan("cooling", 128)[1], 200)
            self.assertEqual(worker.send_fan("aux", 255)[1], 200)
            self.assertEqual(worker.send_fan("chamber", 64)[1], 200)
            self.assertEqual(worker.send_fan("cooling", 256)[1], 400)
            self.assertEqual(worker.send_ams_dry(0, 1, temp=55, duration=6, rotate_tray=True)[1], 200)
            self.assertEqual(worker.send_ams_dry(0, 1, temp=44, duration=6)[1], 400)
            self.assertEqual(worker.send_ams_dry(0, 1, temp=66, duration=6)[1], 400)
            self.assertEqual(worker.send_ams_dry(0, 1, temp=55, duration=0)[1], 400)
            self.assertEqual(worker.send_ams_dry(0, 1, temp=55, duration=25)[1], 400)
            self.assertEqual(worker.send_ams_dry(1, 1, temp=55, duration=6)[1], 400)  # unit 1 not connected

            by_key = {}
            for key, payload, section, _vf in captured:
                by_key.setdefault(key, []).append((payload, section))
            self.assertEqual(by_key["light"][0][1], "system")
            self.assertEqual(by_key["light"][0][0]["system"]["command"], "ledctrl")
            self.assertEqual(by_key["temp:nozzle"][0][0]["print"]["param"], "M104 S220\n")
            self.assertEqual(by_key["temp:bed"][0][0]["print"]["param"], "M140 S60\n")
            self.assertEqual(by_key["fan:cooling"][0][0]["print"]["param"], "M106 P1 S128\n")
            self.assertEqual(by_key["fan:aux"][0][0]["print"]["param"], "M106 P2 S255\n")
            self.assertEqual(by_key["fan:chamber"][0][0]["print"]["param"], "M106 P3 S64\n")
            self.assertEqual(by_key["ams_dry:0"][0][0]["print"]["command"], "ams_filament_drying")
            self.assertTrue(by_key["ams_dry:0"][0][0]["print"]["rotate_tray"])

            # A1 rejects aux/chamber fans and A1 mini caps bed at 80°C
            a1_state = relay.RelayState(dict(cfg, serial="03900A123456789"))
            a1_worker = relay.MqttWorker(a1_state, stop)
            a1_worker.send_command = fake_send
            self.assertEqual(a1_worker.send_fan("aux", 100)[1], 400)
            self.assertEqual(a1_worker.send_fan("chamber", 100)[1], 400)

            a1m_state = relay.RelayState(dict(cfg, serial="03000A123456789"))
            a1m_worker = relay.MqttWorker(a1m_state, stop)
            a1m_worker.send_command = fake_send
            self.assertEqual(a1m_worker.send_temp("bed", 81)[1], 400)

            # Verify real double-click cooldown returns 409
            real_worker = relay.MqttWorker(state, stop)
            ok1, code1, _e1, _m1 = real_worker.send_command("light", lambda s: {"system": {"sequence_id": s}}, timeout=0.05, cooldown_s=5.0)
            self.assertTrue(ok1)
            self.assertEqual(code1, 200)
            ok2, code2, _e2, _m2 = real_worker.send_command("light", lambda s: {"system": {"sequence_id": s}}, timeout=0.05, cooldown_s=5.0)
            self.assertFalse(ok2)
            self.assertEqual(code2, 409)

    def test_all_http_control_endpoints(self):
        class FullStubMqtt:
            def __init__(self):
                self.calls = []

            def send_job(self, action):
                self.calls.append(("job", action))
                return True, 200, "", {"confirmed": True}

            def send_light(self, mode):
                self.calls.append(("light", mode))
                return True, 200, "", {"confirmed": True}

            def send_speed(self, level):
                self.calls.append(("speed", level))
                return True, 200, "", {"confirmed": True}

            def send_temp(self, target, temp):
                self.calls.append(("temp", target, temp))
                return True, 200, "", {"confirmed": True}

            def send_fan(self, fan, pwm):
                self.calls.append(("fan", fan, pwm))
                return True, 200, "", {"confirmed": True}

            def send_ams_dry(self, ams_id=0, mode=0, temp=55, duration=6, cooling_temp=None, rotate_tray=False):
                self.calls.append(("ams_dry", ams_id, mode, temp, duration, rotate_tray))
                return True, 200, "", {"confirmed": True}

        with tempfile.TemporaryDirectory() as tmp:
            cfg = self._make_cfg(tmp)
            cfg["allow_control"] = True
            state = relay.RelayState(cfg)
            stop = threading.Event()
            cam = relay.CameraManager(state, stop, frame_fetcher=lambda _c: SAMPLE_JPEG)
            plates = relay.PlateCacheManager(state, stop, ftps_fetcher=lambda _c, _cands: None)
            stub = FullStubMqtt()
            server = relay.make_http_server("127.0.0.1", 0, state, cam, plates, mqtt=stub)
            port = server.server_address[1]
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                base = f"http://127.0.0.1:{port}"

                def post(ep, body):
                    req = Request(
                        f"{base}{ep}",
                        data=json.dumps(body).encode("utf-8"),
                        headers={"Content-Type": "application/json"},
                        method="POST",
                    )
                    with urlopen(req, timeout=2) as resp:
                        return resp.status, json.loads(resp.read().decode("utf-8"))

                self.assertEqual(post("/control/job", {"action": "pause"})[0], 200)
                self.assertEqual(post("/control/light", {"mode": "on"})[0], 200)
                self.assertEqual(post("/control/temp", {"target": "nozzle", "temp": 220})[0], 200)
                self.assertEqual(post("/control/fan", {"fan": "cooling", "percent": 50})[1]["pwm"], 128)
                self.assertEqual(post("/control/ams-dry", {"ams_id": 0, "mode": 1, "temp": 55, "duration": 6, "rotate_tray": True})[0], 200)

                for ep, bad in (
                    ("/control/job", {"action": "halt"}),
                    ("/control/light", {"mode": "flash"}),
                    ("/control/temp", {"target": "chamber", "temp": 50}),
                    ("/control/fan", {"fan": "cooling", "pwm": 300}),
                    ("/control/fan", {"fan": "cooling", "percent": 101}),
                ):
                    with self.assertRaises(HTTPError) as ctx_err:
                        post(ep, bad)
                    self.assertEqual(ctx_err.exception.code, 400)
                    ctx_err.exception.close()

                # Read-only toggle blocks all endpoints with 403
                state.update_config(dict(cfg, allow_control=False))
                with self.assertRaises(HTTPError) as ctx_ro:
                    post("/control/light", {"mode": "off"})
                self.assertEqual(ctx_ro.exception.code, 403)
                ctx_ro.exception.close()
            finally:
                stop.set()
                server.shutdown()
                server.server_close()
                thread.join(timeout=2)


if __name__ == "__main__":
    unittest.main()
