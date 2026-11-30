import QtQuick
import qs.config
import qs.services
import qs.components.base
import "../../services/TaskManagerState.js" as State

// Performance tab: a rail of devices with sparklines, the chosen one in detail. History starts when the window opens.
Item {
    id: root
    property string current: "cpu"

    readonly property var perf: TaskManager.perf
    readonly property var history: TaskManager.history
    readonly property var vendors: ({ amd: "AMD", nvidia: "NVIDIA", intel: "Intel" })

    function temp(t) { return t == null ? "—" : Math.round(t) + " °C"; }
    function used(a, b) { return a == null || !b ? "—" : State.bytes(a) + " / " + State.bytes(b); }

    readonly property var devices: {
        const p = perf, h = history;
        if (!p) return [];
        const mem = p.mem.total ? 1 - p.mem.available / p.mem.total : null;
        const swap = p.mem.swapTotal ? p.mem.swapTotal - p.mem.swapFree : null;
        const list = [{
            key: "cpu", title: "CPU", tint: Theme.red, value: State.percent(p.cpu.usage), sub: p.cpu.model ?? "",
            history: h.cpu, max: 1,
            rows: [["Usage", State.percent(p.cpu.usage)], ["Speed", p.cpu.mhz == null ? "—" : (p.cpu.mhz / 1000).toFixed(2) + " GHz"],
                   ["Temperature", temp(p.cpu.temp)]]
        }, {
            key: "mem", title: "RAM", tint: Theme.aqua, value: State.percent(mem), sub: "",
            history: h.mem, max: 1,
            rows: [["In use", used(p.mem.total - p.mem.available, p.mem.total)], ["Available", State.bytes(p.mem.available ?? 0)],
                   ["Swap", used(swap, p.mem.swapTotal)]]
        }];
        for (const d of p.disks) {
            const both = d.read == null ? null : d.read + d.write;
            list.push({
                key: "disk:" + d.name, title: "Disk", tint: Theme.periwinkle, value: State.rate(both), sub: d.name,
                history: h.disks[d.name] ?? [], max: 0,
                rows: [["Read", State.rate(d.read)], ["Write", State.rate(d.write)], ["Temperature", temp(d.temp)],
                       ["/ in use", used(p.root?.used, p.root?.total)]]
            });
        }
        for (const n of p.nets)
            list.push({
                key: "net:" + n.name, title: n.wifi ? "Wi-Fi" : "Ethernet", tint: Theme.periwinkle,
                value: n.up ? "↓ " + State.rate(n.rx) : "Down", sub: n.name,
                history: h.nets[n.name] ?? [], max: 0,
                rows: [["Download", State.rate(n.rx)], ["Upload", State.rate(n.tx)], ["Link", n.up ? "Up" : "Down"]]
            });
        for (const g of p.gpus)
            list.push({
                key: "gpu:" + g.key, title: "GPU " + (vendors[g.vendor] ?? ""), tint: Theme.lime,
                value: g.sleeping ? "Sleeping" : State.percent(g.usage),
                sub: g.name ?? g.key, history: h.gpus[g.key] ?? [], max: 1,
                rows: g.sleeping ? [["State", "Sleeping"]]
                    : [["Usage", State.percent(g.usage)], ["VRAM", used(g.vramUsed, g.vramTotal)], ["Temperature", temp(g.temp)]]
            });
        return list;
    }
    readonly property var shown: devices.find(d => d.key === current) ?? devices[0] ?? null

    function move(delta) {
        const next = devices[devices.indexOf(shown) + delta];
        if (next) current = next.key;
    }

    onVisibleChanged: if (visible) forceActiveFocus()
    Keys.onUpPressed: move(-1)
    Keys.onDownPressed: move(1)

    Card {
        id: rail
        width: 260 + offset
        anchors { top: parent.top; bottom: parent.bottom }
        offset: Theme.depth(4)

        Column {
            x: Theme.border + 4; y: Theme.border + 4
            width: parent.width - 2 * x
            spacing: 2
            Repeater {
                model: root.devices
                Rectangle {
                    id: entry
                    required property var modelData
                    readonly property bool chosen: root.shown?.key === modelData.key
                    readonly property color ink: chosen ? Theme.chipText(Theme.selection) : Theme.text
                    width: parent.width; height: 58
                    radius: Theme.corner(8)
                    color: chosen ? Theme.chipFill(Theme.selection) : area.containsMouse ? Theme.face : "transparent" // face: hover on a panel
                    border.width: chosen ? Theme.border : 0; border.color: Theme.chipLine(Theme.selection)

                    Column {
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        width: parent.width - spark.width - 30
                        spacing: 2
                        Label {
                            width: parent.width
                            elide: Text.ElideRight
                            text: entry.modelData.title
                            color: entry.ink
                            font.pixelSize: 14; font.weight: Font.Medium
                        }
                        Label {
                            width: parent.width
                            elide: Text.ElideRight
                            text: entry.modelData.value
                            color: entry.chosen ? Theme.chipText(Theme.selection) : Theme.muted
                            font.pixelSize: 12; font.weight: Font.Medium
                        }
                    }
                    Sparkline {
                        id: spark
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        width: 90; height: 36
                        values: entry.modelData.history
                        max: entry.modelData.max
                        color: entry.modelData.tint
                    }
                    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: root.current = entry.modelData.key }
                }
            }
        }
    }

    Card {
        anchors { left: rail.right; right: parent.right; top: parent.top; bottom: parent.bottom; leftMargin: 16 }
        offset: Theme.depth(4)
        visible: root.shown !== null

        Column {
            x: 20; y: 16
            width: parent.width - 40
            spacing: 12

            Row {
                width: parent.width
                Label {
                    width: parent.width - big.width
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: (root.shown?.title ?? "") + (root.shown?.sub ? "  ·  " + root.shown.sub : "")
                    color: Theme.text
                    font.pixelSize: 18; font.weight: Font.Medium
                }
                Label {
                    id: big
                    text: root.shown?.value ?? ""
                    color: Theme.tint(root.shown?.tint ?? Theme.accent)
                    font.pixelSize: 18; font.weight: Font.Medium
                }
            }

            Rectangle {
                width: parent.width; height: 180
                radius: Theme.corner(4)
                color: "transparent"
                border.width: Theme.stroke(2); border.color: Theme.line
                Sparkline {
                    anchors { fill: parent; margins: Theme.stroke(2) + 2 }
                    values: root.shown?.history ?? []
                    max: root.shown?.max ?? 1
                    color: root.shown?.tint ?? Theme.accent
                }
                Label {
                    anchors { left: parent.left; bottom: parent.bottom; margins: 6 }
                    text: "2 minutes"
                    color: Theme.muted
                    font.pixelSize: 11; font.weight: Font.Medium
                }
            }

            Grid {
                columns: 2
                columnSpacing: 24; rowSpacing: 6
                Repeater {
                    model: (root.shown?.rows ?? []).length * 2
                    Label {
                        required property int index
                        readonly property var pair: root.shown.rows[Math.floor(index / 2)]
                        text: pair ? pair[index % 2] : ""
                        color: index % 2 ? Theme.text : Theme.muted
                        font.pixelSize: 14; font.weight: Font.Medium
                    }
                }
            }

            // per core: CPU only
            Grid {
                visible: root.shown?.key === "cpu"
                width: parent.width
                columns: 4
                columnSpacing: 12; rowSpacing: 8
                Repeater {
                    model: root.perf?.cpu?.cores?.length ?? 0
                    Column {
                        required property int index
                        width: (parent.width - 3 * 12) / 4
                        spacing: 2
                        Label {
                            text: "Core " + parent.index + "  " + State.percent(root.perf?.cpu?.cores?.[parent.index] ?? null)
                            color: Theme.muted
                            font.pixelSize: 11; font.weight: Font.Medium
                        }
                        Sparkline {
                            width: parent.width; height: 28
                            values: root.history.cores[parent.index] ?? []
                        }
                    }
                }
            }
        }
    }
}
