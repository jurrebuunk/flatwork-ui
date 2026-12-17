import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.SystemTray

// Mirrors Flatwork's Waybar: a 3px background-colored frame with an inset 1px
// structural line on the left, top and right only. The bottom edge stays open.
PanelWindow {
    id: bar
    required property var state
    required property var modelData
    // Menu objects by id; each provides barText and barLook for its module.
    required property var menus
    readonly property int inset: 4
    readonly property int contentHeight: Theme.barHeight - inset
    screen: modelData
    color: Theme.colors.background
    anchors { left: true; right: true; bottom: true }
    readonly property int sideMargin: screen ? Math.round(screen.width * (1 - Theme.barWidth) / 2) : 0
    margins.left: sideMargin
    margins.right: sideMargin
    implicitHeight: Theme.barHeight
    exclusiveZone: implicitHeight
    property bool compact: width < 1000
    // Left to right; the power button sits at the screen edge.
    readonly property var order: ["cpu", "memory", "brightness", "volume", "bluetooth", "battery", "network", "clock", "dnd", "power"]
    readonly property var looks: ({
        normal: ["transparent", Theme.colors.text],
        hover: [Theme.colors.surfaceAlt, Theme.colors.text],
        open: [Theme.colors.accent, Theme.colors.background],
        warn: ["transparent", Theme.colors.warning],
        good: ["transparent", Theme.colors.success],
        error: [Theme.colors.error, Theme.colors.background]
    })

    // Report where the open module is, so its menu can centre over it.
    readonly property Item openModule: {
        if (state.popupScreen !== (screen ? screen.name : "") || !state.menuOpen) return null;
        const index = order.indexOf(state.popup);
        // Depend on count so this re-runs once the Repeater has built its items.
        return index >= 0 && modules.count > index ? modules.itemAt(index) : null;
    }
    Binding {
        when: !!bar.openModule && bar.openModule.visible
        target: bar.state
        property: "popupCenter"
        value: bar.openModule ? bar.sideMargin + rightRow.x + bar.openModule.x + bar.openModule.width / 2 : 0
    }

    Rectangle { x: 3; y: 3; width: parent.width - 6; height: 1; color: Theme.colors.border }
    Rectangle { x: 3; y: 3; width: 1; height: parent.height - 3; color: Theme.colors.border }
    Rectangle { x: parent.width - 4; y: 3; width: 1; height: parent.height - 3; color: Theme.colors.border }

    Row {
        x: bar.inset; y: bar.inset
        Repeater {
            model: bar.state.workspaces.filter(w => bar.state.preview || w.output === bar.screen.name).sort((a, b) => a.idx - b.idx)
            delegate: Rectangle {
                required property var modelData
                width: bar.contentHeight
                height: bar.contentHeight
                color: modelData.is_urgent ? Theme.colors.error : (modelData.is_active || workspaceMouse.containsMouse ? Theme.colors.border : Theme.colors.background)
                Text {
                    anchors.centerIn: parent
                    text: parent.modelData.idx
                    font.family: Theme.fonts.serif; font.pixelSize: 16
                    color: parent.modelData.is_urgent ? Theme.colors.background : Theme.colors.text
                }
                MouseArea {
                    id: workspaceMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: bar.state.focusWorkspace(bar.screen.name, parent.modelData.idx)
                    onWheel: event => { if (!bar.state.preview) Quickshell.execDetached(["niri", "msg", "action", event.angleDelta.y > 0 ? "focus-workspace-up" : "focus-workspace-down"]); }
                }
            }
        }
    }

    Row {
        id: rightRow
        anchors { right: parent.right; rightMargin: bar.inset }
        y: bar.inset
        Row {
            spacing: 4
            rightPadding: 4
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: SystemTray.items
                delegate: Image {
                    required property var modelData
                    width: 16; height: 16
                    source: modelData.icon
                    sourceSize.width: 16; sourceSize.height: 16
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: event => {
                            if (event.button === Qt.RightButton || parent.modelData.onlyMenu) parent.modelData.display(bar, mapToItem(bar.contentItem, 0, 0).x, 0);
                            else if (event.button === Qt.MiddleButton) parent.modelData.secondaryActivate();
                            else parent.modelData.activate();
                        }
                        onWheel: event => parent.modelData.scroll(event.angleDelta.y, false)
                    }
                }
            }
        }
        Repeater {
            id: modules
            model: bar.order
            delegate: Rectangle {
                id: module
                required property string modelData
                // The dnd module opens the clock menu, where notifications live.
                readonly property string menuId: modelData === "dnd" ? "clock" : modelData
                readonly property var menu: bar.menus[menuId] || null
                readonly property bool isOpen: bar.state.popup === menuId && bar.state.popupScreen === (bar.screen ? bar.screen.name : "")
                readonly property string look: {
                    if (modelData === "dnd") return menu && menu.d.dnd ? "warn" : "hidden";
                    if ((modelData === "cpu" || modelData === "memory") && bar.compact) return "hidden";
                    return menu ? menu.barLook : "hidden";
                }
                readonly property var colors: bar.looks[isOpen ? "open" : look === "error" ? "error" : mouse.containsMouse ? "hover" : look === "warn" ? "warn" : look === "good" ? "good" : "normal"]
                visible: look !== "hidden"
                width: visible ? (modelData === "power" ? powerLabel.implicitWidth : label.implicitWidth) + 6 : 0
                height: bar.contentHeight
                color: colors[0]
                Text {
                    id: label
                    visible: module.modelData !== "power"
                    x: 3
                    height: parent.height
                    verticalAlignment: Text.AlignVCenter
                    text: module.modelData === "dnd" ? "[dnd]" : module.menu ? module.menu.barText : ""
                    textFormat: Text.PlainText
                    font.family: Theme.fonts.serif
                    font.pixelSize: 16
                    font.features: ({ "tnum": 1 })
                    color: module.colors[1] === Theme.colors.text && module.look === "warn" ? Theme.colors.warning
                        : module.colors[1] === Theme.colors.text && module.look === "good" ? Theme.colors.success : module.colors[1]
                }
                Row {
                    id: powerLabel
                    visible: module.modelData === "power"
                    x: 3
                    height: parent.height
                    Text { height: parent.height; verticalAlignment: Text.AlignVCenter; text: "["; font.family: Theme.fonts.serif; font.pixelSize: 16; color: module.colors[1] }
                    Item {
                        width: 15; height: parent.height
                        Shape {
                            x: 1; anchors.verticalCenter: parent.verticalCenter
                            width: 13; height: 13
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: module.colors[1]
                                strokeWidth: 1.3
                                fillColor: "transparent"
                                capStyle: ShapePath.SquareCap
                                PathSvg { path: "M6.5 1.5v5M3.4 3.6a4.4 4.4 0 1 0 6.2 0" }
                            }
                        }
                    }
                    Text { height: parent.height; verticalAlignment: Text.AlignVCenter; text: "]"; font.family: Theme.fonts.serif; font.pixelSize: 16; color: module.colors[1] }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Session"
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: event => {
                        if (module.modelData === "volume" && event.button === Qt.RightButton) bar.state.setVolume("mute");
                        else bar.state.togglePopup(module.menuId, bar.screen ? bar.screen.name : "");
                    }
                    onWheel: event => {
                        if (module.modelData === "volume") bar.state.setVolume(event.angleDelta.y > 0 ? "up" : "down");
                        else if (module.modelData === "brightness") bar.state.setBrightness(event.angleDelta.y > 0 ? "up" : "down");
                    }
                }
            }
        }
    }
}
