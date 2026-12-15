import QtQuick

Rectangle {
    id: frame
    default property alias contents: slot.data
    property color lineColor: Theme.colors.border
    color: Theme.colors.background
    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        color: Theme.colors.background
        border.width: 1
        border.color: frame.lineColor
    }
    Item { id: slot; anchors.fill: parent; anchors.margins: 4 }
}
