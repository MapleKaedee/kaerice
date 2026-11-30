import QtQuick
import qs.config

// Face with a border, plus a hard shadow to the bottom-right while theme.shadow is above 0.
// Children are placed inside the face.
Item {
    id: root
    property color fill: Theme.face
    property color line: Theme.line
    property int offset: Theme.shadow
    property int radius: Theme.radius
    default property alias content: face.data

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
        color: root.fill
        border.width: Theme.border
        border.color: root.line
    }
}
