import QtQuick
import Quickshell
import Quickshell.Io
import "Tokens.js" as T

Menu {
    id: net
    menuId: "network"
    menuWidth: 320

    // Live NetworkManager state from `helper wifi-status`.
    property var status: null
    property bool scanning: false
    // Local UI: "" | "password" | "add" | "forget"
    property string view: ""
    property var target: null          // network being connected: {uuid, name, keyMgmt}
    property bool connecting: false
    property bool wrongPassword: false
    property var failure: null         // {network, reason}
    property bool reveal: false
    property string addSecurity: "wpa2"
    property bool addHidden: false

    readonly property var telemetryNetwork: state.telemetry.network || ({})

    // ---- the data the rows are drawn from (live or a preview sample)
    readonly property var d: variant ? sample(variant) : live()

    function live() {
        const s = status;
        const t = telemetryNetwork;
        let mode;
        if (s && !s.device || (!s && t.kind === "none")) mode = "no-device";
        else if (s ? !s.radio : t.kind === "off") mode = "off";
        else if (view === "add") mode = "add";
        else if (view === "forget") mode = "forget";
        else if (view === "password") mode = wrongPassword ? "wrong-password" : "password";
        else if (connecting) mode = "connecting";
        else if (failure) mode = "failed";
        else if (s && s.active) mode = s.connectivity === "limited" || s.connectivity === "portal" ? "limited" : scanning ? "scanning" : "connected";
        else if ((s && s.ethernet) || t.kind === "ethernet") mode = "ethernet";
        else mode = "disconnected";
        const active = s && s.active ? Object.assign({}, s.active) : null;
        if (active && t.kind === "wifi" && t.dbm !== undefined) active.signal = t.dbm;
        return {
            mode: mode, scanning: scanning, active: active, ethernet: s ? s.ethernet : null,
            saved: s ? s.saved.map(n => n.active && active ? Object.assign({}, n, {signal: active.signal}) : n) : [],
            target: target, step: s && s.progress ? s.progress : "starting",
            failure: failure, reveal: reveal, addSecurity: addSecurity, addHidden: addHidden,
            barConnecting: connecting || !!t.connecting
        };
    }

    function sample(v) {
        const saved = [
            {uuid: "a", name: "Buunk.org", signal: -55, active: v !== "disconnected" && v !== "ethernet" && v !== "failed", keyMgmt: "wpa-psk"},
            {uuid: "b", name: "b302 on tour", signal: -68, keyMgmt: "wpa-psk"},
            {uuid: "c", name: "Breng_Mobile_Hotspot", signal: -74, keyMgmt: ""},
            {uuid: "d", name: "EduroamWPA", signal: null}, {uuid: "e", name: "Arriva_Wifi", signal: null},
            {uuid: "f", name: "breng", signal: null}, {uuid: "g", name: "Cafe t Moortgat", signal: null}
        ];
        const active = {ssid: "Buunk.org", name: "Buunk.org", uuid: "a", ip: "192.168.1.42", band: "5GHz", channel: "36", security: "WPA2", signal: -55};
        return {
            mode: v === "default" ? "connected" : v, scanning: v === "scanning",
            active: ["connected", "scanning", "limited", "forget"].indexOf(v) >= 0 ? active : null,
            ethernet: v === "ethernet" ? {device: "enp1s0", ip: "192.168.1.20"} : null,
            saved: saved, target: saved[1], step: "getting ip 3/3",
            failure: {network: saved[1], reason: "no ip address"},
            reveal: false, addSecurity: "wpa2", addHidden: false,
            barConnecting: ["connecting", "password", "wrong-password"].indexOf(v) >= 0
        };
    }
    Component.onCompleted: previewInputs()
    onVariantChanged: previewInputs()
    function previewInputs() {
        if (variant === "password" || variant === "wrong-password") resetInputs({password: "hunter22"});
        else if (variant === "add") resetInputs({ssid: "MyNetwork", password: "hunter22"});
    }

    // ---- bar readout
    barText: {
        const t = telemetryNetwork, m = d.mode;
        if (m === "no-device") return "[w:—]";
        if (m === "off") return "[w:off]";
        if (d.barConnecting) return "[w:…]";
        if (d.active) return "[w:" + d.active.signal + "dBm" + (m === "limited" ? "!" : "") + "]";
        if (m === "ethernet") return "[w:eth]";
        if (!variant && t.kind === "wifi") return "[w:" + t.dbm + "dBm]";
        return "[w:dis]";
    }
    barLook: d.mode === "limited" ? "warn" : "normal"

    // ---- rows
    rows: {
        const m = d.mode, a = d.active, rows = [];
        const toggle = T.btn("[wifi:on]", () => act(["wifi", "off"]), {on: true});
        const readout = a ? "[w:" + a.signal + "dBm]" : "";
        if (m === "no-device") return [T.row(["m:[w:—]"]), T.row(["m:no wi‑fi device found"]), T.row([T.btn("[advanced…]", advanced)])];
        if (m === "off") return [T.row(["m:[w:off]", "~", T.btn("[wifi:off]", () => act(["wifi", "on"]))]), T.row(["m:wi‑fi is off"])];
        if (m === "add") {
            const secured = d.addSecurity !== "open";
            rows.push(T.row(["a:add network", "~", T.btn("[cancel]", cancelView)]));
            rows.push(T.row(["L:ssid", T.input("ssid", {autofocus: true, submit: addNetwork})]));
            rows.push(T.row(["L:security"].concat(["wpa2", "wpa3", "open"].map(k => T.btn("[" + k + "]", () => net.addSecurity = k, {on: d.addSecurity === k})))));
            if (secured) rows.push(T.row(["L:password", T.input("password", {password: true, reveal: d.reveal, submit: addNetwork}), T.btn("[show]", () => net.reveal = !net.reveal, {on: d.reveal})]));
            rows.push(T.row(["L:hidden", T.btn(d.addHidden ? "[yes]" : "[no]", () => net.addHidden = !net.addHidden, {on: d.addHidden})]));
            rows.push(T.row([T.btn("[connect]", addNetwork), T.btn("[cancel]", cancelView)], {sep: true}));
            return rows;
        }
        if (m === "forget") {
            return [T.row(["a:" + readout, "~", toggle]),
                    T.row([T.text("forget " + (a ? a.name : "") + "?", "w")]),
                    T.row([T.btn("[forget]", () => { net.view = ""; act(["wifi-forget", a.uuid]); }, {tone: "e"}), T.btn("[cancel]", cancelView)])];
        }
        // Header
        if (m === "connected" || m === "scanning") {
            rows.push(T.row(["a:" + readout, "~", toggle]));
            rows.push(T.row([T.text("[ssid:" + a.ssid + "]"), "[ip:" + (a.ip || "—") + "]"]));
            const radio = [a.band, a.channel ? "ch" + a.channel : ""].filter(x => x).join(" ");
            const third = [];
            if (radio) third.push("[" + radio + "]");
            third.push("[sec:" + (a.security || "—") + "]", "~");
            if (m === "connected") third.push(T.btn("[forget]", () => net.view = "forget"));
            rows.push(T.row(third));
        } else if (m === "limited") {
            rows.push(T.row(["w:[w:" + a.signal + "dBm!]", "~", toggle]));
            rows.push(T.row([T.text("[ssid:" + a.ssid + "]"), "w:[no internet]"]));
            rows.push(T.row(["[ip:" + (a.ip || "—") + "]", "~", T.btn("[open portal]", () => Quickshell.execDetached(["xdg-open", "http://neverssl.com"]))]));
        } else if (m === "connecting") {
            rows.push(T.row(["a:[w:…]", "~", toggle]));
            rows.push(T.row([T.text("[connecting:" + (d.target ? d.target.name : "") + "]", "a")]));
            rows.push(T.row(["m:[step:" + d.step + "]", "~", T.btn("[cancel]", cancelConnect)]));
        } else if (m === "password" || m === "wrong-password") {
            const security = d.target && d.target.keyMgmt === "sae" ? "wpa3" : "wpa2";
            rows.push(T.row(["a:[w:…]", "~", toggle]));
            rows.push(T.row([T.text("[ssid:" + (d.target ? d.target.name : "") + "]"), m === "password" ? "m:[" + security + "]" : "e:[wrong password]"]));
            rows.push(T.row(["L:password", T.input("password", {password: true, reveal: d.reveal, autofocus: true, submit: submitPassword}), T.btn("[show]", () => net.reveal = !net.reveal, {on: d.reveal})]));
            rows.push(T.row([T.btn("[connect]", submitPassword), T.btn("[cancel]", cancelView)]));
        } else if (m === "failed") {
            rows.push(T.row(["[w:dis]", "~", toggle]));
            rows.push(T.row(["e:[failed:" + d.failure.reason + "]"]));
            rows.push(T.row([T.text(d.failure.network.name, "m"), "~", T.btn("[retry]", () => connectTo(d.failure.network)), T.btn("[dismiss]", () => net.failure = null)]));
        } else if (m === "ethernet") {
            rows.push(T.row(["a:[w:eth]", "~", toggle]));
            rows.push(T.row(["[eth:connected]", "[ip:" + (d.ethernet && d.ethernet.ip || "—") + "]"]));
            rows.push(T.row(["m:wi‑fi not connected"]));
        } else {
            rows.push(T.row(["[w:dis]", "~", toggle]));
            rows.push(T.row(["m:not connected"]));
        }
        // Saved networks
        rows.push(T.row(["m:saved", "~", d.scanning ? "a:[scanning…]" : T.btn("[rescan]", rescan)], {sep: true}));
        const inRange = d.saved.filter(n => n.signal !== null && n.signal !== undefined);
        const away = d.saved.filter(n => n.signal === null || n.signal === undefined);
        const shown = inRange.concat(away.slice(0, Math.max(0, 8 - inRange.length)));
        if (shown.length === 0) rows.push(T.row(["m:no saved networks"]));
        for (const n of shown) {
            const busy = d.target && d.target.uuid === n.uuid && (m === "connecting" || m === "password" || m === "wrong-password");
            if (busy) rows.push(T.row([T.text(n.name, "", true), "~", "a:[…]"], {busy: true}));
            else if (n.signal === null || n.signal === undefined) rows.push(T.row([T.text(n.name, "m", true), "~", "m:[--]"]));
            else if (n.active && (m === "connected" || m === "scanning" || m === "limited")) rows.push(T.row([T.text(n.name, "", true), "~", "[" + n.signal + "]"], {sel: true}));
            else rows.push(T.row([T.text(n.name, "", true), "~", "[" + n.signal + "]"], {act: () => connectTo(n)}));
        }
        // Actions
        if (m === "password" || m === "wrong-password" || m === "failed") return rows;
        const actions = [];
        if (a || m === "connecting") actions.push(T.btn("[disconnect]", disconnect));
        actions.push(T.btn("[add network…]", () => { net.resetInputs({}); net.reveal = false; net.addHidden = false; net.view = "add"; }));
        actions.push(T.btn("[advanced…]", advanced));
        rows.push(T.row(actions, {sep: true}));
        return rows;
    }

    // ---- actions
    function refresh() { if (!variant && !statusProc.running) { statusProc.command = [Theme.helper, "wifi-status"]; statusProc.running = true; } }
    function rescan() {
        if (variant || statusProc.running) return;
        scanning = true;
        statusProc.command = [Theme.helper, "wifi-scan"];
        statusProc.running = true;
    }
    function act(args) {
        if (variant || actionProc.running) return;
        actionProc.command = [Theme.helper].concat(args);
        actionProc.running = true;
    }
    function connectTo(n, password) {
        if (variant) return;
        if (connectProc.running) { connectProc.purpose = ""; connectProc.running = false; }
        failure = null;
        target = n;
        connecting = true;
        view = "";
        connectProc.purpose = password !== undefined ? "password" : "connect";
        connectProc.stdinText = password !== undefined ? password + "\n" : "";
        connectProc.command = [Theme.helper, "wifi-connect", n.uuid].concat(password !== undefined ? ["--password-stdin"] : []);
        connectProc.running = true;
    }
    function submitPassword() {
        const password = inputs.password || "";
        if (!password || !target) return;
        connectTo(target, password);
    }
    function addNetwork() {
        const ssid = (inputs.ssid || "").trim();
        if (!ssid || variant) return;
        if (connectProc.running) return;
        target = {uuid: "", name: ssid, keyMgmt: addSecurity === "wpa3" ? "sae" : "wpa-psk"};
        connecting = true;
        view = "";
        connectProc.purpose = "add";
        connectProc.stdinText = (addSecurity === "open" ? "" : (inputs.password || "")) + "\n";
        connectProc.command = [Theme.helper, "wifi-add", ssid, addSecurity, addHidden ? "yes" : "no", "--password-stdin"];
        connectProc.running = true;
    }
    function cancelConnect() {
        connectProc.purpose = "";
        connectProc.running = false;
        connecting = false;
        if (status && status.device) act(["wifi-disconnect", status.device]);
    }
    function disconnect() {
        if (connecting) { cancelConnect(); return; }
        if (status && status.device) act(["wifi-disconnect", status.device]);
    }
    function cancelView() { view = ""; wrongPassword = false; reveal = false; resetInputs({}); }
    function advanced() { state.closePopup(); if (!state.preview) Quickshell.execDetached(["nm-connection-editor"]); }

    onOpenChanged: {
        if (open) { refresh(); return; }
        // Closing drops unfinished forms; a running connection carries on.
        if (view !== "password") { view = ""; reveal = false; }
        scanning = false;
    }

    Process {
        id: statusProc
        stdout: StdioCollector { onStreamFinished: {
            try { net.status = JSON.parse(text); } catch (_) {}
        } }
        onExited: net.scanning = false
    }
    // Poll while the menu is open, faster while a connection is coming up.
    Timer {
        interval: net.connecting ? 1000 : 5000
        repeat: true
        running: !net.variant && (net.open || net.connecting)
        onTriggered: net.refresh()
    }
    Process {
        id: actionProc
        onExited: net.refresh()
    }
    Process {
        id: connectProc
        property string purpose: ""
        property string stdinText: ""
        property string errorText: ""
        stdinEnabled: true
        onStarted: { errorText = ""; if (stdinText) write(stdinText); }
        stderr: StdioCollector { onStreamFinished: connectProc.errorText = text }
        onExited: (code, status) => {
            const purpose = connectProc.purpose;
            let reason = "failed";
            try { reason = JSON.parse(errorText).reason || "failed"; } catch (_) {}
            if (purpose === "connect" || purpose === "password" || purpose === "add") {
                net.connecting = false;
                if (code === 0) { net.view = ""; net.wrongPassword = false; net.target = null; net.resetInputs({}); }
                else if (reason === "password" && purpose !== "add") {
                    net.wrongPassword = purpose === "password";
                    net.view = "password";
                    net.resetInputs({});
                } else if (code !== 0 && code !== null && reason !== "cancelled") {
                    net.failure = {network: net.target || {name: "", uuid: ""}, reason: purpose === "add" && reason === "password" ? "wrong password" : reason};
                }
            }
            net.refresh();
        }
    }
}
