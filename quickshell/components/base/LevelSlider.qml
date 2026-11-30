import QtQuick
import qs.config

// Draggable level: a pill track, a tint fill and a knob. value (0..1) in; moved(v) out on click, drag and scroll.
Item {
    id: root
    property real value: 0
    property real step: 0.05 // per scroll
    property color tint: Theme.accent
    readonly property real level: Math.min(1, Math.max(0, value))
    signal moved(real v)

    height: 22

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: 12
        radius: Theme.pill(height)
        color: Theme.off
        border.width: Theme.border; border.color: Theme.line

        Rectangle {
            x: Theme.border; y: Theme.border
            height: parent.height - 2 * Theme.border
            width: Math.max(0, (parent.width - 2 * Theme.border) * root.level)
            radius: Math.max(0, parent.radius - Theme.border)
            color: root.tint
        }
    }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(18, root.height); height: width
        x: Math.max(0, Math.min(root.width - width, root.width * root.level - width / 2))
        radius: Theme.pill(height)
        color: Theme.face
        border.width: Theme.border; border.color: Theme.line
    }

    MouseArea {
        anchors.fill: parent
        function pick(mx) { root.moved(Math.max(0, Math.min(1, (mx - Theme.border) / (width - 2 * Theme.border)))); }
        onPressed: mouse => pick(mouse.x)
        onPositionChanged: mouse => { if (pressed) pick(mouse.x); }
        onWheel: wheel => root.moved(Math.max(0, Math.min(1, root.value + (wheel.angleDelta.y > 0 ? root.step : -root.step))))
    }
}
