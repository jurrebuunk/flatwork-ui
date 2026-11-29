import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Wayland

PanelWindow {
    id: panel
    required property var state
    property string confirmation: ""
    readonly property var adapter: Bluetooth.defaultAdapter
    visible: state.popup === "controls" || state.popup === "notifications"
    screen: Quickshell.screens.find(s => s.name === state.focusedOutput) || Quickshell.screens[0]
    anchors { bottom: true; right: true }
    margins { bottom: Theme.barHeight + 16; right: 16 }
    implicitWidth: Math.min(380, screen ? screen.width - 32 : 380)
    implicitHeight: Math.min(640, screen ? screen.height - Theme.barHeight - 48 : 640)
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    onVisibleChanged: { confirmation = ""; if (visible) { state.refreshConnections(); content.forceActiveFocus(); } }
    ShellFrame {
        anchors.fill: parent
        FocusScope {
            id: content
            anchors.fill: parent
            Keys.onEscapePressed: panel.state.closePopup()
            ColumnLayout {
                anchors { fill: parent; margins: 12 }
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: panel.state.popup === "notifications" ? "Notifications" : "Desktop controls"; font.family: Theme.fonts.serif; font.pointSize: Theme.fonts.sizes.serifUi; color: Theme.colors.text; Layout.fillWidth: true }
                    ShellButton { text: "Close"; onClicked: panel.state.closePopup() }
                }
                Text {
                    visible: !!panel.state.error
                    Layout.fillWidth: true
                    text: panel.state.error
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.colors.error
                    font.family: Theme.fonts.serif; font.pointSize: Theme.fonts.sizes.serifUi
                }
                RowLayout {
                    visible: panel.state.popup === "notifications"
                    ShellButton { text: panel.state.doNotDisturb ? "Resume popups" : "Pause popups"; onClicked: panel.state.doNotDisturb = !panel.state.doNotDisturb }
                    ShellButton { text: "Clear history"; enabled: panel.state.history.length > 0; onClicked: panel.state.history = [] }
                }
                ScrollView {
                    visible: panel.state.popup === "notifications"
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true
                    ColumnLayout {
                        width: parent.width
                        spacing: 12
                        Text { visible: panel.state.history.length === 0; text: "No notifications yet"; font.family: Theme.fonts.serif; font.italic: true; font.pointSize: Theme.fonts.sizes.serifUi; color: Theme.colors.textMuted }
                        Repeater {
                            model: panel.state.history
                            delegate: ColumnLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                Text { Layout.fillWidth: true; text: modelData.appName; textFormat: Text.PlainText; color: Theme.colors.textMuted; font.family: Theme.fonts.serif; font.italic: true; font.pointSize: Theme.fonts.sizes.serifUi }
                                Text { Layout.fillWidth: true; text: modelData.summary; textFormat: Text.PlainText; color: Theme.colors.text; font.family: Theme.fonts.mono; font.pointSize: Theme.fonts.sizes.ui; wrapMode: Text.Wrap }
                                Text { Layout.fillWidth: true; text: modelData.body; textFormat: Text.PlainText; color: Theme.colors.text; font.family: Theme.fonts.mono; font.pointSize: Theme.fonts.sizes.ui; wrapMode: Text.Wrap }
                                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.colors.border }
                            }
                        }
                    }
                }
                ScrollView {
                    visible: panel.state.popup === "controls"
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true
                    ColumnLayout {
                        width: panel.width - 40
                        spacing: 10
                        Text { text: "Audio output"; color: Theme.colors.textMuted; font.family: Theme.fonts.serif; font.italic: true; font.pointSize: Theme.fonts.sizes.serifUi }
                        RowLayout {
                            ShellButton { text: "−"; Accessible.name: "Decrease volume"; enabled: panel.state.haveAudio; onClicked: panel.state.setVolume("down") }
                            Text { Layout.fillWidth: true; text: panel.state.haveAudio ? panel.state.volume + "%" : "Unavailable"; color: Theme.colors.text; font.family: Theme.fonts.mono; font.pointSize: Theme.fonts.sizes.ui }
                            ShellButton { text: "+"; Accessible.name: "Increase volume"; enabled: panel.state.haveAudio; onClicked: panel.state.setVolume("up") }
                            ShellButton { text: panel.state.muted ? "Unmute" : "Mute"; enabled: panel.state.haveAudio; onClicked: panel.state.setVolume("mute") }
                        }
                        Text { visible: panel.state.telemetry.brightness !== null; text: "Display brightness"; color: Theme.colors.textMuted; font.family: Theme.fonts.serif; font.italic: true; font.pointSize: Theme.fonts.sizes.serifUi }
                        RowLayout {
                            visible: panel.state.telemetry.brightness !== null && panel.state.telemetry.brightness !== undefined
                            ShellButton { text: "−"; Accessible.name: "Decrease brightness"; enabled: !panel.state.busy; onClicked: panel.state.setBrightness("down") }
                            Text { Layout.fillWidth: true; text: panel.state.telemetry.brightness + "%"; color: Theme.colors.text; font.family: Theme.fonts.mono; font.pointSize: Theme.fonts.sizes.ui }
                            ShellButton { text: "+"; Accessible.name: "Increase brightness"; enabled: !panel.state.busy; onClicked: panel.state.setBrightness("up") }
                        }
                        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.colors.border }
                        Text { text: "Network · saved connections"; color: Theme.colors.textMuted; font.family: Theme.fonts.serif; font.italic: true; font.pointSize: Theme.fonts.sizes.serifUi }
                        Repeater {
                            model: panel.state.savedConnections
                            delegate: ShellButton {
                                required property var modelData
                                Layout.fillWidth: true
                                text: modelData.name
                                enabled: !panel.state.busy
                                onClicked: panel.state.perform([Theme.helper, "connect", modelData.uuid])
                            }
                        }
                        RowLayout {
                            ShellButton { text: "Wi-Fi on"; enabled: !panel.state.busy; onClicked: panel.state.perform([Theme.helper, "wifi", "on"]) }
                            ShellButton { text: "Wi-Fi off"; enabled: !panel.state.busy; onClicked: panel.state.perform([Theme.helper, "wifi", "off"]) }
                        }
                        ShellButton { text: "Configure connections…"; Layout.fillWidth: true; onClicked: { panel.state.closePopup(); if (!panel.state.preview) Quickshell.execDetached(["nm-connection-editor"]); } }
                        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.colors.border }
                        Text { text: "Bluetooth"; color: Theme.colors.textMuted; font.family: Theme.fonts.serif; font.italic: true; font.pointSize: Theme.fonts.sizes.serifUi }
                        ShellButton { text: !panel.adapter ? "No Bluetooth adapter" : panel.adapter.enabled ? "Turn Bluetooth off" : "Turn Bluetooth on"; enabled: !!panel.adapter && !panel.state.preview; onClicked: panel.adapter.enabled = !panel.adapter.enabled }
                        Repeater {
                            model: panel.adapter ? panel.adapter.devices.values.filter(device => device.paired) : []
                            delegate: ShellButton {
                                required property var modelData
                                Layout.fillWidth: true
                                text: modelData.name + (modelData.connected ? " · connected" : "")
                                enabled: !panel.state.preview
                                onClicked: modelData.connected ? modelData.disconnect() : modelData.connect()
                            }
                        }
                        ShellButton { text: "Pair devices…"; Layout.fillWidth: true; onClicked: { panel.state.closePopup(); if (!panel.state.preview) Quickshell.execDetached(["blueman-manager"]); } }
                    }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.colors.border }
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    ShellButton { text: "Lock"; onClicked: panel.state.lock() }
                    ShellButton { text: "Suspend"; onClicked: { panel.confirmation = "suspend"; } }
                    ShellButton { text: "Log out"; onClicked: panel.confirmation = "logout" }
                    ShellButton { text: "Restart"; onClicked: panel.confirmation = "reboot" }
                    ShellButton { text: "Power off"; onClicked: panel.confirmation = "poweroff" }
                }
                RowLayout {
                    visible: !!panel.confirmation
                    ShellButton { text: "Confirm " + panel.confirmation; onClicked: panel.state.sessionAction(panel.confirmation) }
                    ShellButton { text: "Cancel"; onClicked: panel.confirmation = "" }
                }
            }
        }
    }
}
