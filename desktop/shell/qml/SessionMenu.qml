import QtQuick
import Quickshell
import Quickshell.Io
import "Tokens.js" as T

Menu {
    id: session
    menuId: "power"
    menuWidth: 220

    // "" or the action waiting for confirmation: suspend | logout | reboot | poweroff
    property string confirming: ""
    onOpenChanged: { confirming = ""; if (open) uptimeFile.reload(); }
    FileView { id: uptimeFile; path: "/proc/uptime"; blockLoading: true }
    Timer { interval: 60000; repeat: true; running: session.open; onTriggered: uptimeFile.reload() }

    readonly property var d: variant ? ({
        user: "jurre", uptime: 277, confirming: ({"confirm-suspend": "suspend", "confirm-logout": "logout", "confirm-restart": "reboot", "confirm-poweroff": "poweroff"})[variant] || ""
    }) : ({
        user: Quickshell.env("USER") || "user", uptime: Math.floor(parseFloat(uptimeFile.text() || "0") / 60), confirming: confirming
    })

    barText: ""
    readonly property var actions: [
        ["suspend", "[suspend]", "suspend?"], ["logout", "[log out…]", "log out?"],
        ["reboot", "[restart…]", "restart?"], ["poweroff", "[power off…]", "power off?"]
    ]

    rows: {
        const rows = [T.row([T.text("[" + d.user + "]", "a"), "[up:" + T.duration(d.uptime) + "]"])];
        rows.push(T.row(["[lock]"], {sep: true, act: () => { if (!variant) state.lock(); }}));
        for (const a of actions) {
            const label = a[0] === "poweroff" ? "e:" + a[1] : a[1];
            rows.push(T.row([label], d.confirming === a[0] ? {busy: true} : {act: () => session.confirming = a[0]}));
        }
        const pending = actions.find(a => a[0] === d.confirming);
        if (pending) {
            const danger = pending[0] === "poweroff";
            rows.push(T.row([(danger ? "e:[" : "w:[") + pending[2] + "]", "~",
                T.btn("[yes]", () => run(pending[0]), danger ? {tone: "e"} : {on: true}),
                T.btn("[cancel]", () => session.confirming = "")], {sep: true}));
        }
        return rows;
    }

    function run(action) { confirming = ""; if (!variant) state.sessionAction(action); }
}
