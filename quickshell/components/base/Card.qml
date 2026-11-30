import QtQuick
import qs.config

// Face with a border, plus a hard shadow to the bottom-right while theme.shadow is above 0.
// Children are placed inside the face. A clickable card binds hovered and pressed to its MouseArea.
Item {
    id: root
    property color fill: Theme.face
    property color line: Theme.line
    property int offset: Theme.shadow
    property int radius: Theme.radius
    property bool hovered: false
    property bool pressed: false
    // only Tab-focusable cards: a panel that holds the focus for its keys (SettingsPanel) gets no ring
    property bool focused: activeFocusOnTab && activeFocus
    default property alias content: face.data

    scale: pressed ? 0.95 : 1
    Behavior on scale { NumberAnimation { duration: Theme.snap; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

    Rectangle {
        x: root.offset; y: root.offset
        width: root.width - root.offset
        height: root.height - root.offset
        radius: root.radius
        color: root.line
    }
    Rectangle {
        id: face
        width: root.width - root.offset
        height: root.height - root.offset
        radius: root.radius
        color: root.pressed ? Theme.pressOf(root.fill) : root.hovered ? Theme.hoverOf(root.fill) : root.fill
        border.width: Theme.border
        border.color: root.line
        Behavior on color { ColorAnimation { duration: Theme.quick; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: Theme.quick; easing.type: Easing.OutCubic } }
    }
    Rectangle { // keyboard focus ring, outside the face so the control keeps its shape
        visible: root.focused
        anchors { fill: face; margins: -Theme.ring }
        radius: root.radius + Theme.ring
        color: "transparent"
        border.width: Theme.stroke(2)
        border.color: Theme.text
    }
}
