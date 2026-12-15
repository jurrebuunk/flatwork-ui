import QtQuick
import Quickshell
import Quickshell.Io
import "Tokens.js" as T

Menu {
    id: display
    menuId: "brightness"

    // Night light: gammastep holds a warm colour temperature for as long as it
    // runs; stopping it hands the gamma ramps back to the compositor.
    property bool nightLight: false
    Process {
        running: display.nightLight && !display.state.preview
        command: [Theme.nightLight, "-m", "wayland", "-O", "4000", "-P"]
        onExited: (code, status) => { if (code !== 0 && code !== null && display.nightLight && !restart.running) restart.start(); }
    }
    // Retry once if gammastep stops on its own (e.g. a compositor restart).
    Timer { id: restart; interval: 3000; onTriggered: if (display.nightLight) { display.nightLight = false; display.nightLight = true; } }

    readonly property var level: state.telemetry.brightness
    readonly property var d: variant ? ({
        level: variant === "no-backlight" ? null : 75, night: variant === "night"
    }) : ({ level: level === undefined ? null : level, night: nightLight })

    barText: d.level === null ? "[br:—]" : "[br:" + d.level + "%]"
    barLook: d.level === null ? "hidden" : "normal"

    rows: {
        const light = d.night ? T.btn("[night light:on]", toggleNight, {on: true}) : T.btn("[night light:off]", toggleNight);
        if (d.level === null) return [T.row(["m:[br:—]", "m:no backlight control"]), T.row([light])];
        return [
            T.row(["a:" + barText, T.btn("[−]", () => change("down"), {enabled: d.level > 5}), "Ma:" + T.meter(d.level / 100, 14), T.btn("[+]", () => change("up"), {enabled: d.level < 100})]),
            T.row([light])
        ];
    }

    function change(direction) { if (!variant) state.setBrightness(direction); }
    function toggleNight() { if (!variant) nightLight = !nightLight; }
}
