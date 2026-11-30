import Quickshell.WindowManager
import QtQuick
import qs.config
import qs.components.base

// Workspaces (Mango: tags) in one accent pill. The active one stands out from the pill: face in light, filled in dark.
Card {
    id: root
    width: row.width + 2 * Theme.bar(8) + offset
    height: Theme.bar(38); offset: Theme.bar(Theme.shadow)
    radius: Theme.pill(height - offset)
    fill: Theme.chipFill(Theme.accent)
    line: Theme.chipLine(Theme.accent)

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.bar(4)

        Repeater {
            // Mango lists all 9 tags, empty ones without shouldDisplay; named workspaces sort before numbers.
            model: WindowManager.windowsets
                .filter(w => w.shouldDisplay)
                .sort((a, b) => (parseInt(a.name) || 0) - (parseInt(b.name) || 0))

            Rectangle {
                id: item
                required property Windowset modelData
                width: Math.max(Theme.bar(22), name.implicitWidth + Theme.bar(10)); height: Theme.bar(22)
                radius: Theme.corner(8)
                color: modelData.active ? (Theme.dark ? Theme.accent : Theme.face) : area.containsMouse ? Theme.off : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.quick; easing.type: Easing.OutCubic } }
                border.width: modelData.active && !Theme.dark ? Theme.stroke(2) : 0; border.color: Theme.line
                Label {
                    id: name
                    anchors.centerIn: parent
                    text: item.modelData.name
                    color: item.modelData.active ? (Theme.dark ? Theme.accentText : Theme.text) : Theme.chipText(Theme.accent)
                    font.pixelSize: Theme.bar(12); font.weight: Font.Medium
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: item.modelData.activate() }
            }
        }
    }
}
