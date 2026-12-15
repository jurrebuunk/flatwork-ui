import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    ShellState { id: desktopState }
    // One menu per bar module; ShellState.popup holds the open menu's id.
    CpuMenu { id: cpuMenu; state: desktopState }
    MemoryMenu { id: memoryMenu; state: desktopState }
    DisplayMenu { id: displayMenu; state: desktopState }
    SoundMenu { id: soundMenu; state: desktopState }
    BluetoothMenu { id: bluetoothMenu; state: desktopState }
    BatteryMenu { id: batteryMenu; state: desktopState }
    NetworkMenu { id: networkMenu; state: desktopState }
    ClockMenu { id: clockMenu; state: desktopState }
    SessionMenu { id: sessionMenu; state: desktopState }
    Variants {
        model: Quickshell.screens
        delegate: Bar {
            state: desktopState
            menus: ({cpu: cpuMenu, memory: memoryMenu, brightness: displayMenu, volume: soundMenu, bluetooth: bluetoothMenu,
                     battery: batteryMenu, network: networkMenu, clock: clockMenu, power: sessionMenu})
        }
    }
    // A click anywhere outside the open menu (but not on the bar, whose
    // exclusive zone this avoids) closes it.
    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            required property var modelData
            screen: modelData
            visible: desktopState.menuOpen && desktopState.popupScreen === modelData.name
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "flatwork-menu-dismiss"
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: desktopState.closePopup() }
        }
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
    LazyLoader {
        active: !desktopState.preview
        Authentication { state: desktopState }
    }
}
