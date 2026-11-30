import QtQuick
import QtQuick.Effects
import Quickshell

// A symbolic icon-theme icon drawn in a theme color. Qt renders symbolic SVGs
// in their stock grey, so the icon is used as an alpha mask over a solid fill.
Item {
    id: icon
    required property string name
    property color color: Theme.colors.text
    Image {
        id: glyph
        anchors.fill: parent
        source: Quickshell.iconPath(icon.name)
        sourceSize: Qt.size(icon.width, icon.height)
        visible: false
        layer.enabled: true
    }
    Rectangle {
        id: fill
        anchors.fill: parent
        color: icon.color
        visible: false
        layer.enabled: true
    }
    MultiEffect {
        anchors.fill: parent
        source: fill
        maskEnabled: true
        maskSource: glyph
    }
}
