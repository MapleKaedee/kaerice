import Quickshell
import QtQuick
import qs.config
import qs.services
import qs.components.base

// Dashboard (center): profile, clock, media | system usage, calendar. Esc or backdrop closes.
Overlay {
    id: root
    name: "dashboard"
    panel: columns
    color: Theme.scrimLight
    visible: Ui.dashboard
    onDismissed: Ui.dashboard = false
    onVisibleChanged: if (visible) cal.reset()

    readonly property int colWidth: 400

    SystemClock { id: clock; precision: SystemClock.Minutes }

    MouseArea { anchors.fill: columns } // swallow clicks on and between the cards

    Row {
        id: columns
        anchors.centerIn: parent
        spacing: 20

        Column {
            spacing: 20

            // profile
            Card {
                width: root.colWidth; height: 104
                Row {
                    anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 16

                    Avatar { width: 68; height: 68 }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Label {
                            text: Account.name
                            color: Theme.text
                            font.pixelSize: 20; font.weight: Font.Medium
                        }
                        Label {
                            text: SysStats.host + (SysStats.uptime ? "  ·  " + SysStats.uptimeText : "")
                            color: Theme.muted
                            font.pixelSize: 13; font.weight: Font.Medium
                        }
                    }
                }
            }

            // clock
            Card {
                width: root.colWidth; height: 130
                fill: Theme.chipFill(Theme.time)
                line: Theme.chipLine(Theme.time)
                Column {
                    anchors.centerIn: parent
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(clock.date, "HH:mm")
                        color: Theme.chipText(Theme.time)
                        font.pixelSize: 60; font.weight: Font.Medium
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy")
                        color: Theme.chipText(Theme.time)
                        font.pixelSize: 15; font.weight: Font.Medium
                    }
                }
            }

            MediaPanel { width: root.colWidth; height: 150 }
        }

        Column {
            spacing: 20

            // system usage
            Card {
                width: root.colWidth
                height: stats.implicitHeight + 32 + offset
                Column {
                    id: stats
                    x: 16; y: 16
                    width: parent.width - 32
                    spacing: 12
                    Label {
                        text: "System"
                        color: Theme.text
                        font.pixelSize: 18; font.weight: Font.Medium
                    }
                    // Nerd Font: microchip f2db, memory efc5, hard-drive f0a0
                    StatBar { width: parent.width; label: "CPU"; glyph: 0xf2db; tint: Theme.red; value: SysStats.cpu }
                    StatBar {
                        width: parent.width; label: "RAM"; glyph: 0xefc5; tint: Theme.aqua; value: SysStats.mem
                        detail: SysStats.mem < 0 ? "--" : SysStats.memUsedGb.toFixed(1) + " / " + SysStats.memTotalGb.toFixed(0) + " GB"
                    }
                    StatBar { width: parent.width; label: "Disk"; glyph: 0xf0a0; tint: Theme.periwinkle; value: SysStats.disk }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Ui.dashboard = false;
                        Ui.taskManager = true;
                    }
                }
            }

            // calendar
            Card {
                width: root.colWidth
                height: cal.implicitHeight + 28 + offset
                MonthCalendar {
                    id: cal
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 14
                }
            }
        }
    }
}
