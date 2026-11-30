import QtQuick
import qs.config
import qs.services

// Audio devices (or whatever label() names) to choose from: one row each, the one in use in tint.
// Tab focuses a row (ring); Enter, Space or a click picks it.
Column {
    id: root
    property var nodes: []
    property var current
    property int glyph
    property color tint: Theme.accent
    property var label: node => Audio.deviceName(node)
    signal picked(var node)
    width: parent?.width ?? 0
    spacing: 8

    Label {
        visible: root.nodes.length === 0
        text: "No device"
        color: Theme.muted
        font.pixelSize: 13; font.weight: Font.Medium
    }
    Repeater {
        model: root.nodes
        Card {
            id: row
            required property var modelData
            readonly property bool active: modelData === root.current
            width: root.width; height: 52; offset: Theme.depth(3)
            fill: active ? Theme.chipFill(root.tint) : Theme.face
            line: active ? Theme.chipLine(root.tint) : Theme.line
            hovered: area.containsMouse
            pressed: area.pressed
            activeFocusOnTab: true
            Keys.onReturnPressed: root.picked(modelData)
            Keys.onEnterPressed: root.picked(modelData)
            Keys.onSpacePressed: root.picked(modelData)

            Label {
                id: icon
                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                width: 26
                horizontalAlignment: Text.AlignHCenter
                text: String.fromCodePoint(root.glyph)
                color: row.active ? Theme.chipText(root.tint) : Theme.text
                font.family: Theme.iconFont; font.pixelSize: 17
            }
            Column {
                anchors { left: icon.right; leftMargin: 12; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                Label {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.label(row.modelData)
                    color: row.active ? Theme.chipText(root.tint) : Theme.text
                    font.pixelSize: 13; font.weight: Font.Medium
                }
                Label {
                    text: row.active ? "Active" : "Available"
                    color: row.active ? Theme.chipText(root.tint) : Theme.muted
                    font.pixelSize: 11; font.weight: Font.Medium
                }
            }
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: root.picked(row.modelData) }
        }
    }
}
