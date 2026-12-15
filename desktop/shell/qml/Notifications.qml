import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland

Scope {
    id: notifications
    required property var state
    // The spec lets app_icon be a file:// URI or an absolute path as well as
    // an icon name; niri sends its screenshots this way.
    function iconSource(appIcon) {
        if (!appIcon) return "";
        if (appIcon.includes("://")) return appIcon;
        if (appIcon.startsWith("/")) return "file://" + appIcon;
        return Quickshell.iconPath(appIcon, true);
    }
    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true
        persistenceSupported: false
        onNotification: notification => {
            notification.tracked = true;
            notifications.state.remember(notification);
        }
    }
    PanelWindow {
        id: popups
        visible: (!notifications.state.doNotDisturb && server.trackedNotifications.values.length > 0) || (notifications.state.preview && !notifications.state.previewMenu)
        screen: Quickshell.screens.find(s => s.name === notifications.state.focusedOutput) || Quickshell.screens[0]
        anchors { top: true; right: true }
        margins { top: 16; right: 16 }
        implicitWidth: Math.min(300, screen ? screen.width - 32 : 300)
        implicitHeight: list.implicitHeight
        color: "transparent"
        // Measure from the screen edge, so toasts stay put when the launcher
        // bar reserves the top; they sit beside it, never under it.
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        Column {
            id: list
            width: parent.width
            // Mako: 16px margin between toasts, at most five visible at once.
            spacing: 16
            Repeater {
                id: toastRepeater
                model: notifications.state.preview ? [] : server.trackedNotifications.values.slice(-5)
                delegate: Rectangle {
                    id: toast
                    required property var modelData
                    required property int index
                    // The newest toast is the last one in the list.
                    readonly property bool newest: index === toastRepeater.count - 1
                    width: list.width
                    implicitHeight: toastContent.implicitHeight + 24
                    color: Theme.colors.background
                    // ShellFrame's line: inset 3px so a dark ring surrounds it.
                    Rectangle {
                        anchors { fill: parent; margins: 3 }
                        color: "transparent"
                        border.width: 1
                        border.color: toast.modelData.urgency === NotificationUrgency.Critical ? Theme.colors.error : toast.newest ? Theme.colors.accent : Theme.colors.border
                    }
                    HoverHandler { id: toastHover }
                    // Mako defaults: left click invokes the default action, right click dismisses.
                    TapHandler {
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onTapped: (point, button) => {
                            const action = toast.modelData.actions.find(a => a.identifier === "default");
                            if (button === Qt.LeftButton && action) action.invoke();
                            else toast.modelData.dismiss();
                        }
                    }
                    RowLayout {
                        id: toastContent
                        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 12 }
                        spacing: 12
                        Image {
                            visible: !!source
                            source: toast.modelData.image || notifications.iconSource(toast.modelData.appIcon)
                            Layout.preferredWidth: 64; Layout.preferredHeight: 40
                            fillMode: Image.PreserveAspectFit
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.fillWidth: true
                                text: toast.modelData.summary
                                textFormat: Text.PlainText
                                font.family: Theme.fonts.mono; font.pointSize: Theme.fonts.sizes.ui; font.bold: true
                                color: Theme.colors.text
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: !!text
                                text: toast.modelData.body
                                textFormat: Text.PlainText
                                font.family: Theme.fonts.mono; font.pointSize: Theme.fonts.sizes.ui
                                color: Theme.colors.text
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                                elide: Text.ElideRight
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 4
                                Repeater {
                                    model: toast.modelData.actions
                                    delegate: ShellButton {
                                        required property var modelData
                                        text: modelData.text
                                        height: 24
                                        onClicked: modelData.invoke()
                                    }
                                }
                            }
                        }
                        ShellButton {
                            visible: toastHover.hovered
                            text: "×"
                            Accessible.name: "Dismiss notification"
                            implicitWidth: 22; implicitHeight: 22
                            Layout.alignment: Qt.AlignTop
                            onClicked: toast.modelData.dismiss()
                        }
                    }
                    Timer {
                        interval: toast.modelData.expireTimeout > 0 ? toast.modelData.expireTimeout : 10000
                        running: toast.modelData.urgency !== NotificationUrgency.Critical && toast.modelData.expireTimeout !== 0
                        onTriggered: toast.modelData.expire()
                    }
                }
            }
            Rectangle {
                visible: notifications.state.preview
                width: list.width
                height: 88
                color: Theme.colors.background
                Rectangle { anchors { fill: parent; margins: 3 } color: "transparent"; border.width: 1; border.color: Theme.colors.border }
                RowLayout {
                    anchors { fill: parent; margins: 12 }
                    spacing: 12
                    Image { source: "file://" + Theme.wallpaper; Layout.preferredWidth: 64; Layout.preferredHeight: 40; fillMode: Image.PreserveAspectCrop }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text { Layout.fillWidth: true; text: "Screenshot captured"; elide: Text.ElideRight; font.family: Theme.fonts.mono; font.pointSize: Theme.fonts.sizes.ui; font.bold: true; color: Theme.colors.text }
                        Text { Layout.fillWidth: true; text: "You can paste the image from the clipboard."; maximumLineCount: 2; wrapMode: Text.Wrap; elide: Text.ElideRight; font.family: Theme.fonts.mono; font.pointSize: Theme.fonts.sizes.ui; color: Theme.colors.text }
                    }
                }
            }
        }
    }
    PanelWindow {
        id: osd
        visible: notifications.state.osdVisible || (notifications.state.preview && !notifications.state.previewMenu)
        screen: Quickshell.screens.find(s => s.name === notifications.state.focusedOutput) || Quickshell.screens[0]
        anchors.top: true
        margins.top: 16
        implicitWidth: 280
        implicitHeight: 42
        exclusiveZone: 0
        color: Theme.colors.background
        WlrLayershell.layer: WlrLayer.Overlay
        readonly property bool brightness: notifications.state.osdKind === "brightness"
        readonly property int value: notifications.state.preview ? 90 : brightness ? (notifications.state.telemetry.brightness || 0) : notifications.state.volume
        Rectangle { anchors { fill: parent; margins: 3 } color: "transparent"; border.width: 1; border.color: Theme.colors.accent }
        RowLayout {
            anchors { fill: parent; margins: 12 }
            spacing: 12
            SymbolicIcon {
                name: osd.brightness ? "display-brightness-symbolic" : notifications.state.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
                Layout.preferredWidth: 14; Layout.preferredHeight: 14
            }
            Rectangle {
                Layout.fillWidth: true
                height: 4
                color: Theme.colors.border
                Rectangle { height: parent.height; width: parent.width * Math.min(100, osd.value) / 100; color: Theme.colors.accent }
            }
            Text { text: !osd.brightness && notifications.state.muted ? "mut" : osd.value + "%"; font.family: Theme.fonts.serif; font.pointSize: Theme.fonts.sizes.ui; color: Theme.colors.text }
        }
    }
}
