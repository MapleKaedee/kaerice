import QtQuick
import qs.config
import qs.services
import qs.components.base

// Distro logo. Click opens the control center.
Card {
    id: root
    width: Theme.bar(40) + offset; height: Theme.bar(38); offset: Theme.bar(Theme.shadow)
    radius: Theme.pill(height - offset)
    fill: Theme.chipFill(Theme.accent)
    line: Theme.chipLine(Theme.accent)
    hovered: area.containsMouse
    pressed: area.pressed

    Label {
        anchors.centerIn: parent
        text: String.fromCodePoint(SystemInfo.logo)
        color: Theme.chipText(Theme.accent)
        font.family: Theme.iconFont; font.pixelSize: Theme.bar(19)
    }

    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: Ui.controlCenter = !Ui.controlCenter }
}
