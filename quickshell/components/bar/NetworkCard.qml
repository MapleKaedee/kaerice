import QtQuick
import qs.config
import qs.services
import qs.components.base

// Network status; click opens the Wi-Fi menu.
TextCard {
    readonly property bool unavailable: Network.kind === "unavailable"
    text: Network.label
    // Nerd Font glyphs: ethernet port, wifi off, wifi
    icon: String.fromCodePoint(Network.kind === "eth" ? 0xf0200 : Network.online ? 0xf1eb : 0xf05aa)
    tint: Theme.network
    textColor: unavailable ? Theme.muted : Theme.chipText(tint)
    hovered: area.containsMouse
    pressed: area.pressed

    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: Ui.wifi = !Ui.wifi }
}
