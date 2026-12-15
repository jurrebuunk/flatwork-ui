import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import "Tokens.js" as T

Menu {
    id: bt
    menuId: "bluetooth"

    readonly property var adapter: Bluetooth.defaultAdapter
    // Connect attempts by address; a 10 s timeout turns them into failures.
    property var pending: ({})
    property var failed: ({})
    // Pairing: {address, name, phase: "waiting" | "confirm" | "display" | "failed", code}
    property var pairing: null
    property bool startedDiscovery: false

    function devices() {
        if (!adapter) return [];
        return adapter.devices.values.map(dev => ({
            address: dev.address, name: dev.name || dev.deviceName || "", paired: dev.paired || dev.bonded,
            connected: dev.connected, state: dev.state, pairing: dev.pairing,
            battery: dev.batteryAvailable ? Math.round(dev.battery * 100) : null, device: dev
        }));
    }

    readonly property var d: variant ? sample(variant) : live()

    function live() {
        let mode;
        if (!adapter) mode = "no-adapter";
        else if (adapter.state === BluetoothAdapterState.Blocked) mode = "blocked";
        else if (!adapter.enabled && adapter.state !== BluetoothAdapterState.Enabling) mode = "off";
        else if (pairing && pairing.phase === "failed") mode = "pair-failed";
        else if (pairing) mode = "pin";
        else if (adapter.discovering) mode = "scanning";
        else mode = "on";
        const list = devices();
        return {
            mode: mode, pairing: pairing,
            paired: list.filter(x => x.paired).map(x => Object.assign(x, {
                phase: x.state === BluetoothDeviceState.Connecting || (pending[x.address] && !x.connected) ? "connecting"
                    : x.state === BluetoothDeviceState.Disconnecting ? "disconnecting"
                    : x.connected ? "connected" : failed[x.address] ? "failed" : "idle"
            })),
            nearby: list.filter(x => !x.paired).sort((a, b) => (b.name ? 1 : 0) - (a.name ? 1 : 0)).slice(0, 6)
        };
    }

    function sample(v) {
        const phase = {connecting: "connecting", connected: "connected", disconnecting: "disconnecting", failed: "failed"}[v] || "idle";
        return {
            mode: ["pin", "pair-failed", "off", "blocked", "no-adapter", "scanning"].indexOf(v) >= 0 ? v : "on",
            pairing: {address: "AA", name: "WH-1000XM4", phase: v === "pair-failed" ? "failed" : "confirm", code: "482913"},
            paired: [{address: "00", name: "JBL Tune 770NC", phase: phase, connected: phase === "connected", battery: phase === "connected" ? 80 : null}],
            nearby: [{address: "11", name: "WH-1000XM4"}, {address: "4C:87:5D:1A:22:0F", name: ""}]
        };
    }

    barText: {
        const m = d.mode;
        if (m === "no-adapter") return "[bt:—]";
        if (m === "off" || m === "blocked") return "[bt:off]";
        if (d.paired.some(x => x.phase === "connecting" || x.phase === "disconnecting") || (d.pairing && m === "pin")) return "[bt:…]";
        const connected = d.paired.find(x => x.phase === "connected");
        if (connected) return "[bt:" + ((connected.name || "dev").split(/[\s_-]+/)[0].toLowerCase().slice(0, 8)) + "]";
        return "[bt:on]";
    }

    rows: {
        const m = d.mode, rows = [];
        if (m === "no-adapter") return [T.row(["m:[bt:—]"]), T.row(["m:no bluetooth adapter"])];
        if (m === "blocked") return [T.row(["m:[bt:off]"]), T.row(["e:[blocked:rfkill]"]), T.row(["m:use the hardware switch"])];
        if (m === "off") return [T.row(["m:[bt:off]", "~", T.btn("[bt:off]", () => setEnabled(true))]), T.row(["m:bluetooth is off"])];
        if (m === "pin" || m === "pair-failed") {
            const p = d.pairing;
            rows.push(T.row([T.text("pairing " + (p.name || p.address), "a", true)]));
            if (m === "pair-failed") {
                rows.push(T.row(["e:[pairing failed]"]));
                rows.push(T.row([T.btn("[retry]", () => pair(p)), T.btn("[cancel]", cancelPairing)], {sep: true}));
            } else if (p.phase === "waiting") {
                rows.push(T.row(["a:[pairing…]"]));
                rows.push(T.row([T.btn("[cancel]", cancelPairing)], {sep: true}));
            } else {
                rows.push(T.row(["L:code", "a:" + p.code.slice(0, 3) + " " + p.code.slice(3)]));
                rows.push(T.row([p.phase === "display" ? "m:type this code on the device" : "m:check the device shows this code"]));
                rows.push(T.row(p.phase === "display" ? [T.btn("[cancel]", cancelPairing)]
                    : [T.btn("[confirm]", () => answer("yes")), T.btn("[cancel]", cancelPairing)], {sep: true}));
            }
            return rows;
        }
        rows.push(T.row([T.btn("[bt:on]", () => setEnabled(false), {on: true}), "~",
            m === "scanning" ? T.btn("[stop]", stopScan, {on: true}) : T.btn("[pair…]", startScan)]));
        rows.push(T.row(["m:paired"], {sep: true}));
        if (d.paired.length === 0) rows.push(T.row(["m:no paired devices"]));
        for (const x of d.paired) {
            const name = T.text(x.name || x.address, "", true);
            if (x.phase === "connected") rows.push(T.row([name].concat(x.battery !== null && x.battery !== undefined ? ["[bat:" + x.battery + "%]"] : []).concat(["~", T.btn("[disconnect]", () => disconnect(x))]), {sel: true}));
            else if (x.phase === "connecting") rows.push(T.row([name, "~", "a:[connecting…]", T.btn("[cancel]", () => disconnect(x))], {busy: true}));
            else if (x.phase === "disconnecting") rows.push(T.row([name, "~", "m:[disconnecting…]"], {busy: true}));
            else {
                rows.push(T.row([name, "~", T.btn("[connect]", () => connect(x))]));
                if (x.phase === "failed") rows.push(T.row(["e:[failed:not reachable]", "~", T.btn("[retry]", () => connect(x))]));
            }
        }
        if (m === "scanning") {
            rows.push(T.row(["m:nearby", "~", "a:[scanning…]"], {sep: true}));
            for (const x of d.nearby) rows.push(T.row([x.name ? T.text(x.name, "", true) : T.text(x.address, "m", true), "~", T.btn("[pair]", () => pair(x))]));
        }
        return rows;
    }

    // ---- actions
    function setEnabled(on) { if (!variant && adapter) adapter.enabled = on; }
    function startScan() { if (variant || !adapter) return; adapter.discovering = true; startedDiscovery = true; }
    function stopScan() { if (variant || !adapter) return; adapter.discovering = false; startedDiscovery = false; }
    function mark(map, address, value) { const next = Object.assign({}, map); if (value) next[address] = value; else delete next[address]; return next; }
    function connect(x) {
        if (variant || !x.device) return;
        failed = mark(failed, x.address, false);
        pending = mark(pending, x.address, Date.now());
        x.device.connect();
        timeout.restart();
    }
    function disconnect(x) {
        if (variant || !x.device) return;
        pending = mark(pending, x.address, false);
        x.device.disconnect();
    }
    function pair(x) {
        if (variant) return;
        stopScan();
        pairing = {address: x.address, name: x.name, phase: "waiting", code: ""};
        pairProc.command = [Theme.helper, "bt-pair", x.address];
        pairProc.running = true;
    }
    function answer(value) { if (pairProc.running) pairProc.write(value + "\n"); if (pairing) pairing = Object.assign({}, pairing, {phase: "waiting"}); }
    function cancelPairing() {
        if (pairProc.running) { pairProc.cancelled = true; pairProc.write("cancel\n"); }
        pairing = null;
    }

    // Connections that have not come up after 10 s count as failed.
    Timer {
        id: timeout
        interval: 1000
        repeat: true
        running: Object.keys(bt.pending).length > 0
        onTriggered: {
            const now = Date.now(), list = bt.devices();
            let pending = Object.assign({}, bt.pending), failed = Object.assign({}, bt.failed);
            for (const address in pending) {
                const dev = list.find(x => x.address === address);
                if (dev && dev.connected) delete pending[address];
                else if (now - pending[address] >= 10000) {
                    delete pending[address];
                    failed[address] = true;
                    if (dev && dev.device) dev.device.disconnect();
                }
            }
            bt.pending = pending;
            bt.failed = failed;
        }
    }
    Process {
        id: pairProc
        property bool cancelled: false
        stdinEnabled: true
        onStarted: cancelled = false
        stdout: SplitParser { onRead: line => {
            try {
                const event = JSON.parse(line);
                if (!bt.pairing) return;
                if (event.event === "confirm" || event.event === "display") bt.pairing = Object.assign({}, bt.pairing, {phase: event.event, code: event.code});
                else if (event.event === "paired") bt.pairing = null;
            } catch (_) {}
        } }
        onExited: (code, status) => {
            if (bt.pairing && code !== 0 && !cancelled) bt.pairing = Object.assign({}, bt.pairing, {phase: "failed"});
            else if (code === 0) bt.pairing = null;
        }
    }
    onOpenChanged: if (!open && startedDiscovery) stopScan()
}
