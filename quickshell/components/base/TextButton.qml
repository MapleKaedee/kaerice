import QtQuick
import qs.config

// Small button card: Nerd Font glyph + label. hot = tint (armed or primary; red for a destructive one); off and muted while disabled.
// Tab focuses it (ring), Enter or Space presses it.
Card {
    id: root
    property int glyph
    property string label
    property bool hot: false
    property color tint: Theme.accent
    signal clicked()
    width: row.implicitWidth + 24 + offset; height: 38; offset: Theme.depth(3)
    readonly property color fg: !enabled ? Theme.muted : hot ? Theme.chipText(tint) : Theme.text
    fill: !enabled ? Theme.off : hot ? Theme.chipFill(tint) : Theme.face
    line: enabled && hot ? Theme.chipLine(tint) : Theme.line
    hovered: area.containsMouse
    pressed: area.pressed
    activeFocusOnTab: true
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: String.fromCodePoint(root.glyph)
            color: root.fg
            font.family: Theme.iconFont; font.pixelSize: 15
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.fg
            font.pixelSize: 13; font.weight: Font.Medium
        }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: root.clicked() }
}
