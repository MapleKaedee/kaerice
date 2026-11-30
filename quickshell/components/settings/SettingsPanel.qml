import Quickshell
import QtQuick
import qs.config
import qs.services
import qs.components.base

// Settings: menu on the left, page on the right. No scrim and never over the bar, so changes show at once.
// Keys: Up/Down switch pages, Tab reaches the controls, Left/Right change the focused one, Esc closes. Add a page: one line in `pages` + a Component.
Overlay {
    id: root
    name: "settings"
    panel: panel
    exclusionMode: ExclusionMode.Normal // leaves the bar's space free
    visible: Ui.settings
    focusItem: panel
    onDismissed: Ui.settings = false
    onVisibleChanged: if (visible) { Account.refresh(); SystemInfo.refresh(); }

    property int current: 0
    // icon: Nerd Font paint-brush f1fc, window-maximize f2d0, desktop f108, music f001, power f011, bell f0f3, th f00a, user f007, circle-info f05a
    readonly property var pages: [
        { title: "Theme", icon: 0xf1fc, page: theme },
        { title: "Bar", icon: 0xf2d0, page: bar },
        { title: "Display", icon: 0xf108, page: display },
        { title: "Sound & media", icon: 0xf001, page: sound },
        { title: "Power", icon: 0xf011, page: power },
        { title: "Notifications", icon: 0xf0f3, page: notifications },
        { title: "Applications", icon: 0xf00a, page: applications },
        { title: "Users & accounts", icon: 0xf007, page: users },
        { title: "About", icon: 0xf05a, page: about }
    ]
    Component { id: theme; ThemePage {} }
    Component { id: bar; BarPage {} }
    Component { id: display; DisplayPage {} }
    Component { id: sound; SoundPage {} }
    Component { id: power; PowerPage {} }
    Component { id: notifications; NotificationsPage {} }
    Component { id: applications; ApplicationsPage {} }
    Component { id: users; UsersPage {} }
    Component { id: about; AboutPage {} }

    function move(delta) { current = (current + delta + pages.length) % pages.length; }

    Card {
        id: panel
        // on the panel itself, so keys a focused text field does not use still arrive here
        Keys.onEscapePressed: root.dismissed()
        Keys.onUpPressed: root.move(-1)
        Keys.onDownPressed: root.move(1)
        anchors.centerIn: parent
        width: Math.min(860, parent.width - 60)
        height: Math.min(560, parent.height - 60)
        offset: Theme.depth(8)
        fill: Theme.panel
        radius: Theme.corner(16)

        MouseArea { anchors.fill: parent } // swallow clicks inside the panel

        // menu
        Column {
            id: nav
            x: 14; y: 14
            width: 210
            spacing: 6

            Label {
                height: 44
                leftPadding: 10
                verticalAlignment: Text.AlignVCenter
                text: "Settings"
                color: Theme.text
                font.pixelSize: 22; font.weight: Font.Medium
            }

            Repeater {
                model: root.pages
                Rectangle {
                    id: item
                    required property var modelData
                    required property int index
                    readonly property bool selected: root.current === index
                    width: nav.width; height: 42
                    radius: Theme.corner(8)
                    color: selected ? Theme.chipFill(Theme.selection) : area.containsMouse ? Theme.face : "transparent" // face: hover on a panel
                    border.width: selected ? Theme.border : 0
                    border.color: Theme.chipLine(Theme.selection)
                    Row {
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 12
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 20
                            horizontalAlignment: Text.AlignHCenter
                            text: String.fromCodePoint(item.modelData.icon)
                            color: item.selected ? Theme.chipText(Theme.selection) : Theme.text
                            font.family: Theme.iconFont; font.pixelSize: 16
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: item.modelData.title
                            color: item.selected ? Theme.chipText(Theme.selection) : Theme.text
                            font.pixelSize: 14; font.weight: Font.Medium
                        }
                    }
                    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: { root.current = item.index; panel.forceActiveFocus(); } }
                }
            }
        }

        Rectangle { // divider
            anchors { left: nav.right; leftMargin: 14; top: parent.top; bottom: parent.bottom }
            width: Theme.border
            color: Theme.line
        }

        // page
        Item {
            anchors { left: nav.right; leftMargin: 14 + Theme.border; right: parent.right; top: parent.top; bottom: parent.bottom }

            Label {
                id: title
                x: 22; y: 14
                height: 44
                verticalAlignment: Text.AlignVCenter
                text: root.pages[root.current].title
                color: Theme.text
                font.pixelSize: 22; font.weight: Font.Medium
            }
            IconButton {
                anchors { right: parent.right; rightMargin: 24; verticalCenter: title.verticalCenter }
                text: String.fromCodePoint(0xf00d) // xmark
                font.pixelSize: 18
                onClicked: root.dismissed()
            }

            Flickable { // reaches past the page by Theme.ring, so it does not clip a focus ring at the edge
                id: flick
                anchors {
                    left: parent.left; leftMargin: 22 - Theme.ring; right: parent.right; rightMargin: 22 - Theme.ring
                    top: title.bottom; topMargin: 10 - Theme.ring; bottom: parent.bottom; bottomMargin: 16 - Theme.ring
                }
                contentHeight: page.implicitHeight + 2 * Theme.ring
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                // scroll a control reached with Tab into view
                readonly property Item focused: Window.activeFocusItem
                onFocusedChanged: {
                    let p = focused;
                    while (p && p !== page) p = p.parent;
                    if (!p) return;
                    const top = focused.mapToItem(contentItem, 0, 0).y - 8, bottom = top + focused.height + 16;
                    contentY = Math.max(0, Math.min(top, Math.max(contentY, bottom - height)));
                }
                Loader {
                    id: page
                    x: Theme.ring; y: Theme.ring
                    width: flick.width - 2 * Theme.ring
                    active: root.visible
                    sourceComponent: root.pages[root.current].page
                }
            }
        }
    }
}
