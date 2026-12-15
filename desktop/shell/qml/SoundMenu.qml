import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "Tokens.js" as T

Menu {
    id: sound
    menuId: "volume"

    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    PwObjectTracker { objects: sound.sinks }

    function tag(node) {
        const p = node.properties || {};
        if (p["device.api"] === "bluez5") return "bt";
        if (String(node.name).indexOf("hdmi") >= 0) return "hdmi";
        if (p["device.bus"] === "usb") return "usb";
        return "analog";
    }

    readonly property var d: variant ? sample(variant) : ({
        mode: !state.haveAudio ? "no-device" : state.muted ? "muted" : state.bluetoothAudio ? "bluetooth" : "unmuted",
        volume: state.volume, muted: state.muted, bluetooth: state.bluetoothAudio,
        outputs: sinks.map(n => ({name: n.description || n.nickname || n.name, tag: tag(n), selected: n === state.sink, node: n}))
    })

    function sample(v) {
        return {
            mode: v === "default" ? "unmuted" : v, volume: 65, muted: v === "muted", bluetooth: v === "bluetooth",
            outputs: [{name: "built-in speakers", tag: "analog", selected: v !== "bluetooth"}, {name: "JBL Tune 770NC", tag: "bt", selected: v === "bluetooth"}]
        };
    }

    barText: d.mode === "no-device" ? "[v:—]" : d.muted ? "[v:mut]" : "[v:" + d.volume + "%" + (d.bluetooth ? "bt" : "") + "]"

    rows: {
        if (d.mode === "no-device") return [T.row(["m:[v:—]"]), T.row(["m:no audio output"])];
        const rows = [];
        rows.push(T.row(["a:" + barText, T.btn("[−]", () => change("down")), (d.muted ? "Mm:" : "Ma:") + T.meter(d.volume / 100, 14), T.btn("[+]", () => change("up"))]));
        rows.push(T.row([d.muted ? T.btn("[mute:on]", () => change("mute"), {tone: "e"}) : T.btn("[mute:off]", () => change("mute"))]));
        rows.push(T.row(["m:output"], {sep: true}));
        for (const o of d.outputs) {
            rows.push(T.row([o.selected ? "[•]" : "[ ]", T.text(o.name, "", true), "~", "m:[" + o.tag + "]"],
                o.selected ? {sel: true} : {act: () => select(o)}));
        }
        return rows;
    }

    function change(direction) { if (!variant) state.setVolume(direction); }
    function select(output) { if (!variant && output.node) Pipewire.preferredDefaultAudioSink = output.node; }
}
