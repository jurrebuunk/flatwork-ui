import contextlib
import io
import json
import os
from pathlib import Path
import subprocess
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
        path = self.write("meminfo", "MemTotal: 8388608 kB\nMemAvailable: 6291456 kB\nCached: 1048576 kB\n"
                                     "SwapTotal: 2097152 kB\nSwapFree: 1048576 kB\n")
        self.assertEqual(backend.memory(path), {"total": 8, "used": 2, "available": 6, "cache": 1,
                                                "swapTotal": 2, "swapUsed": 1})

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

    def test_brightness_never_below_five_percent(self):
        outputs = ["intel_backlight,backlight,9600,10%,96000\n", "intel_backlight,backlight,4800,5%,96000\n"]
        with patch.object(backend, "run", side_effect=outputs) as run:
            self.assertEqual(backend.set_brightness("down"), 5)
        run.assert_called_with(["brightnessctl", "-m", "--min-value=4800", "set", "5%-"])

    def test_invalid_brightness_maximum(self):
        self.write("backlight/intel_backlight/brightness", 300)
        self.write("backlight/intel_backlight/max_brightness", 0)
        self.assertIsNone(backend.backlight(self.root / "backlight"))

    def test_battery_ignores_ac_adapter(self):
        self.write("power/AC/type", "Mains")
        self.write("power/BAT0/type", "Battery")
        self.write("power/BAT0/capacity", 95)
        self.write("power/BAT0/status", "Charging")
        battery = backend.battery(self.root / "power")
        self.assertEqual((battery["percentage"], battery["status"]), (95, "Charging"))

    def test_battery_energy_details(self):
        self.write("power/BAT0/type", "Battery")
        self.write("power/BAT0/capacity", 50)
        self.write("power/BAT0/status", "Discharging")
        self.write("power/BAT0/energy_now", 25_000_000)
        self.write("power/BAT0/energy_full", 50_000_000)
        self.write("power/BAT0/energy_full_design", 62_500_000)
        self.write("power/BAT0/power_now", 10_000_000)
        self.write("power/BAT0/cycle_count", 214)
        battery = backend.battery(self.root / "power")
        self.assertEqual({k: battery[k] for k in ("energy", "energyFull", "power", "health", "cycles", "minutes")},
                         {"energy": 25.0, "energyFull": 50.0, "power": 10.0, "health": 80, "cycles": 214, "minutes": 150})

    def test_battery_charge_units_and_limit(self):
        # Charge-based batteries (µAh, µA) are converted with the design voltage.
        self.write("power/BAT0/type", "Battery")
        self.write("power/BAT0/capacity", 80)
        self.write("power/BAT0/status", "Not charging")
        self.write("power/BAT0/charge_now", 4_000_000)
        self.write("power/BAT0/charge_full", 5_000_000)
        self.write("power/BAT0/charge_full_design", 5_000_000)
        self.write("power/BAT0/voltage_min_design", 10_000_000)
        self.write("power/BAT0/voltage_now", 10_000_000)
        self.write("power/BAT0/current_now", 0)
        self.write("power/BAT0/charge_control_end_threshold", 80)
        battery = backend.battery(self.root / "power")
        self.assertEqual((battery["energy"], battery["energyFull"], battery["health"], battery["limit"], battery["power"]),
                         (40.0, 50.0, 100, 80, 0.0))
        self.assertNotIn("minutes", battery)

    def test_missing_hardware_is_null(self):
        self.assertIsNone(backend.temperature(self.root))
        self.assertIsNone(backend.backlight(self.root))
        self.assertIsNone(backend.battery(self.root))

    def test_wireless_dbm(self):
        path = self.write("wireless", "header\nheader\nwlp0s20f3: 0000 70. -59. -256 0\n")
        self.assertEqual(backend.wireless(path), {"interface": "wlp0s20f3", "dbm": -59})

    def test_network_states(self):
        with patch.object(backend, "wireless", return_value=None), \
             patch.object(backend, "has_wifi_device", return_value=True), \
             patch.object(backend.Path, "glob", return_value=[]):
            self.assertEqual(backend.network({"radio": False, "state": "disconnected", "connectivity": "none"})["kind"], "off")
            connecting = backend.network({"radio": True, "state": "connecting", "connectivity": "none"})
            self.assertEqual((connecting["kind"], connecting["connecting"]), ("disconnected", True))
        with patch.object(backend, "wireless", return_value=None), \
             patch.object(backend, "has_wifi_device", return_value=False), \
             patch.object(backend.Path, "glob", return_value=[]):
            self.assertEqual(backend.network({})["kind"], "none")
        with patch.object(backend, "wireless", return_value={"interface": "wlan0", "dbm": -55}):
            self.assertEqual(backend.network({"state": "connected", "connectivity": "portal"})["connectivity"], "portal")

    def test_cpu_usage_and_top_processes(self):
        stat = self.write("stat", "cpu  100 0 100 800 0 0 0 0 0 0\ncpu0 50 0 50 400 0 0 0 0\ncpu1 50 0 50 400 0 0 0 0\n")
        before = backend.cpu_times(stat)
        stat.write_text("cpu  200 0 200 1000 0 0 0 0 0 0\ncpu0 150 0 50 400 0 0 0 0\ncpu1 50 0 150 600 0 0 0 0\n")
        after = backend.cpu_times(stat)
        self.assertEqual(backend.usage(before["cpu"], after["cpu"]), 50)
        self.assertEqual(backend.usage(before["cpu0"], after["cpu0"]), 100)
        self.assertEqual(backend.usage(before["cpu1"], after["cpu1"]), 33)
        old = {"1": ("firefox", 100, 0), "2": ("firefox", 50, 0), "3": ("niri", 10, 0)}
        new = {"1": ("firefox", 300, 0), "2": ("firefox", 150, 0), "3": ("niri", 20, 0), "4": ("new", 999, 0)}
        self.assertEqual(backend.top_cpu(old, new, 2, hz=100),
                         [{"name": "firefox", "cpu": 150}, {"name": "niri", "cpu": 5}])

    def test_top_memory_sums_by_name(self):
        procs = {"1": ("firefox", 0, 300), "2": ("firefox", 0, 200), "3": ("niri", 0, 100), "4": ("kthreadd", 0, 0)}
        self.assertEqual(backend.top_memory(procs), [{"name": "firefox", "bytes": 500}, {"name": "niri", "bytes": 100}])

    def test_process_stat_parsing(self):
        fields = " ".join(["S"] + ["0"] * 10 + ["7", "3"] + ["0"] * 10)
        self.write("proc/42/stat", f"42 (Web (Content) x) {fields}")
        self.write("proc/42/statm", "100 2 0")
        self.write("proc/43/stat", f"43 (.firefox-wrappe) {fields}")
        self.write("proc/43/statm", "100 1 0")
        self.write("proc/self/stat", "ignored")
        procs = backend.processes(self.root / "proc")
        page = os.sysconf("SC_PAGE_SIZE")
        self.assertEqual(procs["42"], ("Web (Content) x", 10, 2 * page))
        self.assertEqual(procs["43"][0], "firefox")


class NetworkTests(unittest.TestCase):
    def test_connection_names_can_contain_colons(self):
        with patch.object(backend, "run", return_value="uuid:802-11-wireless:Home: upstairs\nvpn:vpn:Private\n"):
            self.assertEqual(backend.saved_connections(), [{"uuid": "uuid", "kind": "802-11-wireless", "name": "Home: upstairs"}])

    def test_terse_escapes(self):
        self.assertEqual(backend.split_terse(r"*:Cafe\: upstairs:72:WPA2:36:5180 MHz"),
                         ["*", "Cafe: upstairs", "72", "WPA2", "36", "5180 MHz"])

    def test_signal_band_security(self):
        self.assertEqual(backend.dbm("90"), -55)
        self.assertEqual(backend.band("5180 MHz"), "5GHz")
        self.assertEqual(backend.band("2437 MHz"), "2.4GHz")
        self.assertEqual(backend.security_label("WPA1 WPA2"), "WPA2")
        self.assertEqual(backend.security_label(""), "open")
        self.assertEqual(backend.device_progress(70), "getting ip 3/3")
        self.assertIsNone(backend.device_progress(100))

    def test_wifi_settings_without_key_management(self):
        output = "u1\nHome\nwpa-psk\n\nu2\nCafe\n\nu3\nOffice\nsae\n"
        with patch.object(backend, "run", return_value=output) as run:
            self.assertEqual(backend.wifi_settings(["u1", "u2", "u3"]),
                             {"u1": ("Home", "wpa-psk"), "u2": ("Cafe", ""), "u3": ("Office", "sae")})
        self.assertEqual(run.call_args[0][0][-6:], ["uuid", "u1", "uuid", "u2", "uuid", "u3"])

    def wifi_commands(self, argv, **_):
        joined = " ".join(argv)
        if "DEVICE,TYPE,STATE,CONNECTION device" in joined:
            return "wlan0:wifi:connected:Home\nenp1:ethernet:unavailable:\n"
        if "STATE,CONNECTIVITY,WIFI general" in joined:
            return "connected:limited:enabled\n"
        if "GENERAL.STATE" in joined:
            return "GENERAL.STATE:100 (connected)\nGENERAL.CONNECTION:Home\n"
        if "IP4.ADDRESS" in joined:
            return "192.168.1.42/24\n"
        if "wifi list" in joined:
            return "*:Home:90:WPA2:36:5180 MHz\n :Home:40:WPA2:6:2437 MHz\n :Cafe:64::1:2412 MHz\n :Stranger:99:WPA2:1:2412 MHz\n"
        if "UUID,TYPE,NAME" in joined:
            return "u-home:802-11-wireless:Home\nu-cafe:802-11-wireless:Cafe\nu-old:802-11-wireless:Old\n"
        if "connection.uuid" in joined:
            return "u-home\nHome\nwpa-psk\n\nu-cafe\nCafe\n\nu-old\nOld\nwpa-psk\n"
        if "--active" in joined:
            return "u-home:wlan0\n"
        if "rescan" in joined:
            self.rescanned = True
            return ""
        raise AssertionError(joined)

    def test_wifi_status(self):
        self.rescanned = False
        with patch.object(backend, "run", side_effect=self.wifi_commands):
            status = backend.wifi_status(scan=True)
        self.assertTrue(self.rescanned)
        self.assertEqual((status["device"], status["connectivity"], status["radio"]), ("wlan0", "limited", True))
        self.assertEqual(status["active"], {"uuid": "u-home", "name": "Home", "ssid": "Home", "signal": -55, "band": "5GHz",
                                            "channel": "36", "security": "WPA2", "ip": "192.168.1.42"})
        self.assertEqual([(n["name"], n["signal"]) for n in status["saved"]], [("Home", -55), ("Cafe", -68), ("Old", None)])
        self.assertIsNone(status["ethernet"])

    def test_failure_reasons(self):
        self.assertEqual(backend.failure("Error: Connection activation failed: Secrets were required, but not provided").reason, "password")
        self.assertEqual(backend.failure("IP configuration could not be reserved (no available address, timeout, etc.)").reason, "no ip address")
        self.assertEqual(backend.failure("something odd").reason, "failed")

    def test_password_never_on_command_line(self):
        seen = {}

        def fake(argv, **_):
            seen["argv"] = argv
            seen["file"] = Path(argv[-1]).read_text()
            return ""
        with patch.object(backend, "run", side_effect=fake):
            backend.activate("u-home", "hunter2 secret")
        self.assertNotIn("hunter2 secret", " ".join(seen["argv"]))
        self.assertEqual(seen["argv"][:7], ["nmcli", "--wait", "30", "connection", "up", "uuid", "u-home"])
        self.assertEqual(seen["file"], "802-11-wireless-security.psk:hunter2 secret\n")
        self.assertFalse(Path(seen["argv"][-1]).exists())

    def test_connect_reports_reason(self):
        error = subprocess.CalledProcessError(4, "nmcli", stderr="Error: Secrets were required, but not provided.")
        with patch.object(backend, "run", side_effect=error), patch("sys.argv", ["helper", "wifi-connect", "u"]), \
             contextlib.redirect_stderr(io.StringIO()) as errors:
            self.assertEqual(backend.main(), 1)
        self.assertEqual(json.loads(errors.getvalue())["reason"], "password")

    def test_add_network_creates_then_activates(self):
        calls = []

        def fake(argv, **_):
            calls.append(argv)
            return "Connection 'Cafe' (0f1e2d3c-1111-2222-3333-444455556666) successfully added.\n" if "add" in argv else ""
        with patch.object(backend, "run", side_effect=fake):
            backend.add_network("Cafe", "wpa3", True, "pw")
        self.assertEqual(calls[0][-4:], ["802-11-wireless.hidden", "yes", "wifi-sec.key-mgmt", "sae"])
        self.assertEqual(calls[1][:7], ["nmcli", "--wait", "30", "connection", "up", "uuid", "0f1e2d3c-1111-2222-3333-444455556666"])

    def test_failed_new_network_is_removed(self):
        calls = []

        def fake(argv, **_):
            calls.append(argv)
            if "add" in argv:
                return "Connection 'Cafe' (0f1e2d3c-1111-2222-3333-444455556666) successfully added.\n"
            if "up" in argv:
                raise subprocess.CalledProcessError(4, "nmcli", stderr="Secrets were required, but not provided")
            return ""
        with patch.object(backend, "run", side_effect=fake), self.assertRaises(backend.ActionError):
            backend.add_network("Cafe", "wpa2", False, "wrong")
        self.assertEqual(calls[-1], ["nmcli", "connection", "delete", "uuid", "0f1e2d3c-1111-2222-3333-444455556666"])

    def test_add_network_validates(self):
        with self.assertRaises(ValueError):
            backend.add_network("", "open", False)
        with self.assertRaises(KeyError):
            backend.add_network("Cafe", "wep", False)
        with self.assertRaises(backend.ActionError):
            backend.add_network("Cafe", "wpa2", False, "")

    def test_disconnect_and_forget(self):
        with patch.object(backend, "run") as run, patch("sys.argv", ["helper", "wifi-disconnect", "wlan0"]):
            self.assertEqual(backend.main(), 0)
        run.assert_called_once_with(["nmcli", "device", "disconnect", "wlan0"])
        with patch.object(backend, "run") as run, patch("sys.argv", ["helper", "wifi-forget", "u-home"]):
            self.assertEqual(backend.main(), 0)
        run.assert_called_once_with(["nmcli", "connection", "delete", "uuid", "u-home"])

    def test_actions_do_not_interpolate_shell(self):
        with patch.object(backend, "run") as run, patch("sys.argv", ["helper", "connect", "$(touch /tmp/should-not-exist)"]):
            self.assertEqual(backend.main(), 0)
            run.assert_called_once_with(["nmcli", "--wait", "30", "connection", "up", "uuid", "$(touch /tmp/should-not-exist)"], timeout=40)

    def test_invalid_action_reports_error(self):
        with patch("sys.argv", ["helper", "wifi", "invalid"]), contextlib.redirect_stderr(io.StringIO()) as errors:
            self.assertEqual(backend.main(), 1)
        self.assertIn("error", json.loads(errors.getvalue()))


class PowerAndBluetoothTests(unittest.TestCase):
    def test_power_profile(self):
        with patch.object(backend, "run", return_value="balanced\n") as run:
            self.assertEqual(backend.power_profile(), "balanced")
            backend.power_profile("performance")
        run.assert_any_call(["powerprofilesctl", "set", "performance"])
        with self.assertRaises(ValueError):
            backend.power_profile("turbo")

    def test_pairing_events(self):
        self.assertEqual(backend.pairing_event("[agent] Confirm passkey 482913 (yes/no): ")[:2], ("confirm", "482913"))
        self.assertEqual(backend.pairing_event("[CHG] Device X Paired: yes\nPairing successful\n")[:2], ("paired", None))
        self.assertEqual(backend.pairing_event("Failed to pair: org.bluez.Error.AuthenticationFailed\n")[:2],
                         ("failed", "org.bluez.Error.AuthenticationFailed"))
        self.assertEqual(backend.pairing_event("[agent] Passkey: 123456\n")[:2], ("display", "123456"))
        self.assertIsNone(backend.pairing_event("Agent registered\n"))

    def test_pair_rejects_bad_address(self):
        with self.assertRaises(ValueError):
            backend.pair("not-a-mac; rm -rf /")


if __name__ == "__main__":
    unittest.main()
