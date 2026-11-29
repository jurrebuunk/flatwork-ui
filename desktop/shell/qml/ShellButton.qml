import QtQuick
import QtQuick.Controls

Button {
    id: control
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    implicitHeight: 30
    implicitWidth: label.implicitWidth + 16
    padding: 6
    font.family: Theme.fonts.serif
    font.pointSize: Theme.fonts.sizes.serifUi
    Accessible.name: text
    contentItem: Text {
        id: label
        text: control.text
        color: control.enabled ? Theme.colors.text : Theme.colors.textFaint
        font: control.font
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignLeft
        elide: Text.ElideRight
    }
    background: Rectangle {
        color: control.down ? Theme.colors.surfaceAlt : control.hovered ? Theme.colors.surface : Theme.colors.background
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? Theme.colors.accentBright : Theme.colors.border
    }
}
