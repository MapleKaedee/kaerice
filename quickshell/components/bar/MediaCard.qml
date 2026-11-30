import QtQuick
import qs.config
import qs.services
import qs.components.base

// Active MPRIS track: prev / play-pause / next + "Title - Artist"; "No media playing" otherwise.
// Click the card (outside the buttons) to open the dashboard.
Card {
    id: root
    width: row.implicitWidth + Theme.bar(28) + offset
    height: Theme.bar(38); offset: Theme.bar(Theme.shadow)
    radius: Theme.pill(height - offset)
    readonly property color tint: Theme.apricot
    fill: Theme.chipFill(tint)
    line: Theme.chipLine(tint)
    property int maxTextWidth: 260 // title width limit, set by the bar to fit the free space
    hovered: area.containsMouse
    pressed: area.pressed

    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: Ui.dashboard = !Ui.dashboard }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.bar(12)

        Label { // Nerd Font music, shown instead of the controls when nothing plays
            anchors.verticalCenter: parent.verticalCenter
            visible: !Media.active
            text: String.fromCodePoint(0xf001)
            color: Theme.chipText(root.tint)
            font.family: Theme.iconFont; font.pixelSize: Theme.bar(15)
        }
        // Nerd Font: backward-step f048, play f04b, pause f04c, forward-step f051
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: Media.active
            font.pixelSize: Theme.bar(15)
            baseColor: Theme.chipText(root.tint)
            text: String.fromCodePoint(0xf048)
            enabled: Media.player?.canGoPrevious ?? false
            onClicked: Media.previous()
        }
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: Media.active
            font.pixelSize: Theme.bar(15)
            baseColor: Theme.chipText(root.tint)
            text: String.fromCodePoint(Media.playing ? 0xf04c : 0xf04b)
            enabled: Media.player?.canTogglePlaying ?? false
            onClicked: Media.togglePlaying()
        }
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: Media.active
            font.pixelSize: Theme.bar(15)
            baseColor: Theme.chipText(root.tint)
            text: String.fromCodePoint(0xf051)
            enabled: Media.player?.canGoNext ?? false
            onClicked: Media.next()
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.maxTextWidth)
            elide: Text.ElideRight
            text: !Media.active ? "No media playing" : Media.artist ? Media.title + " - " + Media.artist : Media.title
            color: Media.playing ? Theme.chipText(root.tint) : Theme.muted
            font.pixelSize: Theme.bar(14); font.weight: Font.Medium
        }
    }
}
