"""System bridge for the shell. UI and notification ownership live in QML.

No shell is used for system actions. Missing hardware is represented by null,
not a fabricated zero. Paths can be injected for deterministic unit tests.
Long actions (connect, scan, pair) are separate processes that QML runs
asynchronously; errors go to stderr as {"error": ..., "reason": ...}.
"""
import argparse
import json
import math
import os
from pathlib import Path
import re
import select
import subprocess
import sys
import tempfile
import time


class ActionError(Exception):
    """A failed action with a short, user-facing reason for the menu."""

    def __init__(self, message, reason="failed"):
        super().__init__(message)
        self.reason = reason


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


# --------------------------------------------------------------------------
# Telemetry (the `watch` stream, every 2 s)

def meminfo(path=Path("/proc/meminfo")):
    values = {}
    for line in read(path).splitlines():
        key, _, value = line.partition(":")
        try:
            values[key] = int(value.split()[0])
        except (ValueError, IndexError):
            continue
    return values


def memory(path=Path("/proc/meminfo")):
    values = meminfo(path)
    total, available = values.get("MemTotal"), values.get("MemAvailable")
    if total is None or available is None:
        return None
    gib = 1048576
    cache = values.get("Cached", 0) + values.get("Buffers", 0) + values.get("SReclaimable", 0)
    swap_total = values.get("SwapTotal", 0)
    swap_used = swap_total - values.get("SwapFree", swap_total)
    return {"total": total / gib, "used": (total - available) / gib, "available": available / gib,
            "cache": cache / gib, "swapTotal": swap_total / gib, "swapUsed": swap_used / gib}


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
        if read(device / "type") != "Battery":
            continue
        capacity = number(device / "capacity")
        if capacity is None:
            continue
        status = read(device / "status")
        result = {"percentage": round(capacity), "status": status}
        # Energy in Wh and power in W; charge-based batteries report µAh and µA.
        energy_now, energy_full, energy_design = (number(device / f"energy_{k}") for k in ("now", "full", "full_design"))
        power = number(device / "power_now")
        if energy_now is None:
            volts = number(device / "voltage_min_design") or number(device / "voltage_now")
            charge = [number(device / f"charge_{k}") for k in ("now", "full", "full_design")]
            if volts and charge[0] is not None:
                energy_now, energy_full, energy_design = (c * volts / 1e6 if c is not None else None for c in charge)
            current, voltage = number(device / "current_now"), number(device / "voltage_now")
            power = current * voltage / 1e6 if current is not None and voltage is not None else None
        def wh(value):
            return round(value / 1e6, 1) if value is not None else None
        result.update({"energy": wh(energy_now), "energyFull": wh(energy_full), "energyDesign": wh(energy_design),
                       "power": round(abs(power) / 1e6, 1) if power is not None else None})
        if energy_full and energy_design:
            result["health"] = round(energy_full / energy_design * 100)
        cycles = number(device / "cycle_count")
        if cycles:
            result["cycles"] = int(cycles)
        limit = number(device / "charge_control_end_threshold")
        if limit is not None and limit < 100:
            result["limit"] = int(limit)
        # Minutes until empty or full, when the current power draw is known.
        if power and energy_now is not None:
            if status == "Discharging":
                result["minutes"] = round(energy_now / abs(power) * 60)
            elif status == "Charging" and energy_full:
                target = energy_full * (result.get("limit", 100) / 100)
                result["minutes"] = max(0, round((target - energy_now) / abs(power) * 60))
        return result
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


def has_wifi_device(root=Path("/sys/class/net")):
    return any((device / "wireless").exists() or (device / "phy80211").exists() for device in root.glob("*"))


def general():
    """NetworkManager's overall state: connecting, connectivity and radio."""
    try:
        output = run(["nmcli", "-t", "-f", "STATE,CONNECTIVITY,WIFI", "general"], timeout=3)
    except (subprocess.SubprocessError, OSError):
        return {}
    parts = output.strip().split(":")
    if len(parts) != 3:
        return {}
    return {"state": parts[0], "connectivity": parts[1], "radio": parts[2] == "enabled"}


def network(nm=None):
    nm = general() if nm is None else nm
    extra = {"connectivity": nm.get("connectivity", "unknown"), "connecting": nm.get("state", "").startswith("connecting")}
    wifi = wireless()
    if wifi:
        return {"kind": "wifi", **wifi, **extra}
    for device in sorted(Path("/sys/class/net").glob("*")):
        if device.name != "lo" and not (device / "wireless").exists() and read(device / "operstate") == "up":
            # Exclude virtual bridges/tunnels from the physical Ethernet indicator.
            if (device / "device").exists():
                return {"kind": "ethernet", "interface": device.name, **extra}
    if not has_wifi_device():
        return {"kind": "none", **extra}
    if nm.get("radio") is False:
        return {"kind": "off", **extra}
    return {"kind": "disconnected", **extra}


def snapshot():
    return {"memory": memory(), "temperature": temperature(), "brightness": backlight(),
            "battery": battery(), "network": network()}


# --------------------------------------------------------------------------
# Processor and memory details (the `details` stream, while a menu is open)

def cpu_times(path=Path("/proc/stat")):
    """(busy, total) jiffies for the whole CPU and each core."""
    result = {}
    for line in read(path).splitlines():
        fields = line.split()
        if not fields or not fields[0].startswith("cpu"):
            continue
        try:
            values = [int(v) for v in fields[1:]]
        except ValueError:
            continue
        idle = values[3] + (values[4] if len(values) > 4 else 0)
        total = sum(values[:8])
        result[fields[0]] = (total - idle, total)
    return result


def usage(before, after):
    busy = after[0] - before[0]
    total = after[1] - before[1]
    return round(busy / total * 100) if total > 0 else 0


def frequency(root=Path("/sys/devices/system/cpu")):
    values = [number(p) for p in root.glob("cpu[0-9]*/cpufreq/scaling_cur_freq")]
    values = [v for v in values if v]
    return round(sum(values) / len(values) / 1e6, 1) if values else None


def loadavg(path=Path("/proc/loadavg")):
    try:
        return [float(v) for v in read(path).split()[:3]]
    except ValueError:
        return None


def uptime(path=Path("/proc/uptime")):
    try:
        return int(float(read(path).split()[0]))
    except (ValueError, IndexError):
        return None


def processes(root=Path("/proc")):
    """{pid: (name, cpu ticks, resident bytes)} for every readable process."""
    page = os.sysconf("SC_PAGE_SIZE")
    result = {}
    for entry in root.iterdir():
        if not entry.name.isdigit():
            continue
        stat = read(entry / "stat")
        # comm may hold spaces and parentheses; the fields after it do not.
        start, end = stat.find("("), stat.rfind(")")
        if start < 0 or end < 0:
            continue
        fields = stat[end + 2:].split()
        try:
            ticks = int(fields[11]) + int(fields[12])
            rss = int(read(entry / "statm", "0 0").split()[1]) * page
        except (ValueError, IndexError):
            continue
        result[entry.name] = (process_name(stat[start + 1:end]), ticks, rss)
    return result


def process_name(comm):
    """Nix wrappers show up as ".firefox-wrapped" (cut to 15 characters)."""
    return re.sub(r"-wrap(p(e(d)?)?)?$", "", comm.lstrip(".")) or comm


def top_cpu(before, after, seconds, count=3, hz=None):
    """Busiest process names in percent of one core, summed per name."""
    hz = hz or os.sysconf("SC_CLK_TCK")
    totals = {}
    for pid, (name, ticks, _) in after.items():
        previous = before.get(pid)
        if previous and previous[0] == name:
            totals[name] = totals.get(name, 0) + max(0, ticks - previous[1])
    ranked = sorted(totals.items(), key=lambda item: -item[1])[:count]
    return [{"name": name, "cpu": round(ticks / hz / seconds * 100)} for name, ticks in ranked if seconds > 0]


def top_memory(procs, count=4):
    totals = {}
    for name, _, rss in procs.values():
        totals[name] = totals.get(name, 0) + rss
    ranked = sorted(totals.items(), key=lambda item: -item[1])[:count]
    return [{"name": name, "bytes": rss} for name, rss in ranked if rss > 0]


def details(previous):
    """One sample of processor and memory details, relative to `previous`."""
    now = time.monotonic()
    times, procs = cpu_times(), processes()
    cores = sorted((k for k in times if k != "cpu"), key=lambda k: int(k[3:]))
    old_times, old_procs, then = previous
    sample = {
        "cpu": {
            "load": usage(old_times.get("cpu", (0, 0)), times.get("cpu", (0, 0))),
            "cores": [usage(old_times.get(k, (0, 0)), times[k]) for k in cores],
            "frequency": frequency(), "temperature": temperature(), "loadavg": loadavg(),
            "uptime": uptime(), "top": top_cpu(old_procs, procs, now - then),
        },
        "memory": {**(memory() or {}), "top": top_memory(procs)},
    }
    return sample, (times, procs, now)


# --------------------------------------------------------------------------
# Actions

def brightness_percentage(machine_line):
    """Percentage from `brightnessctl -m` output, rounded like backlight()."""
    fields = machine_line.strip().split(",")
    try:
        current, maximum = float(fields[2]), float(fields[4])
    except (ValueError, IndexError):
        return None
    return round(current / maximum * 100) if maximum else None


def set_brightness(direction):
    choices = {"up": "5%+", "down": "5%-"}
    step = choices[direction]
    # Never go below 5 %: brightnessctl's minimum is a raw value.
    info = run(["brightnessctl", "-m", "info"]).strip().split(",")
    minimum = max(1, math.ceil(float(info[4]) * 0.05)) if len(info) > 4 and info[4].isdigit() else 1
    output = run(["brightnessctl", "-m", f"--min-value={minimum}", "set", step])
    return brightness_percentage(output)


def run(argv, timeout=20, stdin=None):
    return subprocess.run(argv, check=True, capture_output=True, text=True, timeout=timeout, input=stdin).stdout


def split_terse(line):
    """Split one line of `nmcli -t` output, honouring `\\:` escapes."""
    fields, current, escaped = [], "", False
    for char in line:
        if escaped:
            current += char
            escaped = False
        elif char == "\\":
            escaped = True
        elif char == ":":
            fields.append(current)
            current = ""
        else:
            current += char
    fields.append(current)
    return fields


def saved_connections():
    # UUIDs are stable and do not require escaping human-readable connection names.
    output = run(["nmcli", "-t", "--escape", "no", "-f", "UUID,TYPE,NAME", "connection", "show"])
    connections = []
    for line in output.splitlines():
        parts = line.split(":", 2)
        if len(parts) == 3 and parts[1] in ("802-11-wireless", "802-3-ethernet"):
            connections.append({"uuid": parts[0], "name": parts[2], "kind": parts[1]})
    return connections


def wifi_settings(uuids):
    """{uuid: (ssid, key management)} for saved Wi-Fi connections, in one call."""
    if not uuids:
        return {}
    argv = ["nmcli", "-t", "-g", "connection.uuid,802-11-wireless.ssid,802-11-wireless-security.key-mgmt", "connection", "show"]
    for uuid in uuids:
        argv += ["uuid", uuid]
    result, current = {}, None
    # Records are separated by blank lines, but an empty key-mgmt is a blank
    # line too, so a new record starts wherever a requested UUID appears.
    for line in run(argv).splitlines():
        if line in uuids:
            current = line
            result[current] = ["", ""]
        elif current is not None:
            values = result[current]
            if not values[0]:
                values[0] = line
            elif not values[1]:
                values[1] = line
    return {uuid: tuple(values) for uuid, values in result.items()}


def dbm(percent):
    """NetworkManager's signal percentage back to dBm (it maps -100..-50 dBm to 0..100 %)."""
    return round(int(percent) / 2 - 100)


def security_label(text):
    """Strongest WPA generation from nmcli's SECURITY column, e.g. "WPA2"."""
    words = [w for w in text.split() if w.startswith("WPA")]
    if not words:
        return "WEP" if "WEP" in text else "open"
    return max(words)


def band(freq):
    try:
        mhz = int(freq.split()[0])
    except (ValueError, IndexError):
        return None
    return "6GHz" if mhz >= 5925 else "5GHz" if mhz >= 4900 else "2.4GHz"


def device_progress(state):
    """[step:…] text for a NetworkManager device state number."""
    if 40 <= state <= 50:
        return "associating 1/3"
    if state == 60:
        return "authenticating 2/3"
    if 70 <= state <= 90:
        return "getting ip 3/3"
    return None


def wifi_status(scan=False):
    devices = [split_terse(line) for line in run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"]).splitlines()]
    wifi = next((d for d in devices if len(d) >= 4 and d[1] == "wifi"), None)
    ethernet = next((d for d in devices if len(d) >= 4 and d[1] == "ethernet" and d[2] == "connected"), None)
    nm = general()
    result = {"device": wifi[0] if wifi else None, "radio": nm.get("radio", False),
              "connectivity": nm.get("connectivity", "unknown"), "state": 0, "progress": None,
              "active": None, "ethernet": None, "saved": []}
    if ethernet:
        result["ethernet"] = {"device": ethernet[0], "ip": address(ethernet[0])}
    if not wifi:
        return result
    show = run(["nmcli", "-t", "-f", "GENERAL.STATE,GENERAL.CONNECTION", "device", "show", wifi[0]])
    for line in show.splitlines():
        key, _, value = line.partition(":")
        if key == "GENERAL.STATE":
            try:
                result["state"] = int(value.split()[0])
            except (ValueError, IndexError):
                pass
    result["progress"] = device_progress(result["state"])
    if scan:
        try:
            run(["nmcli", "device", "wifi", "rescan", "ifname", wifi[0]], timeout=15)
        except subprocess.CalledProcessError:
            pass  # NetworkManager refuses scans that come too close together.
    visible = {}
    listing = run(["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY,CHAN,FREQ", "device", "wifi", "list",
                   "ifname", wifi[0], "--rescan", "no"])
    for line in listing.splitlines():
        fields = split_terse(line)
        if len(fields) != 6 or not fields[1]:
            continue
        in_use, ssid, signal, security, channel, freq = fields
        try:
            entry = {"signal": dbm(signal), "security": security_label(security), "channel": channel,
                     "band": band(freq), "inUse": in_use == "*"}
        except ValueError:
            continue
        best = visible.get(ssid)
        if best is None or entry["inUse"] or (not best["inUse"] and entry["signal"] > best["signal"]):
            visible[ssid] = entry
    connections = [c for c in saved_connections() if c["kind"] == "802-11-wireless"]
    settings = wifi_settings([c["uuid"] for c in connections])
    active = run(["nmcli", "-t", "-f", "UUID,DEVICE", "connection", "show", "--active"]).splitlines()
    active_uuid = next((line.split(":")[0] for line in active if line.endswith(":" + wifi[0])), None)
    for connection in connections:
        ssid, key_mgmt = settings.get(connection["uuid"], (connection["name"], ""))
        seen = visible.get(ssid or connection["name"])
        result["saved"].append({"uuid": connection["uuid"], "name": connection["name"], "ssid": ssid or connection["name"],
                                "signal": seen["signal"] if seen else None, "active": connection["uuid"] == active_uuid,
                                "keyMgmt": key_mgmt})
        if connection["uuid"] == active_uuid:
            info = seen or {}
            result["active"] = {"uuid": connection["uuid"], "name": connection["name"], "ssid": ssid or connection["name"],
                                "signal": info.get("signal"), "band": info.get("band"), "channel": info.get("channel"),
                                "security": info.get("security"), "ip": address(wifi[0])}
    # Current first, then networks in range by signal, then the rest by name.
    result["saved"].sort(key=lambda n: (not n["active"], n["signal"] is None, -(n["signal"] or 0), n["name"].lower()))
    return result


def address(device):
    try:
        output = run(["nmcli", "-t", "-g", "IP4.ADDRESS", "device", "show", device]).strip()
    except subprocess.CalledProcessError:
        return None
    first = output.split("|")[0].strip()
    return first.split("/")[0] or None


def failure(message):
    """Turn an nmcli error into the short reason the Network menu shows."""
    text = message.lower()
    if "secrets were required" in text or "no secrets" in text or "802.1x supplicant" in text or "psk" in text:
        return ActionError(message, "password")
    if "ip configuration could not be reserved" in text or "ip-config" in text or "dhcp" in text:
        return ActionError(message, "no ip address")
    if "could not be found" in text or "no network with ssid" in text:
        return ActionError(message, "not in range")
    if "timeout" in text or "timed out" in text:
        return ActionError(message, "timed out")
    return ActionError(message, "failed")


def activate(uuid, password=None):
    """Bring a saved connection up, optionally with a Wi-Fi password.

    The password arrives on stdin and goes to nmcli in a private file, never
    on a command line where other users could read it.
    """
    argv = ["nmcli", "--wait", "30", "connection", "up", "uuid", uuid]
    secret = None
    try:
        if password:
            directory = os.environ.get("XDG_RUNTIME_DIR") or None
            handle, secret = tempfile.mkstemp(prefix="flatwork-wifi-", dir=directory)
            with os.fdopen(handle, "w") as file:
                file.write(f"802-11-wireless-security.psk:{password}\n")
            argv += ["passwd-file", secret]
        run(argv, timeout=40)
    except subprocess.CalledProcessError as error:
        raise failure(error.stderr or error.stdout or "") from error
    except subprocess.TimeoutExpired as error:
        raise ActionError("Connecting took too long", "timed out") from error
    finally:
        if secret:
            os.unlink(secret)


def add_network(ssid, security, hidden, password=None):
    if not ssid or len(ssid.encode()) > 32:
        raise ValueError("The network name must be 1 to 32 bytes")
    key_mgmt = {"wpa2": "wpa-psk", "wpa3": "sae", "open": None}[security]
    if key_mgmt and not password:
        raise ActionError("A password is required", "password")
    argv = ["nmcli", "-t", "connection", "add", "type", "wifi", "ifname", "*", "con-name", ssid, "ssid", ssid,
            "802-11-wireless.hidden", "yes" if hidden else "no"]
    if key_mgmt:
        argv += ["wifi-sec.key-mgmt", key_mgmt]
    output = run(argv)
    match = re.search(r"\(([0-9a-f-]{36})\)", output)
    if not match:
        raise ActionError("NetworkManager did not create the connection")
    uuid = match.group(1)
    try:
        activate(uuid, password)
    except ActionError:
        # A network that never connected should not linger in the saved list.
        run(["nmcli", "connection", "delete", "uuid", uuid])
        raise
    return uuid


def power_profile(value=None):
    if value is not None:
        if value not in ("power-saver", "balanced", "performance"):
            raise ValueError("Unknown power profile")
        run(["powerprofilesctl", "set", value])
    return run(["powerprofilesctl", "get"]).strip()


# --------------------------------------------------------------------------
# Bluetooth pairing: bluetoothctl as the pairing agent

MAC = re.compile(r"^[0-9A-F]{2}(:[0-9A-F]{2}){5}$")
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]|\x01|\x02")


def pairing_event(text):
    """The next pairing event in bluetoothctl output, as (event, value, end index)."""
    patterns = [
        ("confirm", r"Confirm passkey (\d+)"),
        ("display", r"Passkey: (\d+)"),
        ("pin", r"Enter PIN code:"),
        ("authorize", r"Authorize service|Accept pairing \(yes/no\)|Request authorization"),
        ("paired", r"Pairing successful"),
        ("failed", r"Failed to pair: (\S+)"),
        ("failed", r"Device \S+ not available"),
    ]
    found = None
    for event, pattern in patterns:
        match = re.search(pattern, text)
        if match and (found is None or match.start() < found[3]):
            found = (event, match.group(1) if match.groups() else None, match.end(), match.start())
    return found[:3] if found else None


def pair(address, timeout=60):
    """Pair, trust and connect, printing JSON events; `yes`/`no` arrive on stdin."""
    if not MAC.match(address.upper()):
        raise ValueError("Invalid Bluetooth address")
    address = address.upper()
    agent = subprocess.Popen(["bluetoothctl"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)

    def send(command):
        agent.stdin.write((command + "\n").encode())
        agent.stdin.flush()

    def emit(event, **values):
        print(json.dumps({"event": event, **values}), flush=True)

    try:
        send("agent KeyboardDisplay")
        send("default-agent")
        time.sleep(1)  # Let bluetoothctl load the device list before pairing.
        send(f"pair {address}")
        buffer, deadline, inputs = "", time.monotonic() + timeout, [agent.stdout, sys.stdin]
        while time.monotonic() < deadline:
            ready, _, _ = select.select(inputs, [], [], 0.5)
            if sys.stdin in ready:
                line = sys.stdin.readline()
                answer = line.strip()
                if not line:
                    inputs = [agent.stdout]  # stdin closed: nobody can answer, keep waiting for bluez.
                elif answer in ("yes", "no"):
                    send(answer)
                elif answer == "cancel":
                    send(f"cancel-pairing {address}")
                    raise ActionError("Pairing was cancelled", "cancelled")
            if agent.stdout in ready:
                chunk = os.read(agent.stdout.fileno(), 4096)
                if not chunk:
                    break
                buffer += ANSI.sub("", chunk.decode(errors="replace"))
            while True:
                event = pairing_event(buffer)
                if not event:
                    break
                kind, value, end = event
                buffer = buffer[end:]
                if kind in ("confirm", "display"):
                    emit(kind, code=value)
                elif kind == "pin":
                    send("0000")  # Legacy devices without a display use a fixed PIN.
                elif kind == "authorize":
                    send("yes")
                elif kind == "paired":
                    send(f"trust {address}")
                    send(f"connect {address}")
                    time.sleep(2)
                    emit("paired")
                    return
                elif kind == "failed":
                    raise ActionError(value or "Device not available", "pairing failed")
        raise ActionError("Pairing timed out", "pairing failed")
    finally:
        try:
            send("quit")
        except OSError:
            pass
        try:
            agent.wait(timeout=3)
        except subprocess.TimeoutExpired:
            agent.kill()


# --------------------------------------------------------------------------

OPERATIONS = ["watch", "snapshot", "details", "brightness", "connections", "connect", "wifi", "wifi-status",
              "wifi-scan", "wifi-connect", "wifi-add", "wifi-disconnect", "wifi-forget", "power-profile",
              "bt-pair", "focus"]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("operation", choices=OPERATIONS)
    parser.add_argument("arguments", nargs="*")
    parser.add_argument("--password-stdin", action="store_true", help="read a Wi-Fi password from the first line of stdin")
    args = parser.parse_args()
    password = sys.stdin.readline().rstrip("\n") if args.password_stdin else None
    try:
        if args.operation == "watch":
            while True:
                print(json.dumps(snapshot()), flush=True)
                time.sleep(2)
        elif args.operation == "snapshot":
            print(json.dumps(snapshot()))
        elif args.operation == "details":
            previous = (cpu_times(), processes(), time.monotonic())
            time.sleep(0.5)
            while True:
                sample, previous = details(previous)
                print(json.dumps(sample), flush=True)
                time.sleep(2)
        elif args.operation == "brightness":
            # Report the new level so the OSD needn't wait for the next telemetry tick.
            print(json.dumps(set_brightness(args.arguments[0])))
        elif args.operation == "connections":
            print(json.dumps(saved_connections()))
        elif args.operation in ("connect", "wifi-connect"):
            activate(args.arguments[0], password)
        elif args.operation == "wifi":
            value = args.arguments[0]
            if value not in ("on", "off"):
                raise ValueError("Wi-Fi state must be on or off")
            run(["nmcli", "radio", "wifi", value])
        elif args.operation == "wifi-status":
            print(json.dumps(wifi_status()))
        elif args.operation == "wifi-scan":
            print(json.dumps(wifi_status(scan=True)))
        elif args.operation == "wifi-add":
            ssid, security, hidden = args.arguments
            add_network(ssid, security, hidden == "yes", password)
        elif args.operation == "wifi-disconnect":
            run(["nmcli", "device", "disconnect", args.arguments[0]])
        elif args.operation == "wifi-forget":
            run(["nmcli", "connection", "delete", "uuid", args.arguments[0]])
        elif args.operation == "power-profile":
            print(json.dumps(power_profile(args.arguments[0] if args.arguments else None)))
        elif args.operation == "bt-pair":
            pair(args.arguments[0])
        elif args.operation == "focus":
            output, index = args.arguments
            run(["niri", "msg", "action", "focus-monitor", output])
            run(["niri", "msg", "action", "focus-workspace", str(int(index))])
    except ActionError as error:
        print(json.dumps({"error": str(error) or "Operation failed", "reason": error.reason}), file=sys.stderr)
        return 1
    except (subprocess.SubprocessError, OSError, ValueError, KeyError, IndexError) as error:
        message = error.stderr.strip() if isinstance(error, subprocess.CalledProcessError) and error.stderr else str(error)
        print(json.dumps({"error": message or "Operation failed", "reason": "failed"}), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except BrokenPipeError:
        # Quickshell closed or reloaded the reader.
        sys.exit(0)
