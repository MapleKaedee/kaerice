import Quickshell
import QtQuick
import qs.config
import qs.services
import qs.components.base
import "../../services/TaskManagerState.js" as State

// Processes tab: sortable list, search, filter. Own processes: right click for Quit / Force quit / Copy PID,
// Delete quits the selected one, Shift+Delete force quits it after a confirmation. Typing goes to the search.
Item {
    id: root
    property string filter: "all"
    property string sortKey: "cpu"
    property bool sortDesc: true
    property string selected: ""     // "pid:start" of the selected row: survives refreshes and moves
    property var target: null        // the process the menu acts on, a copy: refreshes do not swap it
    property bool confirming: false  // the menu asks before Force quit
    property point menuAt

    readonly property var rows: State.sorted(State.visible(TaskManager.procs, filter, search.text), sortKey, sortDesc)
    readonly property var byKey: {
        const all = {};
        for (const p of TaskManager.procs) all[key(p)] = p;
        return all;
    }
    readonly property var columns: [
        { key: "cpu", label: "CPU", width: 80 },
        { key: "mem", label: "RAM", width: 90 },
        { key: "disk", label: "Disk", width: 100 },
        { key: "pid", label: "PID", width: 80 },
        { key: "user", label: "User", width: 110 }
    ]
    readonly property int nameWidth: list.width - 460 - 24
    readonly property var messages: ({
        Gone: "The process has already ended.",
        Denied: "Not allowed.",
        Failed: "Could not end the process."
    })

    function key(p) { return p.pid + ":" + p.start; }

    function cell(column, p) {
        switch (column) {
        case "cpu": return State.percent(p.cpu);
        case "mem": return State.bytes(p.mem);
        case "disk": return p.read == null ? "—" : State.rate(p.read + p.write);
        default: return String(p[column]);
        }
    }

    function sortBy(column) {
        if (sortKey === column) sortDesc = !sortDesc;
        else { sortKey = column; sortDesc = column !== "name" && column !== "user"; }
    }

    function openMenu(p, at, confirm) {
        target = { pid: p.pid, start: p.start, name: p.name };
        menuAt = at;
        confirming = confirm;
    }

    function act(force) {
        TaskManager.signal(target.pid, target.start, force);
        target = null;
        search.forceActiveFocus(); // the menu's row goes away: keep the keys working
    }

    function move(delta) {
        const i = rows.findIndex(p => key(p) === selected) + delta;
        const p = rows[Math.max(0, Math.min(rows.length - 1, i))];
        if (!p) return;
        selected = key(p);
        list.positionViewAtIndex(rows.indexOf(p), ListView.Contain);
    }

    function selectedOwn() {
        const p = byKey[selected];
        return p && p.own ? p : null;
    }

    onVisibleChanged: if (visible) search.forceActiveFocus()
    Component.onCompleted: search.forceActiveFocus()

    Choice {
        id: filterChoice
        options: [{ value: "all", label: "All" }, { value: "user", label: "User" }, { value: "system", label: "System" }]
        value: root.filter
        onPicked: v => root.filter = v
    }

    Card {
        anchors.right: parent.right
        width: 300; height: 38; offset: Theme.depth(3)
        TextInput {
            id: search
            font.family: Theme.font
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text
            font.pixelSize: 14; font.weight: Font.Medium
            clip: true
            Keys.onUpPressed: root.move(-1)
            Keys.onDownPressed: root.move(1)
            Keys.onReturnPressed: if (root.target && root.confirming) root.act(true)
            Keys.onEscapePressed: event => {
                if (root.target) root.target = null;
                else if (text) text = "";
                else event.accepted = false;
            }
            Keys.onDeletePressed: event => {
                // inside the text, Delete edits it
                const p = cursorPosition === length ? root.selectedOwn() : null;
                if (!p) { event.accepted = false; return; }
                if (event.modifiers & Qt.ShiftModifier) root.openMenu(p, Qt.point(root.width / 2 - 140, root.height / 2 - 60), true);
                else TaskManager.signal(p.pid, p.start, false);
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: !search.text
                text: "Search processes…"
                color: Theme.muted
                font: search.font
            }
        }
    }

    Card {
        id: table
        anchors { left: parent.left; right: parent.right; top: filterChoice.bottom; bottom: footer.top; topMargin: 12; bottomMargin: 12 }
        offset: Theme.depth(4)

        Row {
            id: header
            x: 12; y: 6
            height: 28
            Repeater {
                model: [{ key: "name", label: "Name", width: root.nameWidth }].concat(root.columns)
                Item {
                    required property var modelData
                    width: modelData.width; height: header.height
                    Label {
                        anchors { fill: parent; rightMargin: 8 }
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: parent.modelData.key === "name" ? Text.AlignLeft : Text.AlignRight
                        text: parent.modelData.label + (root.sortKey === parent.modelData.key ? (root.sortDesc ? " ▼" : " ▲") : "")
                        color: root.sortKey === parent.modelData.key ? Theme.highlight : Theme.text
                        font.pixelSize: 13; font.weight: Font.Medium
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.sortBy(parent.modelData.key) }
                }
            }
        }

        Rectangle {
            id: rule
            anchors { left: parent.left; right: parent.right; top: header.bottom; topMargin: 4 }
            height: Theme.stroke(2)
            color: Theme.line
        }

        ListView {
            id: list
            anchors { left: parent.left; right: parent.right; top: rule.bottom; bottom: parent.bottom; margins: Theme.border }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            // keys only: a row keeps its delegate while it moves, its data is looked up by key
            model: ScriptModel { values: root.rows.map(p => root.key(p)) }
            delegate: Rectangle {
                id: row
                required property string modelData
                readonly property var p: root.byKey[modelData]
                readonly property bool chosen: root.selected === modelData
                readonly property color ink: chosen ? Theme.chipText(Theme.selection) : Theme.text
                width: list.width; height: 28
                color: chosen ? Theme.chipFill(Theme.selection) : area.containsMouse ? Theme.face : "transparent" // face: hover on a panel
                border.width: chosen ? Theme.border : 0; border.color: Theme.chipLine(Theme.selection)

                Row {
                    x: 12 - Theme.border
                    height: parent.height
                    Label {
                        width: root.nameWidth; height: parent.height
                        rightPadding: 8
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: row.p?.name ?? ""
                        color: row.ink
                        font.pixelSize: 13; font.weight: Font.Medium
                    }
                    Repeater {
                        model: root.columns
                        Label {
                            required property var modelData
                            width: modelData.width; height: row.height
                            rightPadding: 8
                            verticalAlignment: Text.AlignVCenter
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: row.p ? root.cell(modelData.key, row.p) : ""
                            color: modelData.key === "user" && !row.chosen ? Theme.muted : row.ink
                            font.pixelSize: 13
                        }
                    }
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        root.selected = row.modelData;
                        search.forceActiveFocus();
                        if (mouse.button === Qt.RightButton && row.p?.own)
                            root.openMenu(row.p, row.mapToItem(root, mouse.x, mouse.y), false);
                    }
                }
            }
        }
    }

    Row {
        id: footer
        anchors { left: parent.left; bottom: parent.bottom }
        spacing: 16
        Label {
            readonly property var perf: TaskManager.perf
            text: root.rows.length + " processes · CPU " + State.percent(perf?.cpu?.usage ?? null)
                + " · RAM " + (perf?.mem?.total ? State.bytes(perf.mem.total - perf.mem.available) + " / " + State.bytes(perf.mem.total) : "—")
            color: Theme.muted
            font.pixelSize: 13; font.weight: Font.Medium
        }
        Label {
            visible: TaskManager.error !== ""
            text: root.messages[TaskManager.error] ?? root.messages.Failed
            color: Theme.tint(Theme.danger)
            font.pixelSize: 13; font.weight: Font.Medium
        }
    }

    // the menu: outside it, a click closes it
    MouseArea {
        anchors.fill: parent
        visible: root.target !== null
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.target = null
    }

    component Entry: Rectangle {
        id: entry
        property string label
        property bool hot: false
        signal picked()
        width: parent.width; height: 32
        radius: Math.max(0, Theme.radius - Theme.border)
        color: hot ? Theme.chipFill(Theme.selection) : hover.containsMouse ? Theme.hover : "transparent"
        border.width: hot ? Theme.border : 0; border.color: Theme.chipLine(Theme.selection)
        Label {
            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
            text: entry.label
            color: entry.hot ? Theme.chipText(Theme.selection) : Theme.text
            font.pixelSize: 13; font.weight: Font.Medium
        }
        MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; onClicked: entry.picked() }
    }

    Card {
        visible: root.target !== null
        x: Math.min(root.menuAt.x, root.width - width)
        y: Math.min(root.menuAt.y, root.height - height)
        width: 280 + offset; height: menu.height + 2 * Theme.border + 8 + offset
        offset: Theme.depth(4)

        Column {
            id: menu
            x: Theme.border + 4; y: Theme.border + 4
            width: parent.width - 2 * x
            spacing: 2

            Label {
                width: parent.width
                leftPadding: 10; topPadding: 4; bottomPadding: 4
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.confirming ? "Force quit " + (root.target?.name ?? "") + "?" : (root.target?.name ?? "")
                color: Theme.text
                font.pixelSize: 13; font.weight: Font.Medium
            }
            Label {
                visible: root.confirming
                leftPadding: 10; bottomPadding: 4
                text: "Unsaved work will be lost."
                color: Theme.muted
                font.pixelSize: 13
            }
            Entry { visible: !root.confirming; label: "Quit"; onPicked: root.act(false) }
            Entry { visible: !root.confirming; label: "Force quit"; onPicked: root.confirming = true }
            Entry {
                visible: !root.confirming
                label: "Copy PID"
                onPicked: {
                    Quickshell.clipboardText = String(root.target.pid);
                    root.target = null;
                }
            }
            Entry { visible: root.confirming; label: "Cancel"; onPicked: root.target = null }
            Entry { visible: root.confirming; label: "Force quit"; hot: true; onPicked: root.act(true) }
        }
    }
}
