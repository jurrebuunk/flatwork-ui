import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

// Mirrors Flatwork's Waybar: a 3px background-colored frame with an inset 1px
// structural line on the left, top and right only. The bottom edge stays open.
PanelWindow {
    id: bar
    required property var state
    required property var modelData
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
    SystemClock { id: clock; precision: SystemClock.Seconds }

    component Module: Text {
        height: bar.contentHeight
        verticalAlignment: Text.AlignVCenter
        leftPadding: 2; rightPadding: 2
        font.family: Theme.fonts.serif
        font.pointSize: Theme.fonts.sizes.serifUi
        color: Theme.colors.text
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
                Text { anchors.centerIn: parent; text: parent.modelData.idx; font.family: Theme.fonts.serif; font.pointSize: Theme.fonts.sizes.serifUi; color: Theme.colors.text }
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
        anchors { right: parent.right; rightMargin: bar.inset }
        y: bar.inset
        Row {
            spacing: 4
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
        Module {
            visible: !bar.compact && bar.state.telemetry.temperature !== null && bar.state.telemetry.temperature !== undefined
            text: "[c:" + bar.state.telemetry.temperature + "°]"
        }
        Module {
            visible: !bar.compact && !!bar.state.telemetry.memory
            text: bar.state.telemetry.memory ? "[m:" + bar.state.telemetry.memory.used.toFixed(1) + "Gi/" + Math.round(bar.state.telemetry.memory.total) + "Gi]" : ""
        }
        Module {
            visible: bar.state.telemetry.brightness !== null && bar.state.telemetry.brightness !== undefined
            text: "[br:" + bar.state.telemetry.brightness + "%]"
            MouseArea { anchors.fill: parent; onClicked: bar.state.togglePopup("controls"); onWheel: event => bar.state.setBrightness(event.angleDelta.y > 0 ? "up" : "down") }
        }
        Module {
            text: !bar.state.haveAudio ? "[v:—]" : bar.state.muted ? "[v:mut]" : "[v:" + bar.state.volume + "%" + (bar.state.bluetoothAudio ? "bt" : "") + "]"
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: event => event.button === Qt.RightButton ? bar.state.togglePopup("controls") : bar.state.setVolume("mute")
                onWheel: event => bar.state.setVolume(event.angleDelta.y > 0 ? "up" : "down")
            }
        }
        Module {
            visible: !!bar.state.telemetry.battery
            text: {
                const battery = bar.state.telemetry.battery;
                if (!battery) return "";
                // Same suffixes as Waybar's format-charging/-discharging/-plugged.
                const suffix = {Charging: "chg", Discharging: "dis", "Not charging": "ac"}[battery.status] || "";
                return "[b:" + battery.percentage + "%" + suffix + "]";
            }
            MouseArea { anchors.fill: parent; onClicked: bar.state.togglePopup("controls") }
        }
        Module {
            text: {
                const network = bar.state.telemetry.network;
                return !network || network.kind === "disconnected" ? "[w:dis]" : network.kind === "ethernet" ? "[w:eth]" : "[w:" + network.dbm + "dBm]";
            }
            MouseArea { anchors.fill: parent; onClicked: { bar.state.togglePopup("controls"); bar.state.refreshConnections(); } }
        }
        Module {
            text: "[" + Qt.formatDateTime(clock.date, "yyyy-MM-dd") + " W" + bar.state.isoWeek(clock.date) + "-" + (clock.date.getDay() || 7) + " " + Qt.formatDateTime(clock.date, "HH:mm:ss") + "]"
            MouseArea { anchors.fill: parent; onClicked: bar.state.togglePopup("notifications") }
        }
    }
}
