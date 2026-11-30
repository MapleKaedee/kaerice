import Quickshell
import QtQuick
import qs.config
import qs.services
import qs.components.base

// Lock screen content: wallpaper under a scrim, clock card, password card, error card.
Item {
    anchors.fill: parent

    Image {
        anchors.fill: parent
        source: Wallpaper.source ? "file://" + Wallpaper.source : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(width, height)
    }
    Rectangle { anchors.fill: parent; color: Theme.scrim }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    Column {
        anchors.centerIn: parent
        spacing: 24

        Card {
            width: 380; height: 160
            offset: Theme.depth(8)
            fill: Theme.chipFill(Theme.time)
            line: Theme.chipLine(Theme.time)
            Column {
                anchors.centerIn: parent
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                    color: Theme.chipText(Theme.time)
                    font.pixelSize: 72; font.weight: Font.Medium
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy")
                    color: Theme.chipText(Theme.time)
                    font.pixelSize: 16; font.weight: Font.Medium
                }
            }
        }

        Card {
            width: 380; height: 62
            offset: Theme.depth(6)
            Row {
                anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
                spacing: 14
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: String.fromCodePoint(0xf023) // Nerd Font lock
                    color: Theme.text
                    font.family: Theme.iconFont; font.pixelSize: 20
                }
                TextInput {
                    id: input
                    font.family: Theme.font
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 40
                    echoMode: TextInput.Password
                    passwordCharacter: "•"
                    enabled: !Lock.busy
                    focus: true
                    color: Theme.text
                    font.pixelSize: 18; font.weight: Font.Medium
                    Component.onCompleted: forceActiveFocus()
                    onAccepted: { Lock.unlock(text); text = ""; }
                    Keys.onEscapePressed: text = ""

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: input.text === ""
                        text: Lock.busy ? "Checking..." : "Password"
                        color: Theme.muted
                        font: input.font
                    }
                }
            }
        }

        Card {
            visible: Lock.error !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(errText.implicitWidth + 32, 380) + offset
            height: errText.height + 20 + offset
            fill: Theme.chipFill(Theme.danger)
            line: Theme.chipLine(Theme.danger)
            Label {
                id: errText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, 380 - 32)
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                text: Lock.error
                color: Theme.chipText(Theme.danger)
                font.pixelSize: 14; font.weight: Font.Medium
            }
        }
    }
}
