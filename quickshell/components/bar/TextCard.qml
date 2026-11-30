import QtQuick
import qs.config
import qs.components.base

// Bar card with an optional Nerd Font icon and one label, in its tint; width follows the content.
Card {
    id: root
    property alias text: label.text
    property string icon: ""
    property color tint: Theme.accent
    property color textColor: Theme.chipText(tint)
    property int maxTextWidth: 0 // 0 = no limit; longer text is elided
    width: row.width + Theme.bar(28) + offset
    height: Theme.bar(38); offset: Theme.bar(Theme.shadow)
    radius: Theme.pill(height - offset)
    fill: Theme.chipFill(tint)
    line: Theme.chipLine(tint)

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.bar(8)

        Label {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            text: root.icon
            color: root.textColor
            font.family: Theme.iconFont
            font.pixelSize: Theme.bar(17)
        }
        Label {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            width: root.maxTextWidth > 0 ? Math.min(implicitWidth, root.maxTextWidth) : implicitWidth
            elide: Text.ElideRight
            color: root.textColor
            font.pixelSize: Theme.bar(14); font.weight: Font.Medium
        }
    }
}
