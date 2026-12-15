import QtQuick
import Quickshell
import "Tokens.js" as T

Menu {
    id: memoryMenu
    menuId: "memory"

    readonly property var d: variant ? sample(variant) : ({
        m: state.telemetry.memory || null,
        top: state.details && state.details.memory ? state.details.memory.top : null
    })
    function sample(v) {
        const gi = 1073741824, mi = 1048576;
        const set = {
            normal: [{total: 15, used: 3.8, cache: 5.1, available: 10.9, swapUsed: 0}, [["firefox", 1.6 * gi], ["thunar", 210 * mi], ["niri", 140 * mi], ["alacritty", 90 * mi]]],
            high: [{total: 15, used: 13.1, cache: 0.9, available: 1.7, swapUsed: 0.4}, [["firefox", 7.9 * gi], ["cargo", 3.2 * gi], ["thunar", 210 * mi], ["niri", 140 * mi]]],
            swapping: [{total: 15, used: 14.6, cache: 0.2, available: 0.3, swapUsed: 3.1}, [["firefox", 9.4 * gi], ["cargo", 3.8 * gi], ["thunar", 210 * mi], ["niri", 140 * mi]]]
        }[v === "default" ? "normal" : v] || [null, []];
        return {m: set[0], top: set[1].map(p => ({name: p[0], bytes: p[1]}))};
    }

    readonly property real fraction: d.m && d.m.total ? d.m.used / d.m.total : 0
    readonly property string level: !d.m ? "normal" : fraction >= 0.95 && d.m.swapUsed > 0.01 ? "error" : fraction >= 0.85 ? "warn" : "normal"
    barText: d.m ? "[m:" + d.m.used.toFixed(1) + "Gi/" + Math.round(d.m.total) + "Gi]" : "[m:—]"
    barLook: !d.m ? "hidden" : level

    rows: {
        if (!d.m) return [T.row(["m:[m:—]", "m:memory unavailable"])];
        const m = d.m, tone = level === "error" ? "e" : level === "warn" ? "w" : "a";
        const rows = [T.row([tone + ":" + barText, "M" + tone + ":" + T.meter(fraction, 16)])];
        rows.push(T.row(["[used:" + T.gib(m.used) + "]", "[cache:" + T.gib(m.cache) + "]"]));
        rows.push(T.row([(tone === "a" ? "" : tone + ":") + "[avail:" + T.gib(m.available) + "]", (level === "error" ? "e:" : "") + "[swap:" + T.gib(m.swapUsed) + "]"]));
        rows.push(T.row(["m:top"], {sep: true}));
        if (!d.top) rows.push(T.row(["m:measuring…"]));
        else for (const p of d.top) rows.push(T.row([T.text(p.name, "", true), "~", "[" + T.bytes(p.bytes) + "]"]));
        return rows;
    }
}
