import QtQuick
import Quickshell
import Quickshell.Wayland

// A launcher bar along the top edge, mirroring the bottom Bar: the same frame
// with the structural line on the left, bottom and right, and the top edge
// open. It first appears over the windows and only then reserves its height,
// so windows shrink from the top instead of jumping down with the bar.
PanelWindow {
    id: launcher
    required property var state
    readonly property int inset: 4
    readonly property int contentHeight: Theme.barHeight - inset
    visible: state.popup === "launcher"
    screen: Quickshell.screens.find(s => s.name === state.focusedOutput) || Quickshell.screens[0]
    color: Theme.colors.background
    anchors { left: true; right: true; top: true }
    readonly property int sideMargin: screen ? Math.round(screen.width * (1 - Theme.barWidth) / 2) : 0
    margins.left: sideMargin
    margins.right: sideMargin
    implicitHeight: Theme.barHeight
    property bool reserved: false
    exclusiveZone: reserved ? implicitHeight : 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    property var matches: []
    property var applications: DesktopEntries.applications.values
    property int selected: 0
    function rank(app) {
        const index = Theme.launcherOrder.findIndex(name => app.name.toLowerCase().startsWith(name.toLowerCase()));
        return index < 0 ? 1000 : index;
    }
    function filter() {
        const words = search.text.toLowerCase().trim().split(/\s+/).filter(Boolean);
        matches = applications.filter(app => !app.noDisplay && words.every(word => [app.name, app.genericName, app.comment, ...(app.keywords || [])].join(" ").toLowerCase().includes(word)))
            .sort((a, b) => rank(a) - rank(b) || a.name.localeCompare(b.name));
        select(0);
    }
    function select(index) {
        selected = Math.max(0, Math.min(matches.length - 1, index));
        results.positionViewAtIndex(selected, ListView.Contain);
    }
    function activate() {
        if (state.preview) { state.closePopup(); return; }
        if (state.launcherMode === "run") {
            const command = search.text.trim();
            if (!command) return;
            // Run mode is an explicit user-requested shell, unlike all system actions.
            Quickshell.execDetached(["sh", "-lc", command]);
        } else if (matches[selected]) matches[selected].execute();
        else return;
        state.closePopup();
    }
    onApplicationsChanged: filter()
    onVisibleChanged: {
        reserved = false;
        if (visible) { search.text = ""; filter(); search.forceActiveFocus(); reserveTimer.restart(); }
    }
    Timer { id: reserveTimer; interval: 10; onTriggered: launcher.reserved = launcher.visible }

    component Label: Text {
        height: launcher.contentHeight
        verticalAlignment: Text.AlignVCenter
        leftPadding: 2; rightPadding: 2
        font.family: Theme.fonts.serif
        font.pointSize: Theme.fonts.sizes.serifUi
        color: Theme.colors.text
    }

    Rectangle { x: 3; y: parent.height - 4; width: parent.width - 6; height: 1; color: Theme.colors.border }
    Rectangle { x: 3; y: 0; width: 1; height: parent.height - 3; color: Theme.colors.border }
    Rectangle { x: parent.width - 4; y: 0; width: 1; height: parent.height - 3; color: Theme.colors.border }

    Label {
        id: prompt
        x: launcher.inset + 2
        text: launcher.state.launcherMode === "run" ? "run:" : "launch:"
        color: Theme.colors.textMuted
    }
    TextInput {
        id: search
        anchors { left: prompt.right; leftMargin: 4 }
        width: Math.min(260, launcher.width / 4)
        height: launcher.contentHeight
        verticalAlignment: TextInput.AlignVCenter
        font.family: Theme.fonts.serif
        font.pointSize: Theme.fonts.sizes.serifUi
        color: Theme.colors.text
        selectionColor: Theme.colors.accent
        selectedTextColor: Theme.colors.background
        clip: true
        Accessible.name: launcher.state.launcherMode === "run" ? "Run a command" : "Search applications"
        onTextChanged: launcher.filter()
        // In launch mode the arrows walk the results, like rofi's horizontal list.
        Keys.onPressed: event => {
            const drun = launcher.state.launcherMode === "drun";
            if (event.key === Qt.Key_Escape) launcher.state.closePopup();
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) launcher.activate();
            else if (drun && (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_Tab)) launcher.select(launcher.selected + 1);
            else if (drun && (event.key === Qt.Key_Left || event.key === Qt.Key_Up || event.key === Qt.Key_Backtab)) launcher.select(launcher.selected - 1);
            else return;
            event.accepted = true;
        }
    }

    ListView {
        id: results
        visible: launcher.state.launcherMode === "drun"
        anchors { left: search.right; leftMargin: 8; right: parent.right; rightMargin: launcher.inset }
        y: 0
        height: launcher.contentHeight
        orientation: ListView.Horizontal
        clip: true
        interactive: false
        spacing: 2
        model: launcher.matches
        currentIndex: launcher.selected
        delegate: Rectangle {
            required property var modelData
            required property int index
            width: name.implicitWidth + 8
            height: launcher.contentHeight
            color: index === launcher.selected ? Theme.colors.accent : itemMouse.containsMouse ? Theme.colors.border : Theme.colors.background
            Label {
                id: name
                x: 4
                text: parent.modelData.name
                color: parent.index === launcher.selected ? Theme.colors.background : Theme.colors.text
            }
            MouseArea {
                id: itemMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: { launcher.selected = parent.index; launcher.activate(); }
            }
        }
        WheelHandler { onWheel: event => launcher.select(launcher.selected + (event.angleDelta.y > 0 ? -1 : 1)) }
    }
    Label {
        visible: launcher.state.launcherMode === "drun" && launcher.matches.length === 0
        anchors { left: search.right; leftMargin: 8 }
        text: "no matching applications"
        font.italic: true
        color: Theme.colors.textMuted
    }
    Label {
        visible: launcher.state.launcherMode === "run"
        anchors { left: search.right; leftMargin: 8 }
        text: "enter to run · escape to close"
        font.italic: true
        color: Theme.colors.textMuted
    }
}
