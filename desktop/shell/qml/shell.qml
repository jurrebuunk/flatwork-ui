import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    ShellState { id: desktopState }
    Variants {
        model: Quickshell.screens
        delegate: Bar { state: desktopState }
    }
    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            required property var modelData
            screen: modelData
            color: Theme.colors.background
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Background
            mask: Region {}
            Image {
                anchors.fill: parent
                source: "file://" + Theme.wallpaper
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
            }
        }
    }
    Launcher { state: desktopState }
    Notifications { state: desktopState }
    ControlPanel { state: desktopState }
    LazyLoader {
        active: !desktopState.preview
        Authentication { state: desktopState }
    }
}
