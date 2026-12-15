import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// One bar module's menu: centred over its module, 8px above the bar, drawn
// from token rows (see Tokens.js). Each menu file fills `rows` and the bar
// readout (`barText`, `barLook`) from the same data, so preview samples drive
// the bar and the menu alike.
PanelWindow {
    id: menu
    required property var state
    property string menuId
    property int menuWidth: 300
    property var rows: []
    property string barText: ""
    // normal | warn | error | hidden
    property string barLook: "normal"
    // Preview variant from FLATWORK_SHELL_PREVIEW_MENU / _STATES; "" when live.
    readonly property string variant: state.previewVariants[menuId] || ""
    readonly property bool open: state.popup === menuId
    // Values typed into input tokens, by key. Not a binding source on purpose:
    // typing must not rebuild the rows.
    property var inputs: ({})
    signal inputsReset()
    function resetInputs(values) { inputs = values || {}; inputsReset(); }

    readonly property var palette: ({
        text: Theme.colors.text, muted: Theme.colors.textMuted, faint: Theme.colors.textFaint,
        accent: Theme.colors.accent, focus: Theme.colors.accentBright, hover: Theme.colors.surfaceAlt,
        warn: Theme.colors.warning, errorText: "#d88a8a", inputFill: "#141212", inputText: "#ece9e9",
        line: Theme.colors.border, background: Theme.colors.background
    })
    function toneColor(tone) {
        return tone === "a" ? palette.accent : tone === "m" ? palette.muted : tone === "e" ? palette.errorText : tone === "w" ? palette.warn : palette.text;
    }

    visible: open
    screen: Quickshell.screens.find(s => s.name === state.popupScreen) || Quickshell.screens[0]
    anchors { left: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    // Same spacing as windows: their border sits (gap - 3)px above the bar's
    // zone and the bar's line is 3px inside it. The menu's line is 3px inside
    // its own frame, so the frame dips into the bar's dark top edge.
    margins.bottom: Theme.barHeight + (Theme.windowGap - 3) - 3
    margins.left: {
        const width = screen ? screen.width : menuWidth;
        return Math.round(Math.max(0, Math.min(width - menuWidth, state.popupCenter - menuWidth / 2)));
    }
    implicitWidth: menuWidth
    implicitHeight: column.implicitHeight + 20
    color: Theme.colors.background
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "flatwork-menu"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    onVisibleChanged: if (visible) scope.forceActiveFocus()

    readonly property int contentWidth: menuWidth - 24
    // Eight calendar columns with seven 6px gaps, inside the row's 2px padding.
    readonly property real cellWidth: (contentWidth - 4 - 42) / 8

    ShellFrame {
        anchors.fill: parent
        lineColor: Theme.colors.accent
        FocusScope {
            id: scope
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: menu.state.closePopup()
            Column {
                id: column
                x: 8; y: 6
                width: menu.contentWidth
                Repeater {
                    model: menu.rows.length
                    delegate: Item {
                        id: rowItem
                        required property int index
                        readonly property var row: menu.rows[index] || ({t: []})
                        width: column.width
                        height: 20 + (row.sep ? 6 : 0)
                        // Rows with an action act as one button (Enter/Space/click).
                        Item {
                            id: rowButton
                            y: rowItem.row.sep ? 6 : 0
                            width: parent.width; height: 20
                            activeFocusOnTab: !!rowItem.row.act
                            Keys.onReturnPressed: rowItem.row.act()
                            Keys.onEnterPressed: rowItem.row.act()
                            Keys.onSpacePressed: rowItem.row.act()
                            Rectangle {
                                anchors.fill: parent
                                color: rowItem.row.sel ? menu.palette.accent
                                    : rowItem.row.busy || (rowItem.row.act && rowMouse.containsMouse) ? menu.palette.hover : "transparent"
                            }
                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                enabled: !!rowItem.row.act
                                hoverEnabled: true
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: rowItem.row.act()
                            }
                            Rectangle {
                                anchors.fill: parent
                                visible: rowButton.activeFocus
                                color: "transparent"
                                border.width: 2; border.color: menu.palette.focus
                            }
                        }
                        RowLayout {
                            x: 2; y: rowButton.y
                            width: parent.width - 4; height: 20
                            spacing: 6
                            Repeater {
                                model: rowItem.row.t.length
                                delegate: Loader {
                                    required property int index
                                    readonly property var tk: rowItem.row.t[index] || ({kind: "spacer"})
                                    readonly property bool sel: !!rowItem.row.sel
                                    Layout.fillWidth: tk.kind === "spacer" || tk.kind === "input" || !!tk.fill
                                    Layout.preferredWidth: tk.cal ? menu.cellWidth : tk.label ? 64 : (tk.kind === "spacer" ? 0 : -1)
                                    Layout.minimumWidth: tk.fill ? 0 : -1
                                    // Only spacers, inputs and `fill` text take spare width.
                                    Layout.maximumWidth: Layout.fillWidth ? Number.POSITIVE_INFINITY : (tk.cal ? menu.cellWidth : tk.label ? 64 : implicitWidth)
                                    Layout.preferredHeight: 20
                                    sourceComponent: tk.kind === "button" ? buttonToken : tk.kind === "input" ? inputToken : tk.kind === "spacer" ? spacerToken : spanToken
                                }
                            }
                            // Without anything stretchable the layout would spread
                            // leftover width between tokens; keep them packed left.
                            Item {
                                visible: !rowItem.row.t.some(t => t.kind === "spacer" || t.kind === "input" || t.fill)
                                Layout.fillWidth: true
                                Layout.preferredHeight: 20
                            }
                        }
                    }
                }
            }
        }
    }

    Component { id: spacerToken; Item { implicitWidth: 0; implicitHeight: 20 } }

    Component {
        id: spanToken
        Rectangle {
            readonly property var tk: parent ? parent.tk : ({})
            readonly property bool sel: parent ? parent.sel : false
            implicitWidth: tk.cal ? menu.cellWidth : label.implicitWidth
            implicitHeight: 20
            color: tk.cal === "t" ? menu.palette.accent : "transparent"
            Text {
                id: label
                anchors.fill: parent
                text: tk.text || ""
                textFormat: Text.PlainText
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: tk.cal ? Text.AlignHCenter : Text.AlignLeft
                elide: tk.fill ? Text.ElideRight : Text.ElideNone
                font.family: tk.mono ? Theme.fonts.mono : Theme.fonts.serif
                font.pixelSize: tk.mono ? 13 : 15
                font.italic: tk.cal === "h"
                font.features: ({ "tnum": 1 })
                color: sel || tk.cal === "t" ? menu.palette.background
                    : tk.cal === "m" ? menu.palette.faint
                    : tk.cal === "w" ? menu.palette.accent
                    : tk.cal === "h" || tk.cal === "s" ? menu.palette.muted
                    : menu.toneColor(tk.tone)
            }
        }
    }

    Component {
        id: buttonToken
        Item {
            id: button
            readonly property var tk: parent ? parent.tk : ({})
            readonly property bool sel: parent ? parent.sel : false
            readonly property bool enabled_: tk.enabled !== false
            function activate() { if (enabled_ && tk.act) tk.act(); }
            implicitWidth: label.implicitWidth + 4
            implicitHeight: 20
            activeFocusOnTab: enabled_
            Accessible.role: Accessible.Button
            Accessible.name: tk.text || ""
            Keys.onReturnPressed: activate()
            Keys.onEnterPressed: activate()
            Keys.onSpacePressed: activate()
            Rectangle {
                anchors.fill: parent
                color: button.sel ? (mouse.containsMouse ? Qt.rgba(0, 0, 0, 0.12) : "transparent")
                    : button.tk.on || button.tk.tone || (mouse.containsMouse && button.enabled_) ? menu.palette.hover : "transparent"
            }
            Text {
                id: label
                x: 2
                anchors.verticalCenter: parent.verticalCenter
                text: button.tk.text || ""
                textFormat: Text.PlainText
                font.family: Theme.fonts.serif
                font.pixelSize: 15
                font.features: ({ "tnum": 1 })
                color: button.sel ? menu.palette.background
                    : !button.enabled_ ? menu.palette.faint
                    : button.tk.tone ? menu.toneColor(button.tk.tone)
                    : button.tk.on ? menu.palette.focus : menu.palette.text
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: button.enabled_ ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: button.activate()
            }
            Rectangle {
                anchors.fill: parent
                visible: button.activeFocus
                color: "transparent"
                border.width: 2; border.color: menu.palette.focus
            }
        }
    }

    Component {
        id: inputToken
        Item {
            id: field
            readonly property var tk: parent ? parent.tk : ({})
            implicitWidth: 60
            implicitHeight: 20
            function load() { editor.text = menu.inputs[tk.key] || ""; }
            onTkChanged: load()
            Connections { target: menu; function onInputsReset() { field.load(); } }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; height: 18
                color: menu.palette.inputFill
                border.width: editor.activeFocus ? 2 : 1
                border.color: editor.activeFocus ? menu.palette.focus : menu.palette.line
                TextInput {
                    id: editor
                    anchors { fill: parent; leftMargin: 4; rightMargin: 4 }
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    activeFocusOnTab: true
                    echoMode: field.tk.password && !field.tk.reveal ? TextInput.Password : TextInput.Normal
                    passwordCharacter: "•"
                    font.family: Theme.fonts.serif
                    font.pixelSize: 15
                    color: menu.palette.inputText
                    selectionColor: menu.palette.accent
                    selectedTextColor: menu.palette.background
                    onTextEdited: menu.inputs[field.tk.key] = text
                    Keys.onReturnPressed: if (field.tk.submit) field.tk.submit()
                    Keys.onEnterPressed: if (field.tk.submit) field.tk.submit()
                    Component.onCompleted: { field.load(); if (field.tk.autofocus) forceActiveFocus(); }
                }
            }
        }
    }
}
