import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.config

// Full-screen overlay layer with exclusive keyboard focus.
// Clicking the backdrop or pressing Esc emits dismissed(). When it opens, focusItem gets keyboard focus
// and panel scales and fades in (Mango does not animate kaerice-* layers). It closes at once.
PanelWindow {
    id: root
    property string name: "overlay"   // layer namespace: kaerice-<name>
    property Item focusItem: keys
    property Item panel: null
    signal dismissed()

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "kaerice-" + name

    onVisibleChanged: if (visible) { focusItem.forceActiveFocus(); if (panel) appear.restart(); }

    ParallelAnimation {
        id: appear
        NumberAnimation { target: root.panel; property: "scale"; from: 0.96; to: 1; duration: Theme.appear; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        NumberAnimation { target: root.panel; property: "opacity"; from: 0; to: 1; duration: Theme.appear; easing.type: Easing.OutCubic }
    }

    MouseArea { anchors.fill: parent; onClicked: root.dismissed() }

    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: root.dismissed()
    }
}
