import QtQuick
import Quickshell
import Quickshell.Io
import "Tokens.js" as T

Menu {
    id: battery
    menuId: "battery"
    menuWidth: 320

    readonly property var info: state.telemetry.battery || null
    // power-profiles-daemon profile, or "" when powerprofilesctl is unavailable.
    property string profile: ""
    // Samples of {time, percentage}, one a minute, kept for 6 hours in memory.
    property var history: []
    // When the charger was last plugged in or pulled: {time, plugged}.
    property var plugEvent: null
    property bool suspendedLow: false

    function statusMode(b) {
        if (!b) return "no-battery";
        if (b.status === "Charging") return "charging";
        if (b.status === "Discharging") return b.percentage <= 5 ? "critical" : b.percentage <= 20 ? "low" : "discharging";
        if (b.status === "Not charging" && (b.limit || b.percentage < 100)) return "limit";
        return "full";
    }
    function hourly() {
        const now = Date.now(), result = [];
        for (let h = 5; h >= 1; h--) {
            const wanted = now - h * 3600000;
            const near = history.reduce((best, s) => !best || Math.abs(s.time - wanted) < Math.abs(best.time - wanted) ? s : best, null);
            if (near && Math.abs(near.time - wanted) <= 600000) result.push(near.percentage);
        }
        if (info) result.push(info.percentage);
        return result;
    }

    readonly property var d: variant ? sample(variant) : ({
        mode: statusMode(info), b: info || {}, profile: profile, hours: hourly(),
        plug: plugEvent ? (plugEvent.plugged ? "plugged " : "unplugged ") + T.hhmm(new Date(plugEvent.time)) : ""
    })

    function sample(v) {
        const base = {percentage: 69, status: "Discharging", minutes: 192, power: 9.4, health: 92, energy: 52.1, energyFull: 56.6, cycles: 214};
        const variants = {
            discharging: [{}, [100, 100, 95, 86, 78, 69], "unplugged 06:40"],
            charging: [{percentage: 72, status: "Charging", minutes: 48, power: 27}, [69, 66, 70, 72], "plugged 11:02"],
            full: [{percentage: 100, status: "Full", power: 0}, [96, 99, 100, 100], "plugged 08:10"],
            limit: [{percentage: 80, status: "Not charging", power: 0, limit: 80}, [80, 80, 80, 80], "plugged 07:30"],
            low: [{percentage: 18, minutes: 41, power: 9.8, energy: 10.2}, [52, 40, 31, 24, 18], "unplugged 06:40"],
            critical: [{percentage: 4, minutes: 8, power: 9.1, energy: 2.3}, [24, 18, 12, 7, 4], "unplugged 06:40"]
        };
        const pick = variants[v === "default" ? "discharging" : v];
        if (!pick) return {mode: "no-battery", b: {}, profile: "balanced", hours: [], plug: ""};
        const b = Object.assign({}, base, pick[0]);
        return {mode: statusMode(b), b: b, profile: "balanced", hours: pick[1], plug: pick[2]};
    }

    readonly property string suffix: ({Charging: "chg", Discharging: "dis", Full: "ac", "Not charging": "ac"})[d.b.status] || ""
    barText: d.mode === "no-battery" ? "[b:—]" : "[b:" + d.b.percentage + "%" + suffix + "]"
    barLook: d.mode === "no-battery" ? "hidden" : d.mode === "critical" ? "error" : d.mode === "low" ? "warn" : d.mode === "charging" ? "good" : "normal"

    rows: {
        const b = d.b, m = d.mode, rows = [];
        const modeRow = T.row(d.profile
            ? ["m:mode"].concat([["power-saver", "[saver]"], ["balanced", "[balanced]"], ["performance", "[performance]"]]
                .map(p => T.btn(p[1], () => setProfile(p[0]), {on: d.profile === p[0]})))
            : ["m:mode", "m:[unavailable]"], {sep: true});
        if (m === "no-battery") return [T.row(["m:[b:—]", "m:no battery"]), modeRow];
        const tone = m === "critical" ? "e" : m === "low" ? "w" : m === "charging" ? "g" : "a";
        rows.push(T.row([tone + ":" + barText, "M" + tone + ":" + T.meter(b.percentage / 100, 20)]));
        const left = "[left:" + T.duration(b.minutes) + "]";
        if (m === "charging") rows.push(T.row(["[state:charging]", "[full in:" + T.duration(b.minutes) + "]"]));
        else if (m === "full") rows.push(T.row(["[state:full]", "[on ac]"]));
        else if (m === "limit") rows.push(T.row(["[state:not charging]", "m:[limit:" + (b.limit || b.percentage) + "%]"]));
        else if (m === "low") rows.push(T.row(["w:[state:low]", left]));
        else if (m === "critical") rows.push(T.row(["e:[state:critical]", left]), T.row(["e:[suspend at 3%]"]));
        else rows.push(T.row(["[state:discharging]", left]));
        const power = b.power === null || b.power === undefined ? "—" : b.power;
        rows.push(T.row([m === "charging" ? "[rate:+" + power + "W]" : "[draw:" + power + "W]", "[health:" + (b.health !== undefined ? b.health + "%" : "—") + "]"]));
        if (m !== "critical") rows.push(T.row(["[cap:" + (b.energy !== undefined && b.energy !== null ? b.energy : "—") + "/" + (b.energyFull || "—") + "Wh]", "[cycles:" + (b.cycles !== undefined ? b.cycles : "—") + "]"]));
        rows.push(modeRow);
        rows.push(T.row(["m:6h", "[" + d.hours.join(" ") + "]"].concat(d.plug ? ["m:" + d.plug] : [])));
        return rows;
    }

    function setProfile(name) {
        if (variant || profileProc.running) return;
        profile = name;
        profileProc.command = [Theme.helper, "power-profile", name];
        profileProc.running = true;
    }
    function readProfile() {
        if (variant || state.preview || profileProc.running) return;
        profileProc.command = [Theme.helper, "power-profile"];
        profileProc.running = true;
    }
    Process {
        id: profileProc
        stdout: StdioCollector { onStreamFinished: { try { battery.profile = JSON.parse(text) || ""; } catch (_) {} } }
        onExited: (code, status) => { if (code !== 0) battery.profile = ""; }
    }
    onOpenChanged: if (open) readProfile()
    Component.onCompleted: readProfile()

    function sampleNow() {
        if (!info || state.preview) return;
        const now = Date.now();
        history = history.filter(s => now - s.time <= 6 * 3600000 + 600000).concat([{time: now, percentage: info.percentage}]);
    }
    Timer { interval: 60000; repeat: true; running: !battery.state.preview; triggeredOnStart: true; onTriggered: battery.sampleNow() }
    property string lastStatus: ""
    onInfoChanged: {
        if (!info) return;
        const plugged = info.status !== "Discharging";
        if (lastStatus && (lastStatus !== "Discharging") !== plugged) plugEvent = {time: Date.now(), plugged: plugged};
        lastStatus = info.status;
        // Suspend before the battery runs flat; once per discharge.
        if (!plugged && info.percentage <= 3 && !suspendedLow && !state.preview) { suspendedLow = true; state.sessionAction("suspend"); }
        if (plugged) suspendedLow = false;
    }
}
