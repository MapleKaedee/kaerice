import Quickshell
import QtQuick
import qs.config
import qs.services
import qs.components.base

// Task manager window: Processes and Performance tabs, data from kaericed every 2 s while open.
FloatingWindow {
    id: root
    title: "Task Manager"
    implicitWidth: 960; implicitHeight: 640
    minimumSize: Qt.size(720, 480)
    color: Theme.panel
    onClosed: Ui.taskManager = false // closed by the compositor, not by the key

    property int tab: 0

    Shortcut { sequences: ["Ctrl+Tab", "Ctrl+Shift+Tab"]; onActivated: root.tab = 1 - root.tab }

    Row {
        id: tabs
        x: 16; y: 16
        spacing: 12
        Repeater {
            model: [{ glyph: 0xf03a, label: "Processes" }, { glyph: 0xf201, label: "Performance" }]
            TextButton {
                required property var modelData
                required property int index
                glyph: modelData.glyph
                label: modelData.label
                hot: root.tab === index
                onClicked: root.tab = index
            }
        }
    }

    Item {
        id: page
        anchors { left: parent.left; right: parent.right; top: tabs.bottom; bottom: parent.bottom; margins: 16 }
        visible: !TaskManager.unavailable

        // both stay loaded: a tab switch keeps the search, sort and selection
        ProcessesView { anchors.fill: parent; visible: root.tab === 0 }
        PerformanceView { anchors.fill: parent; visible: root.tab === 1 }
    }

    Label {
        anchors.centerIn: parent
        visible: TaskManager.unavailable
        text: "kaericed is not running"
        color: Theme.muted
        font.pixelSize: 16; font.weight: Font.Medium
    }
}
