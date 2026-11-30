import Quickshell
import Quickshell.Bluetooth
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import qs.config
import qs.services
import qs.components.base

// Control center (at the bar, opened from the distro card): profile + lock/power, brightness and volume
// sliders, network / Bluetooth / output / input tiles (the last two open a device list; their icons mute),
// quick toggles (Silent, Awake, app Dark mode), disk and window count.
Overlay {
    id: root
    name: "control-center"
    panel: panel
    visible: Ui.controlCenter
    onDismissed: Ui.controlCenter = false
    onVisibleChanged: if (!visible) openDevices = ""

    property string openDevices: "" // device list shown: "" | "output" | "input"
    readonly property int panelWidth: 440
    readonly property int gap: 10
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var btConnected: Bluetooth.devices.values.filter(d => d.connected)
    readonly property int windowCount: ToplevelManager.toplevels.values.length

    // close the panel, then run an action that opens something else
    function then(fn) { Ui.controlCenter = false; fn(); }

    component SquareButton: Card {
        id: sq
        property int glyph
        property bool danger: false
        signal clicked()
        width: 38 + offset; height: 38 + offset; offset: Theme.depth(3)
        radius: Theme.corner(10)
        fill: danger ? Theme.chipFill(Theme.danger) : Theme.face
        line: danger ? Theme.chipLine(Theme.danger) : Theme.line
        hovered: sqArea.containsMouse
        pressed: sqArea.pressed
        Label {
            anchors.centerIn: parent
            text: String.fromCodePoint(sq.glyph)
            color: sq.danger ? Theme.chipText(Theme.danger) : Theme.text
            font.family: Theme.iconFont; font.pixelSize: 18
        }
        MouseArea { id: sqArea; anchors.fill: parent; hoverEnabled: true; onClicked: sq.clicked() }
    }

    // icon box + title + subtitle; the icon box takes the tint while active, off while not, face on an info tile.
    // With iconButton the icon box clicks on its own.
    component Tile: Card {
        id: tile
        property int glyph
        property string title
        property string subtitle
        property bool active
        property color tint: Theme.accent
        property bool info: false
        readonly property bool lit: active && !info
        property bool iconButton: false
        signal clicked()
        signal iconClicked()
        width: (root.panelWidth - 28 - root.gap) / 2; height: 60; offset: Theme.depth(3)
        radius: Theme.corner(10)
        hovered: tileArea.containsMouse
        pressed: tileArea.pressed
        MouseArea { id: tileArea; anchors.fill: parent; hoverEnabled: true; onClicked: tile.clicked() } // first: below the icon's
        Row {
            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 12
            Rectangle {
                width: 36; height: 36
                radius: Theme.corner(10)
                color: tile.info ? Theme.face : tile.lit ? Theme.chipFill(tile.tint) : Theme.off
                border.width: Theme.stroke(2); border.color: tile.lit ? Theme.chipLine(tile.tint) : Theme.line
                Label {
                    anchors.centerIn: parent
                    text: String.fromCodePoint(tile.glyph)
                    color: tile.lit ? Theme.chipText(tile.tint) : !tile.info && Theme.dark ? Theme.muted : Theme.text
                    font.family: Theme.iconFont; font.pixelSize: 17
                }
                MouseArea { anchors.fill: parent; enabled: tile.iconButton; onClicked: tile.iconClicked() }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    width: tile.width - tile.offset - 70
                    elide: Text.ElideRight
                    text: tile.title
                    color: Theme.text
                    font.pixelSize: 13; font.weight: Font.Medium
                }
                Label {
                    width: tile.width - tile.offset - 70
                    elide: Text.ElideRight
                    text: tile.subtitle
                    color: Theme.muted
                    font.pixelSize: 12; font.weight: Font.Medium
                }
            }
        }
    }

    // icon over a short label: accent while on, off while off; an action (no state) stays face, so it never looks off
    component Toggle: Card {
        id: tog
        property int glyph
        property string label
        property bool active
        property bool action: false
        readonly property color fg: active ? Theme.chipText(Theme.accent) : !action && Theme.dark ? Theme.muted : Theme.text
        signal clicked()
        width: (root.panelWidth - 28 - 4 * root.gap) / 5; height: 64; offset: Theme.depth(3)
        radius: Theme.corner(10)
        fill: action ? Theme.face : active ? Theme.chipFill(Theme.accent) : Theme.off
        line: active ? Theme.chipLine(Theme.accent) : Theme.line
        hovered: togArea.containsMouse
        pressed: togArea.pressed
        Column {
            anchors.centerIn: parent
            spacing: 4
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: String.fromCodePoint(tog.glyph)
                color: tog.fg
                font.family: Theme.iconFont; font.pixelSize: 18
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tog.label
                color: tog.fg
                font.pixelSize: 11; font.weight: Font.Medium
            }
        }
        MouseArea { id: togArea; anchors.fill: parent; hoverEnabled: true; onClicked: tog.clicked() }
    }

    // slider row: glyph (clickable), bar, percent
    component LevelRow: Row {
        id: lvl
        property int glyph
        property real value
        property string valueText
        property alias step: slider.step
        property alias tint: slider.tint
        signal moved(real v)
        signal iconClicked()
        width: root.panelWidth - 28
        spacing: 12
        Label {
            anchors.verticalCenter: parent.verticalCenter
            width: 24
            text: String.fromCodePoint(lvl.glyph)
            color: Theme.text
            font.family: Theme.iconFont; font.pixelSize: 18
            MouseArea { anchors.fill: parent; onClicked: lvl.iconClicked() }
        }
        LevelSlider {
            id: slider
            anchors.verticalCenter: parent.verticalCenter
            width: lvl.width - 24 - 52 - 2 * lvl.spacing
            value: lvl.value
            onMoved: v => lvl.moved(v)
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            width: 52
            horizontalAlignment: Text.AlignRight
            text: lvl.valueText
            color: Theme.text
            font.pixelSize: 14; font.weight: Font.Medium
        }
    }

    Card {
        id: panel
        x: BarLayout.panelX("control", width, parent.width)
        y: BarLayout.panelY(height, parent.height)
        width: root.panelWidth + offset
        height: col.implicitHeight + 28 + offset
        offset: Theme.depth(6)
        fill: Theme.panel
        radius: Theme.corner(16)

        MouseArea { anchors.fill: parent } // swallow clicks inside the panel

        Column {
            id: col
            x: 14; y: 14
            width: root.panelWidth - 28
            spacing: root.gap

            // profile, lock, power
            Item {
                width: parent.width; height: 52
                Avatar { id: avatar; width: 52; height: 52; radius: Theme.corner(12) }
                Column {
                    anchors { left: avatar.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 3
                    Label {
                        text: Account.name
                        color: Theme.text
                        font.pixelSize: 16; font.weight: Font.Medium
                    }
                    Label {
                        text: (Compositor.label || Quickshell.env("XDG_CURRENT_DESKTOP") || "") +(SysStats.uptime ? "  ·  " + SysStats.uptimeText : "")
                        color: Theme.muted
                        font.pixelSize: 12; font.weight: Font.Medium
                    }
                }
                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    SquareButton { glyph: 0xf013; onClicked: root.then(() => Ui.settings = true) } // gear
                    SquareButton { glyph: 0xf023; onClicked: root.then(() => Lock.lock()) }        // lock
                    SquareButton { glyph: 0xf011; danger: true; onClicked: root.then(() => Ui.power = true) } // power
                }
            }

            LevelRow {
                glyph: 0xf185 // sun
                tint: Theme.brightness
                value: Math.max(0, Brightness.percent) / 100
                valueText: Brightness.percent < 0 ? "--" : Brightness.percent + "%"
                onMoved: v => Brightness.set(v * 100)
            }
            LevelRow {
                glyph: Audio.muted ? 0xf026 : 0xf028
                value: Audio.volume
                valueText: Audio.muted ? "MUTE" : Audio.percent + "%"
                step: Audio.stepSize
                tint: Theme.audio
                onMoved: v => Audio.setVolume(v)
            }

            // volume mixer: one row per app that plays audio; click the icon to mute it
            Column {
                visible: Audio.apps.length > 0
                width: parent.width
                spacing: 8
                Repeater {
                    model: Audio.apps
                    Row {
                        id: app
                        required property var modelData
                        readonly property var audio: modelData.nodes[0]?.audio ?? null
                        readonly property bool muted: audio?.muted ?? false
                        width: parent.width
                        spacing: 12
                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 24
                            opacity: app.muted ? 0.35 : 1
                            source: Quickshell.iconPath(DesktopEntries.heuristicLookup(app.modelData.id)?.icon ?? "", true)
                                || Quickshell.iconPath("application-x-executable")
                            MouseArea { anchors.fill: parent; onClicked: Audio.toggleAppMute(app.modelData) }
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 84
                            elide: Text.ElideRight
                            text: app.modelData.name
                            color: Theme.text
                            font.pixelSize: 13; font.weight: Font.Medium
                        }
                        LevelSlider {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 24 - 84 - 52 - 3 * parent.spacing
                            height: 18
                            tint: Theme.audio
                            value: app.audio?.volume ?? 0
                            step: Audio.stepSize
                            onMoved: v => Audio.setAppVolume(app.modelData, v)
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 52
                            horizontalAlignment: Text.AlignRight
                            text: app.muted ? "MUTE" : Math.round((app.audio?.volume ?? 0) * 100) + "%"
                            color: Theme.text
                            font.pixelSize: 13; font.weight: Font.Medium
                        }
                    }
                }
            }

            Grid {
                columns: 2
                spacing: root.gap
                Tile {
                    // ethernet port / wifi off / wifi
                    glyph: Network.kind === "eth" ? 0xf0200 : Network.online ? 0xf1eb : 0xf05aa
                    title: Network.kind === "eth" ? "Ethernet" : "Wi-Fi"
                    subtitle: Network.kind === "eth" ? "Connected" : Network.kind === "offline" ? "Offline" : Network.kind === "unavailable" ? "Unavailable" : Network.label
                    active: Network.online
                    tint: Theme.network
                    onClicked: root.then(() => Ui.wifi = true)
                }
                Tile {
                    glyph: 0xf293 // bluetooth
                    title: "Bluetooth"
                    subtitle: !root.adapter ? "No adapter" : !root.adapter.enabled ? "Off"
                        : root.btConnected.length ? root.btConnected.map(d => d.name).join(", ") : "On"
                    active: root.adapter?.enabled ?? false
                    tint: Theme.bluetooth
                    onClicked: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
                }
                Tile {
                    glyph: Audio.muted ? 0xf026 : 0xf028
                    title: Audio.shortName(Audio.sink) || "No output"
                    subtitle: Audio.muted ? "Muted" : Audio.percent + "%"
                    active: !Audio.muted
                    tint: Theme.audio
                    iconButton: true
                    onIconClicked: Audio.toggleMute()
                    onClicked: root.openDevices = root.openDevices === "output" ? "" : "output"
                }
                Tile {
                    glyph: Audio.micMuted ? 0xf131 : 0xf130
                    title: Audio.shortName(Audio.source) || "No input"
                    subtitle: Audio.micMuted ? "Muted" : Audio.micPercent + "%"
                    active: !Audio.micMuted
                    tint: Theme.audio
                    iconButton: true
                    onIconClicked: Audio.toggleMicMute()
                    onClicked: root.openDevices = root.openDevices === "input" ? "" : "input"
                }
            }

            // level and device list of the opened tile
            Card {
                id: devices
                readonly property bool output: root.openDevices === "output"
                visible: root.openDevices !== ""
                width: parent.width; height: devicesCol.implicitHeight + 24 + offset; offset: Theme.depth(3)
                Column {
                    id: devicesCol
                    x: 14; y: 12
                    width: parent.width - 28
                    spacing: 12
                    Item {
                        width: parent.width; height: 22
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: devices.output ? "Output" : "Input"
                            color: Theme.text
                            font.pixelSize: 15; font.weight: Font.Medium
                        }
                        IconButton {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            text: String.fromCodePoint(0xf00d) // xmark
                            onClicked: root.openDevices = ""
                        }
                    }
                    LevelRow {
                        width: parent.width
                        glyph: devices.output ? (Audio.muted ? 0xf026 : 0xf028) : (Audio.micMuted ? 0xf131 : 0xf130)
                        value: devices.output ? Audio.volume : Audio.micVolume
                        valueText: (devices.output ? Audio.muted : Audio.micMuted) ? "MUTE" : (devices.output ? Audio.percent : Audio.micPercent) + "%"
                        step: Audio.stepSize
                        tint: Theme.audio
                        onIconClicked: devices.output ? Audio.toggleMute() : Audio.toggleMicMute()
                        onMoved: v => devices.output ? Audio.setVolume(v) : Audio.setMicVolume(v)
                    }
                    Flickable { // up to four devices, then it scrolls
                        width: parent.width; height: Math.min(contentHeight, 4 * 60 - 8)
                        contentHeight: deviceList.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true
                        DeviceList {
                            id: deviceList
                            nodes: devices.output ? Audio.sinks : Audio.sources
                            current: devices.output ? Audio.sink : Audio.source
                            glyph: devices.output ? 0xf028 : 0xf130
                            tint: Theme.audio
                            onPicked: node => devices.output ? Audio.useSink(node) : Audio.useSource(node)
                        }
                    }
                }
            }

            Row {
                spacing: root.gap
                Toggle { glyph: 0xf1f6; label: "Silent"; active: Notifs.dnd; onClicked: Notifs.dnd = !Notifs.dnd }
                Toggle { glyph: 0xf0f4; label: "Awake"; active: Idle.keepAwake; onClicked: Idle.keepAwake = !Idle.keepAwake }
                // apps only (GTK color-scheme); the shell keeps its theme
                Toggle { glyph: 0xf186; label: "Dark"; active: AppTheme.dark; onClicked: AppTheme.setDark(!AppTheme.dark) }
                Toggle {
                    glyph: 0xf030; label: "Capture"; action: true
                    onClicked: root.then(() => Screenshot.take("region"))
                }
                Toggle { glyph: 0xf03e; label: "Wallpaper"; action: true; onClicked: root.then(() => Ui.wallpaperPicker = true) }
            }

            Grid {
                columns: 2
                spacing: root.gap
                Tile {
                    glyph: 0xf0a0 // hard drive
                    info: true
                    hovered: false; pressed: false // nothing to click
                    title: "/"
                    subtitle: SysStats.diskTotalGb
                        ? SysStats.diskUsedGb.toFixed(0) + " / " + SysStats.diskTotalGb.toFixed(0) + " GB (" + Math.round(SysStats.disk * 100) + "%)"
                        : "--"
                }
                Tile {
                    glyph: 0xf2d2 // window-restore
                    info: true
                    title: root.windowCount + (root.windowCount === 1 ? " window" : " windows")
                    subtitle: "Overview"
                    onClicked: root.then(() => Switcher.toggleOverview())
                }
            }
        }
    }
}
