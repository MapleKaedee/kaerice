import QtQuick
import qs.config

// Small button card: Nerd Font glyph + label. hot = tint (armed or primary; red for a destructive one); muted while disabled.
// Tab focuses it (accent border), Enter or Space presses it.
Card {
    id: root
    property int glyph
    property string label
    property bool hot: false
    property color tint: Theme.accent
    signal clicked()
    width: row.implicitWidth + 24 + offset; height: 38; offset: Theme.depth(3)
    fill: hot ? Theme.chipFill(tint) : Theme.face
    line: activeFocus ? Theme.accent : hot ? Theme.chipLine(tint) : Theme.line
    opacity: enabled ? 1 : 0.4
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
            color: root.hot ? Theme.chipText(root.tint) : Theme.text
            font.family: Theme.iconFont; font.pixelSize: 15
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.hot ? Theme.chipText(root.tint) : Theme.text
            font.pixelSize: 13; font.weight: Font.Medium
        }
    }
    MouseArea { anchors.fill: parent; onClicked: root.clicked() }
}
