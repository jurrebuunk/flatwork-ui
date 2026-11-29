import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Polkit
import Quickshell.Wayland

Scope {
    id: authentication
    required property var state
    PolkitAgent { id: agent }
    Connections {
        target: agent.flow
        function onIsResponseRequiredChanged() {
            response.text = "";
            if (agent.flow && agent.flow.isResponseRequired) response.forceActiveFocus();
        }
    }
    PanelWindow {
        id: dialog
        visible: !!agent.flow && !agent.flow.isCompleted
        screen: Quickshell.screens.find(s => s.name === authentication.state.focusedOutput) || Quickshell.screens[0]
        implicitWidth: Math.min(420, screen ? screen.width - 32 : 420)
        implicitHeight: form.implicitHeight + 40
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        onVisibleChanged: if (visible) { response.text = ""; response.forceActiveFocus(); }
        ShellFrame {
            anchors.fill: parent
            ColumnLayout {
                id: form
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 16 }
                spacing: 12
                Text { Layout.fillWidth: true; text: agent.flow ? agent.flow.message : ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; font.family: Theme.fonts.serif; font.pointSize: Theme.fonts.sizes.serifUi; color: Theme.colors.text }
                ComboBox {
                    visible: !!agent.flow && agent.flow.identities.length > 1
                    Layout.fillWidth: true
                    model: agent.flow ? agent.flow.identities.map(identity => identity.displayName + " (" + identity.string + ")") : []
                    onActivated: if (agent.flow) agent.flow.selectedIdentity = agent.flow.identities[currentIndex]
                }
                Text { Layout.fillWidth: true; text: agent.flow ? agent.flow.inputPrompt : ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; color: Theme.colors.textMuted; font.family: Theme.fonts.serif; font.italic: true; font.pointSize: Theme.fonts.sizes.serifUi }
                TextField {
                    id: response
                    Layout.fillWidth: true
                    enabled: !!agent.flow && agent.flow.isResponseRequired
                    echoMode: agent.flow && agent.flow.responseVisible ? TextInput.Normal : TextInput.Password
                    color: Theme.colors.text
                    selectionColor: Theme.colors.accent
                    font.family: Theme.fonts.serif; font.pointSize: Theme.fonts.sizes.serifUi
                    background: Rectangle { color: Theme.colors.background; border.color: response.activeFocus ? Theme.colors.accentBright : Theme.colors.border; border.width: response.activeFocus ? 2 : 1 }
                    Accessible.name: "Authentication response"
                    onAccepted: if (agent.flow && agent.flow.isResponseRequired) { agent.flow.submit(text); text = ""; }
                    Keys.onEscapePressed: if (agent.flow) agent.flow.cancelAuthenticationRequest()
                }
                Text { Layout.fillWidth: true; visible: !!text; text: agent.flow ? agent.flow.supplementaryMessage : ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; color: agent.flow && agent.flow.supplementaryIsError ? Theme.colors.error : Theme.colors.textMuted; font.family: Theme.fonts.serif; font.pointSize: Theme.fonts.sizes.serifUi }
                RowLayout {
                    ShellButton { text: "Authenticate"; enabled: response.enabled; onClicked: if (agent.flow) { agent.flow.submit(response.text); response.text = ""; } }
                    ShellButton { text: "Cancel"; onClicked: if (agent.flow) agent.flow.cancelAuthenticationRequest() }
                }
            }
        }
    }
}
