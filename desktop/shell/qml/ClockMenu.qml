import QtQuick
import Quickshell
import "Tokens.js" as T

Menu {
    id: clockMenu
    menuId: "clock"

    SystemClock { id: clock; precision: SystemClock.Seconds }
    // Months away from the current one.
    property int offset: 0
    onOpenChanged: if (!open) offset = 0

    readonly property date now: variant ? new Date(2026, 11, 15, 11, 13, 37) : clock.date
    readonly property var d: variant ? sample(variant) : ({
        offset: offset, dnd: state.doNotDisturb,
        history: state.history.map(n => ({time: n.time ? T.hhmm(new Date(n.time)) : "--:--", app: n.appName || "app", summary: n.summary || n.body || ""}))
    })
    function sample(v) {
        const history = [{time: "11:13", app: "niri", summary: "screenshot captured"}, {time: "11:02", app: "blueman", summary: "JBL 770NC disconnected"},
                         {time: "10:41", app: "blueman", summary: "JBL 770NC connected"}];
        return {offset: v === "other-month" ? 1 : 0, dnd: v === "dnd", history: v === "empty" ? [] : history};
    }

    function stamp(date) {
        return Qt.formatDateTime(date, "yyyy-MM-dd") + " W" + state.isoWeek(date) + "-" + (date.getDay() || 7) + " " + Qt.formatDateTime(date, "HH:mm:ss");
    }
    barText: "[" + stamp(now) + "]"

    rows: {
        const rows = [];
        const today = now;
        const month = new Date(today.getFullYear(), today.getMonth() + d.offset, 1);
        const name = month.toLocaleDateString(Qt.locale("en_GB"), "MMMM yyyy").toLowerCase();
        rows.push(T.row(["a:" + barText]));
        rows.push(T.row(["[" + name + "]", "~"].concat(d.offset !== 0 ? [T.btn("[today]", () => clockMenu.offset = 0)] : [])
            .concat([T.btn("[‹]", () => clockMenu.offset -= 1), T.btn("[›]", () => clockMenu.offset += 1)])));
        rows.push(T.row(["Ch:wk", "Ch:mo", "Ch:tu", "Ch:we", "Ch:th", "Ch:fr", "Ch:sa", "Ch:su"], {sep: true}));
        // Weeks start on Monday; show every week that touches this month.
        const first = new Date(month);
        first.setDate(1 - ((month.getDay() + 6) % 7));
        const currentWeek = state.isoWeek(today) + "/" + today.getFullYear();
        for (let cursor = new Date(first); cursor.getMonth() === month.getMonth() || cursor < month; ) {
            const week = state.isoWeek(cursor);
            const thursday = new Date(cursor); thursday.setDate(cursor.getDate() + 3);
            const cells = [(week + "/" + thursday.getFullYear() === currentWeek ? "Cw:" : "Cs:") + parseInt(week, 10)];
            for (let i = 0; i < 7; i++) {
                const isToday = cursor.toDateString() === today.toDateString();
                cells.push((isToday ? "Ct:" : cursor.getMonth() !== month.getMonth() ? "Cm:" : "C:") + cursor.getDate());
                cursor.setDate(cursor.getDate() + 1);
            }
            rows.push(T.row(cells));
        }
        const count = d.history.length;
        const head = ["[notifications:" + count + "]"].concat(d.dnd ? ["w:[paused]"] : []).concat(["~",
            d.dnd ? T.btn("[resume]", () => setDnd(false), {on: true}) : T.btn("[pause]", () => setDnd(true))]);
        if (count > 0) head.push(T.btn("[clear]", clear));
        rows.push(T.row(head, {sep: true}));
        if (count === 0) rows.push(T.row(["m:no notifications"]));
        for (const n of d.history.slice(0, 5)) rows.push(T.row([T.text("[" + n.time + " " + n.app + "]", "m"), T.text(n.summary, "", true)]));
        return rows;
    }

    function setDnd(value) { if (!variant) state.doNotDisturb = value; }
    function clear() { if (!variant) state.history = []; }
}
