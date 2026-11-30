import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import backend


class TelemetryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.addCleanup(self.temp.cleanup)

    def write(self, name, value):
        target = self.root / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(str(value))
        return target

    def test_memory_units(self):
        path = self.write("meminfo", "MemTotal: 8388608 kB\nMemAvailable: 6291456 kB\n")
        self.assertEqual(backend.memory(path), {"total": 8, "used": 2})

    def test_missing_memory_is_not_zero(self):
        self.assertIsNone(backend.memory(self.root / "missing"))
        self.assertIsNone(backend.memory(self.write("invalid", "MemTotal: invalid")))

    def test_temperature_prefers_cpu_not_wifi(self):
        self.write("thermal/thermal_zone0/type", "iwlwifi")
        self.write("thermal/thermal_zone0/temp", 99000)
        self.write("thermal/thermal_zone1/type", "x86_pkg_temp")
        self.write("thermal/thermal_zone1/temp", 49500)
        self.assertEqual(backend.temperature(self.root / "thermal"), 50)

    def test_brightness(self):
        self.write("backlight/intel_backlight/brightness", 300)
        self.write("backlight/intel_backlight/max_brightness", 600)
        self.assertEqual(backend.backlight(self.root / "backlight"), 50)

    def test_brightnessctl_percentage(self):
        self.assertEqual(backend.brightness_percentage("intel_backlight,backlight,62400,65%,96000\n"), 65)
        self.assertIsNone(backend.brightness_percentage("intel_backlight,backlight,1,1%,0"))
        self.assertIsNone(backend.brightness_percentage(""))

    def test_invalid_brightness_maximum(self):
        self.write("backlight/intel_backlight/brightness", 300)
        self.write("backlight/intel_backlight/max_brightness", 0)
        self.assertIsNone(backend.backlight(self.root / "backlight"))

    def test_battery_ignores_ac_adapter(self):
        self.write("power/AC/type", "Mains")
        self.write("power/BAT0/type", "Battery")
        self.write("power/BAT0/capacity", 95)
        self.write("power/BAT0/status", "Charging")
        self.assertEqual(backend.battery(self.root / "power"), {"percentage": 95, "status": "Charging"})

    def test_missing_hardware_is_null(self):
        self.assertIsNone(backend.temperature(self.root))
        self.assertIsNone(backend.backlight(self.root))
        self.assertIsNone(backend.battery(self.root))

    def test_wireless_dbm(self):
        path = self.write("wireless", "header\nheader\nwlp0s20f3: 0000 70. -59. -256 0\n")
        self.assertEqual(backend.wireless(path), {"interface": "wlp0s20f3", "dbm": -59})

    def test_connection_names_can_contain_colons(self):
        with patch.object(backend, "run", return_value="uuid:802-11-wireless:Home: upstairs\nvpn:vpn:Private\n"):
            self.assertEqual(backend.saved_connections(), [{"uuid": "uuid", "kind": "802-11-wireless", "name": "Home: upstairs"}])

    def test_actions_do_not_interpolate_shell(self):
        with patch.object(backend, "run") as run, patch("sys.argv", ["helper", "connect", "$(touch /tmp/should-not-exist)"]):
            self.assertEqual(backend.main(), 0)
            run.assert_called_once_with(["nmcli", "--wait", "15", "connection", "up", "uuid", "$(touch /tmp/should-not-exist)"])

    def test_invalid_action_reports_error(self):
        with patch("sys.argv", ["helper", "wifi", "invalid"]), contextlib.redirect_stderr(io.StringIO()) as errors:
            self.assertEqual(backend.main(), 1)
        self.assertIn("error", json.loads(errors.getvalue()))


if __name__ == "__main__":
    unittest.main()
