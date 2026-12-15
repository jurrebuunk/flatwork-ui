import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

Scope {
    id: state
    readonly property bool preview: Quickshell.env("FLATWORK_SHELL_PREVIEW") === "1"
    property var telemetry: ({})
    property var workspaces: []
    property string focusedOutput: ""
    property string popup: ""
    // Output and horizontal centre (in screen pixels) of the open module.
    property string popupScreen: ""
    property real popupCenter: 0
    readonly property var menuIds: ["cpu", "memory", "brightness", "volume", "bluetooth", "battery", "network", "clock", "power"]
    readonly property bool menuOpen: menuIds.indexOf(popup) >= 0
    // FLATWORK_SHELL_PREVIEW_MENU=network:password opens that menu in that
    // state; FLATWORK_SHELL_PREVIEW_STATES=battery:low,cpu:hot sets more.
    readonly property string previewMenu: preview ? (Quickshell.env("FLATWORK_SHELL_PREVIEW_MENU") || "").split(":")[0] : ""
    readonly property var previewVariants: {
        if (!preview) return ({});
        const result = {};
        const entries = (Quickshell.env("FLATWORK_SHELL_PREVIEW_STATES") || "").split(",").concat([Quickshell.env("FLATWORK_SHELL_PREVIEW_MENU") || ""]);
        for (const entry of entries) {
            const [id, variant] = entry.trim().split(":");
            if (id) result[id] = variant || "default";
        }
        return result;
    }
    // Processor and memory details, streamed only while their menu is open.
    property var details: null
    property string launcherMode: "drun"
    property string error: ""
    property bool doNotDisturb: false
    property var history: []
    property string osdKind: "volume"
    property bool osdVisible: false
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink ? sink.audio : null
    readonly property int volume: preview ? 90 : audio ? Math.round(audio.volume * 100) : 0
    readonly property bool muted: preview ? false : audio ? audio.muted : false
    readonly property bool haveAudio: preview || !!audio
    readonly property bool bluetoothAudio: !preview && !!sink && !!sink.properties && sink.properties["device.api"] === "bluez5"
    property bool audioInitialized: false
    property var savedConnections: []
    property bool busy: false

    PwObjectTracker { objects: state.sink ? [state.sink] : [] }
    function showOsd(kind) { osdKind = kind; osdVisible = true; osdTimer.restart(); }
    function togglePopup(name, screenName) {
        error = "";
        const output = screenName || focusedOutput || (Quickshell.screens[0] ? Quickshell.screens[0].name : "");
        if (popup === name && popupScreen === output) { popup = ""; return; }
        popupScreen = output;
        popup = name;
    }
    function launcher(mode) { launcherMode = mode; togglePopup("launcher"); }
    function closePopup() { popup = ""; error = ""; }
    function setVolume(change) {
        if (preview) { showOsd("volume"); return; }
        if (!audio) { error = "No audio output is available."; return; }
        if (change === "mute") audio.muted = !audio.muted;
        else { audio.muted = false; audio.volume = Math.max(0, Math.min(1, audio.volume + (change === "up" ? 0.05 : -0.05))); }
        showOsd("volume");
    }
    // A press that arrives while brightnessctl runs is applied right after it,
    // so holding the key never drops steps.
    property string pendingBrightness: ""
    function setBrightness(change) {
        if (telemetry.brightness === null || telemetry.brightness === undefined) { error = "Display brightness is unavailable."; return; }
        if (preview) { showOsd("brightness"); return; }
        if (brightnessAction.running) { pendingBrightness = change; return; }
        brightnessAction.command = [Theme.helper, "brightness", change];
        brightnessAction.running = true;
    }
    function perform(command) {
        if (preview || busy) return;
        error = "";
        action.command = command;
        action.running = true;
    }
    function lock() { closePopup(); if (!preview) Quickshell.execDetached([Theme.lockCommand]); }
    function sessionAction(actionName) {
        closePopup();
        if (actionName === "logout") perform(["niri", "msg", "action", "quit", "--skip-confirmation"]);
        else perform(["systemctl", actionName]);
    }
    function focusWorkspace(output, index) { if (!preview) Quickshell.execDetached([Theme.helper, "focus", output, String(index)]); }
    function refreshConnections() { if (!preview && !connections.running) connections.running = true; }
    function remember(notification) {
        history = [{summary: notification.summary, body: notification.body, appName: notification.appName, time: Date.now()}].concat(history).slice(0, 50);
    }
    function escapeHtml(text) { return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;"); }
    function isoWeek(date) {
        const day = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()));
        day.setUTCDate(day.getUTCDate() + 4 - (day.getUTCDay() || 7));
        const first = new Date(Date.UTC(day.getUTCFullYear(), 0, 1));
        return String(Math.ceil((((day - first) / 86400000) + 1) / 7)).padStart(2, "0");
    }
    function onNiriEvent(line) {
        try {
            const event = JSON.parse(line);
            if (event.WorkspacesChanged) workspaces = event.WorkspacesChanged.workspaces;
            else if (event.WorkspaceActivated) {
                const active = event.WorkspaceActivated;
                const workspace = workspaces.find(w => w.id === active.id);
                if (workspace && active.focused) focusedOutput = workspace.output || "";
                workspaces = workspaces.map(w => Object.assign({}, w, {
                    is_active: workspace && w.output === workspace.output ? w.id === active.id : w.is_active,
                    is_focused: active.focused ? w.id === active.id : w.is_focused
                }));
            } else if (event.WorkspaceUrgencyChanged) {
                const urgency = event.WorkspaceUrgencyChanged;
                workspaces = workspaces.map(w => w.id === urgency.id ? Object.assign({}, w, {is_urgent: urgency.urgent}) : w);
            }
            const focused = workspaces.find(w => w.is_focused);
            if (focused) focusedOutput = focused.output || "";
        } catch (error) { console.warn("Ignoring invalid Niri event:", String(error)); }
    }

    Timer { id: osdTimer; interval: 1800; onTriggered: state.osdVisible = false }
    Process {
        id: metrics
        running: !state.preview
        command: [Theme.helper, "watch"]
        stdout: SplitParser { onRead: data => {
            try {
                const next = JSON.parse(data);
                if (state.telemetry.brightness !== undefined && next.brightness !== state.telemetry.brightness) state.showOsd("brightness");
                state.telemetry = next;
            } catch (error) { console.warn("Invalid telemetry:", String(error)); }
        } }
        onExited: if (!state.preview) metricsRetry.restart()
    }
    Timer { id: metricsRetry; interval: 3000; onTriggered: metrics.running = true }
    Process {
        id: detailStream
        running: !state.preview && (state.popup === "cpu" || state.popup === "memory")
        command: [Theme.helper, "details"]
        stdout: SplitParser { onRead: data => {
            try { state.details = JSON.parse(data); } catch (error) { console.warn("Invalid details:", String(error)); }
        } }
    }
    Process {
        id: niriEvents
        running: !state.preview
        command: ["niri", "msg", "--json", "event-stream"]
        stdout: SplitParser { onRead: data => state.onNiriEvent(data) }
        onExited: if (!state.preview) niriRetry.restart()
    }
    Timer { id: niriRetry; interval: 2000; onTriggered: niriEvents.running = true }
    Process {
        id: action
        onRunningChanged: state.busy = running
        stderr: StdioCollector { onStreamFinished: if (text.trim()) {
            try { state.error = JSON.parse(text).error; } catch (_) { state.error = text.trim(); }
        } }
        onExited: (code, status) => {
            if (code !== 0 && !state.error) state.error = "The operation failed. Please try again.";
            if (code === 0) state.refreshConnections();
        }
    }
    Process {
        id: brightnessAction
        stdout: StdioCollector { onStreamFinished: {
            const level = parseInt(text);
            if (isNaN(level)) return;
            state.telemetry = Object.assign({}, state.telemetry, {brightness: level});
            state.showOsd("brightness");
        } }
        onExited: (code, status) => {
            if (code !== 0) state.error = "Could not change the display brightness.";
            const next = state.pendingBrightness;
            state.pendingBrightness = "";
            if (next) state.setBrightness(next);
        }
    }
    Process {
        id: connections
        command: [Theme.helper, "connections"]
        stdout: StdioCollector { onStreamFinished: {
            try { state.savedConnections = JSON.parse(text); } catch (_) { state.savedConnections = []; }
        } }
    }
    Connections {
        target: state.audio
        function onVolumesChanged() { if (state.audioInitialized) state.showOsd("volume"); }
        function onMutedChanged() { if (state.audioInitialized) state.showOsd("volume"); }
    }
    Timer { interval: 1500; running: true; onTriggered: state.audioInitialized = true }
    IpcHandler {
        target: "desktop"
        function launcher(mode: string): void { state.launcher(mode); }
        function volume(direction: string): void { state.setVolume(direction); }
        function brightness(direction: string): void { state.setBrightness(direction); }
        function menu(name: string): void { state.togglePopup(name); }
        function controls(): void { state.togglePopup("network"); }
        function notifications(): void { state.togglePopup("clock"); }
        function lock(): void { state.lock(); }
        function close(): void { state.closePopup(); }
    }
    Component.onCompleted: {
        if (preview) {
            telemetry = {memory: {used: 3.8, total: 15, available: 10.9, cache: 5.1, swapTotal: 8, swapUsed: 0}, temperature: 47, brightness: 75,
                battery: {percentage: 69, status: "Discharging"}, network: {kind: "wifi", dbm: -55, connectivity: "full"}};
            popupScreen = Quickshell.screens[0] ? Quickshell.screens[0].name : "";
            const menuPreview = (Quickshell.env("FLATWORK_SHELL_PREVIEW_MENU") || "").split(":")[0];
            if (menuPreview) popup = menuPreview;
            workspaces = [1, 2, 3, 4].map(i => ({id: i, idx: i, output: "preview", is_active: i === 2}));
            focusedOutput = "preview";
            if (Quickshell.env("FLATWORK_SHELL_PREVIEW_LAUNCHER") === "1") popup = "launcher";
        }
    }
}
