import QtQuick
import Quickshell
import "Tokens.js" as T

Menu {
    id: cpu
    menuId: "cpu"

    readonly property var d: variant ? sample(variant) : live()
    function live() {
        const c = state.details && state.details.cpu ? state.details.cpu : null;
        const temperature = c && c.temperature !== null && c.temperature !== undefined ? c.temperature : state.telemetry.temperature;
        return {temperature: temperature === undefined ? null : temperature, cpu: c};
    }
    function sample(v) {
        const set = {
            normal: [47, 23, [31, 12, 27, 8, 44, 19, 15, 22], [["firefox", 18], ["niri", 4], ["alacritty", 2]]],
            hot: [84, 91, [96, 88, 93, 90, 94, 85, 92, 89], [["cargo", 640], ["firefox", 22], ["niri", 5]]],
            critical: [97, 99, [99, 99, 98, 99, 99, 97, 99, 98], [["cargo", 780], ["firefox", 20], ["niri", 5]]]
        }[v === "default" ? "normal" : v] || [47, 23, [], []];
        return {temperature: set[0], cpu: {load: set[1], cores: set[2], frequency: 2.1, loadavg: [0.82, 0.74, 0.61], uptime: 16620,
                top: set[3].map(p => ({name: p[0], cpu: p[1]}))}};
    }

    readonly property string level: d.temperature >= 95 ? "error" : d.temperature >= 80 ? "warn" : "normal"
    barText: d.temperature === null ? "[c:—]" : "[c:" + d.temperature + "°]"
    barLook: d.temperature === null ? "hidden" : level

    rows: {
        const c = d.cpu, tone = level === "error" ? "e" : level === "warn" ? "w" : "a";
        const head = [tone + ":" + barText];
        if (c) head.push("[load:" + c.load + "%]");
        if (c && c.frequency) head.push("[" + c.frequency.toFixed(1) + "GHz]");
        const rows = [T.row(head)];
        const avg = c && c.loadavg ? "[avg:" + c.loadavg.map(x => x.toFixed(2)).join(" ") + "]" : "[avg:—]";
        const up = c && c.uptime ? ["~", "m:[up:" + T.duration(c.uptime / 60) + "]"] : [];
        rows.push(T.row([level === "error" ? "e:[throttling]" : (level === "warn" ? "w:" : "") + "[temp:" + (d.temperature === null ? "—" : d.temperature + "°C") + "]", avg].concat(up)));
        if (!c) { rows.push(T.row(["m:measuring…"], {sep: true})); return rows; }
        rows.push(T.row(["m:cores"], {sep: true}));
        const meter = tone === "a" ? "M:" : "M" + tone + ":";
        for (let i = 0; i < c.cores.length; i += 2) {
            const cells = [meter + i + T.meter(c.cores[i] / 100, 8) + " " + T.pad(c.cores[i], 3) + "%"];
            if (i + 1 < c.cores.length) cells.push("~", meter + (i + 1) + T.meter(c.cores[i + 1] / 100, 8) + " " + T.pad(c.cores[i + 1], 3) + "%");
            rows.push(T.row(cells));
        }
        rows.push(T.row(["m:top", "~", T.btn("[btop…]", openBtop)], {sep: true}));
        for (const p of c.top) rows.push(T.row([T.text(p.name, "", true), "~", "[" + p.cpu + "%]"]));
        return rows;
    }

    function openBtop() {
        state.closePopup();
        if (!variant && !state.preview) Quickshell.execDetached([Theme.terminal, "-e", Theme.btop]);
    }
}
