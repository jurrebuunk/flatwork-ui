import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: launcher
    required property var state
    visible: state.popup === "launcher"
    screen: Quickshell.screens.find(s => s.name === state.focusedOutput) || Quickshell.screens[0]
    anchors { top: true; left: true }
    margins { top: 16; left: 16 }
    implicitWidth: Math.min(Theme.panelWidth, screen ? screen.width - 32 : Theme.panelWidth)
    implicitHeight: Theme.panelWidth
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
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
        selected = 0;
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
    onVisibleChanged: if (visible) { search.text = ""; filter(); search.forceActiveFocus(); }
    ShellFrame {
        anchors.fill: parent
        TextInput {
            id: search
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 12 }
            height: 28
            font.family: Theme.fonts.serif
            font.pointSize: Theme.fonts.sizes.serifUi
            color: Theme.colors.text
            selectionColor: Theme.colors.accent
            selectedTextColor: Theme.colors.background
            clip: true
            selectByMouse: true
            activeFocusOnPress: true
            Accessible.name: launcher.state.launcherMode === "run" ? "Run a command" : "Search applications"
            onTextChanged: launcher.filter()
            Keys.onEscapePressed: launcher.state.closePopup()
            Keys.onReturnPressed: launcher.activate()
            Keys.onEnterPressed: launcher.activate()
            Keys.onDownPressed: { launcher.selected = Math.min(launcher.matches.length - 1, launcher.selected + 1); results.positionViewAtIndex(launcher.selected, ListView.Contain); }
            Keys.onUpPressed: { launcher.selected = Math.max(0, launcher.selected - 1); results.positionViewAtIndex(launcher.selected, ListView.Contain); }
            Text {
                anchors.fill: parent
                visible: !search.text
                text: launcher.state.launcherMode === "run" ? "command…" : "launch…"
                color: Theme.colors.textMuted
                font: search.font
            }
        }
        Rectangle { id: separator; anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 44 } height: 1; color: Theme.colors.border }
        ListView {
            id: results
            visible: launcher.state.launcherMode === "drun"
            anchors { top: separator.bottom; left: parent.left; right: parent.right; margins: 12 }
            // Show complete 28px rows at 32px pitch, like the reference launcher.
            height: Math.max(0, Math.floor((parent.height - 69) / 32) * 32 - 4)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            snapMode: ListView.SnapToItem
            spacing: 4
            model: launcher.matches
            currentIndex: launcher.selected
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: results.width
                height: 28
                color: index === launcher.selected ? Theme.colors.accent : Theme.colors.background
                Text {
                    anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                    verticalAlignment: Text.AlignVCenter
                    text: launcher.state.escapeHtml(parent.modelData.name) + (parent.modelData.genericName ? " <i>(" + launcher.state.escapeHtml(parent.modelData.genericName) + ")</i>" : "")
                    textFormat: Text.RichText
                    elide: Text.ElideRight
                    font.family: Theme.fonts.serif
                    font.pointSize: Theme.fonts.sizes.serifUi
                    color: parent.index === launcher.selected ? Theme.colors.background : Theme.colors.text
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: launcher.selected = parent.index
                    onClicked: launcher.activate()
                }
            }
            Text {
                visible: launcher.matches.length === 0
                text: "No matching applications"
                font.family: Theme.fonts.serif
                font.italic: true
                font.pointSize: Theme.fonts.sizes.serifUi
                color: Theme.colors.textMuted
            }
        }
        Text {
            visible: launcher.state.launcherMode === "run"
            anchors { top: separator.bottom; left: parent.left; right: parent.right; margins: 12 }
            text: "Enter to run · Escape to close"
            font.family: Theme.fonts.serif
            font.pointSize: Theme.fonts.sizes.serifUi
            font.italic: true
            color: Theme.colors.textMuted
        }
    }
}
