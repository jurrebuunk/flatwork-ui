"""Small, read-only telemetry bridge. UI and notification ownership live in QML.

No shell is used for system actions. Missing hardware is represented by null,
not a fabricated zero. Paths can be injected for deterministic unit tests.
"""
import argparse
import json
from pathlib import Path
import subprocess
import sys
import time


def read(path, default=""):
    try:
        return Path(path).read_text().strip()
    except (OSError, ValueError):
        return default


def number(path):
    try:
        return float(read(path))
    except ValueError:
        return None


def memory(path=Path("/proc/meminfo")):
    values = {}
    for line in read(path).splitlines():
        key, _, value = line.partition(":")
        try:
            values[key] = int(value.split()[0])
        except (ValueError, IndexError):
            continue
    total, available = values.get("MemTotal"), values.get("MemAvailable")
    if total is None or available is None:
        return None
    return {"total": total / 1048576, "used": (total - available) / 1048576}


def temperature(root=Path("/sys/class/thermal")):
    sensors = list(root.glob("thermal_zone*"))
    for wanted in ("x86_pkg_temp", "cpu-thermal", "cpu_thermal", "soc_thermal"):
        for sensor in sensors:
            if read(sensor / "type") == wanted:
                value = number(sensor / "temp")
                if value is not None:
                    return round(value / 1000)
    return None


def backlight(root=Path("/sys/class/backlight")):
    for device in sorted(root.glob("*")):
        maximum = number(device / "max_brightness")
        current = number(device / "brightness")
        if maximum and current is not None:
            return round(current / maximum * 100)
    return None


def battery(root=Path("/sys/class/power_supply")):
    for device in sorted(root.glob("*")):
        if read(device / "type") == "Battery":
            capacity = number(device / "capacity")
            if capacity is not None:
                return {"percentage": round(capacity), "status": read(device / "status")}
    return None


def wireless(path=Path("/proc/net/wireless")):
    for line in read(path).splitlines()[2:]:
        if ":" not in line:
            continue
        interface, rest = line.split(":", 1)
        fields = rest.split()
        try:
            return {"interface": interface.strip(), "dbm": round(float(fields[2]))}
        except (ValueError, IndexError):
            continue
    return None


def network():
    wifi = wireless()
    if wifi:
        return {"kind": "wifi", **wifi}
    for device in sorted(Path("/sys/class/net").glob("*")):
        if device.name != "lo" and not (device / "wireless").exists() and read(device / "operstate") == "up":
            # Exclude virtual bridges/tunnels from the physical Ethernet indicator.
            if (device / "device").exists():
                return {"kind": "ethernet", "interface": device.name}
    return {"kind": "disconnected"}


def snapshot():
    return {"memory": memory(), "temperature": temperature(), "brightness": backlight(),
            "battery": battery(), "network": network()}


def brightness_percentage(machine_line):
    """Percentage from `brightnessctl -m` output, rounded like backlight()."""
    fields = machine_line.strip().split(",")
    try:
        current, maximum = float(fields[2]), float(fields[4])
    except (ValueError, IndexError):
        return None
    return round(current / maximum * 100) if maximum else None


def run(argv):
    return subprocess.run(argv, check=True, capture_output=True, text=True, timeout=20).stdout


def saved_connections():
    # UUIDs are stable and do not require escaping human-readable connection names.
    output = run(["nmcli", "-t", "--escape", "no", "-f", "UUID,TYPE,NAME", "connection", "show"])
    connections = []
    for line in output.splitlines():
        parts = line.split(":", 2)
        if len(parts) == 3 and parts[1] in ("802-11-wireless", "802-3-ethernet"):
            connections.append({"uuid": parts[0], "name": parts[2], "kind": parts[1]})
    return connections


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("operation", choices=["watch", "snapshot", "brightness", "connections", "connect", "wifi", "focus"])
    parser.add_argument("arguments", nargs="*")
    args = parser.parse_args()
    try:
        if args.operation == "watch":
            while True:
                print(json.dumps(snapshot()), flush=True)
                time.sleep(2)
        elif args.operation == "snapshot":
            print(json.dumps(snapshot()))
        elif args.operation == "brightness":
            choices = {"up": "5%+", "down": "5%-"}
            # Report the new level so the OSD needn't wait for the next telemetry tick.
            output = run(["brightnessctl", "-m", "--min-value=1", "set", choices[args.arguments[0]]])
            print(json.dumps(brightness_percentage(output)))
        elif args.operation == "connections":
            print(json.dumps(saved_connections()))
        elif args.operation == "connect":
            run(["nmcli", "--wait", "15", "connection", "up", "uuid", args.arguments[0]])
        elif args.operation == "wifi":
            value = args.arguments[0]
            if value not in ("on", "off"):
                raise ValueError("Wi-Fi state must be on or off")
            run(["nmcli", "radio", "wifi", value])
        elif args.operation == "focus":
            output, index = args.arguments
            run(["niri", "msg", "action", "focus-monitor", output])
            run(["niri", "msg", "action", "focus-workspace", str(int(index))])
    except (subprocess.SubprocessError, OSError, ValueError, KeyError, IndexError) as error:
        message = error.stderr.strip() if isinstance(error, subprocess.CalledProcessError) else str(error)
        print(json.dumps({"error": message or "Operation failed"}), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except BrokenPipeError:
        # Quickshell closed or reloaded the reader.
        sys.exit(0)
