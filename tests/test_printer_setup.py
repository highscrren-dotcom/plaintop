import configparser
import importlib.util
import io
import json
from pathlib import Path
import stat
import tempfile
import unittest
from contextlib import redirect_stdout

REPO_ROOT = Path(__file__).resolve().parent.parent
MODULE_PATH = REPO_ROOT / "printer" / "setup.py"

spec = importlib.util.spec_from_file_location("printer_setup", MODULE_PATH)
setup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(setup)


def _write_hex_inbox(path, mapping):
    cfg = configparser.RawConfigParser()
    cfg.optionxform = str
    cfg.add_section("setup")
    for k, v in mapping.items():
        cfg.set("setup", k, v.encode("utf-8").hex())
    with open(path, "w", encoding="utf-8") as fh:
        cfg.write(fh)


def _run_cli(argv):
    buf = io.StringIO()
    with redirect_stdout(buf):
        rc = setup.main(argv)
    return rc, json.loads(buf.getvalue())


class SetupHelperTests(unittest.TestCase):
    def test_parse_ssdp_packet(self):
        raw = (
            "NOTIFY * HTTP/1.1\r\n"
            "HOST: 239.255.255.250:1990\r\n"
            "Location: 192.168.1.53\r\n"
            "NT: urn:bambulab-com:device:3dprinter:1\r\n"
            "USN: 01P00A123456789\r\n"
            "DevModel.bambu.com: C12\r\n"
            "DevName.bambu.com: Workshop P1S\r\n"
        )
        entry = setup.parse_ssdp_packet(raw, "192.168.1.53")
        self.assertIsNotNone(entry)
        self.assertEqual(entry["host"], "192.168.1.53")
        self.assertEqual(entry["serial"], "01P00A123456789")
        self.assertEqual(entry["serial_masked"], "01P***89")
        self.assertEqual(entry["name"], "Workshop P1S")
        self.assertEqual(entry["camera"], "bambu_jpeg")

        non_bambu = "NOTIFY * HTTP/1.1\r\nNT: upnp:rootdevice\r\nLocation: http://192.168.1.1/desc.xml\r\n"
        self.assertIsNone(setup.parse_ssdp_packet(non_bambu, "192.168.1.1"))

    def test_apply_writes_0600_deletes_inbox_and_preserves_secrets(self):
        with tempfile.TemporaryDirectory() as tmp:
            env_path = Path(tmp) / "cfg" / "relay.env"
            inbox_path = Path(tmp) / "cfg" / "inbox.ini"
            env_path.parent.mkdir(parents=True, mode=0o700)

            _write_hex_inbox(inbox_path, {
                "host": "192.168.1.53",
                "serial": "01P00A123456789",
                "access_code": "Secret#88",
                "name": "My P1S",
                "relay_port": "8789",
                "allow_control": "0",
            })
            rc, res = _run_cli([
                "apply",
                "--env", str(env_path),
                "--inbox", str(inbox_path),
                "--no-systemd",
            ])
            self.assertEqual(rc, 0)
            self.assertTrue(res["ok"])
            self.assertEqual(res["model"], "P1S")
            self.assertEqual(res["serial_masked"], "01P***89")
            self.assertFalse(inbox_path.exists())
            self.assertEqual(stat.S_IMODE(env_path.stat().st_mode), 0o600)
            raw_json = json.dumps(res)
            self.assertNotIn("Secret#88", raw_json)
            self.assertNotIn("01P00A123456789", raw_json)

            # Update only host and allow_control while keeping existing SN & access code
            _write_hex_inbox(inbox_path, {
                "host": "192.168.1.215",
                "serial": "",
                "access_code": "",
                "name": "",
                "relay_port": "8790",
                "allow_control": "1",
            })
            rc2, res2 = _run_cli([
                "apply",
                "--env", str(env_path),
                "--inbox", str(inbox_path),
                "--no-systemd",
            ])
            self.assertEqual(rc2, 0)
            self.assertFalse(inbox_path.exists())
            saved = setup.load_env_file(env_path)
            self.assertEqual(saved["PRINTER_HOST"], "192.168.1.215")
            self.assertEqual(saved["PRINTER_SERIAL"], "01P00A123456789")
            self.assertEqual(saved["PRINTER_ACCESS_CODE"], "Secret#88")
            self.assertEqual(saved["PRINTER_NAME"], "")
            self.assertEqual(saved["PRINTER_RELAY_PORT"], "8790")
            self.assertEqual(saved["PRINTER_ALLOW_CONTROL"], "1")
            self.assertNotIn("Secret#88", json.dumps(res2))

    def test_apply_rejects_invalid_input_and_cleans_inbox(self):
        with tempfile.TemporaryDirectory() as tmp:
            env_path = Path(tmp) / "cfg" / "relay.env"
            inbox_path = Path(tmp) / "cfg" / "inbox.ini"
            env_path.parent.mkdir(parents=True, mode=0o700)
            _write_hex_inbox(inbox_path, {
                "host": "",
                "serial": "",
                "access_code": "пароль",
                "relay_port": "80",
            })
            rc, res = _run_cli([
                "apply",
                "--env", str(env_path),
                "--inbox", str(inbox_path),
                "--no-systemd",
            ])
            self.assertEqual(rc, 2)
            self.assertFalse(res["ok"])
            self.assertFalse(inbox_path.exists())

    def test_status_never_leaks_secrets(self):
        with tempfile.TemporaryDirectory() as tmp:
            env_path = Path(tmp) / "relay.env"
            env_path.write_text(
                "PRINTER_HOST=192.168.1.53\n"
                "PRINTER_SERIAL=01P00A987654321\n"
                "PRINTER_ACCESS_CODE=TopSecretCode\n"
                "PRINTER_RELAY_PORT=8789\n",
                encoding="utf-8",
            )
            rc, res = _run_cli(["status", "--env", str(env_path)])
            self.assertEqual(rc, 0)
            self.assertTrue(res["has_serial"])
            self.assertTrue(res["has_access_code"])
            self.assertEqual(res["serial_masked"], "01P***21")
            raw = json.dumps(res)
            self.assertNotIn("TopSecretCode", raw)
            self.assertNotIn("01P00A987654321", raw)


if __name__ == "__main__":
    unittest.main()
