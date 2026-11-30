import Quickshell
import Quickshell.Io
import QtQuick
import qs.config
import qs.services
import qs.components.base
import "../../services/DisplayState.js" as Display

// Apply changes the screens through wlr-randr; only Keep saves (display.monitors + the compositor's rules file),
// so a crash during the 15 s question saves nothing. No answer, Esc, closing the panel or a plug reverts.
Column {
    id: root
    spacing: 14
    property var monitors: []
    property var names: []         // the Repeater's model: a new list rebuilds the rows and drops their focus
    property var draft: []
    property var rel: ({})         // name -> { side, ref } for every monitor after the first
    property var vrrCapable: ({})
    property var snapshot: []
    property var applied: []
    property bool confirming: false
    property bool reverting: false
    property bool missing: false
    property int secondsLeft: 0
    property string error: ""
    property string screens: ""    // connected names, to tell a plug from a mode change
    readonly property bool dirty: draft.length > 0
        && JSON.stringify(Display.layout(draft, rel).map(Display.entry)) !== JSON.stringify(monitors.map(Display.entry))
    readonly property var sides: [{ value: "left", label: "Left of" }, { value: "right", label: "Right of" },
        { value: "above", label: "Above" }, { value: "below", label: "Below" }]

    function connected() { return Quickshell.screens.map(s => s.name); }
    function refresh() { if (!read.running) read.running = true; }
    function change(name, patch) { draft = draft.map(m => m.name === name ? Object.assign({}, m, patch) : m); }
    function relate(name, patch) { rel = Object.assign({}, rel, { [name]: Object.assign({}, rel[name], patch) }); }

    function apply() {
        root.forceActiveFocus(); // the button turns disabled: keep the panel's keys working
        error = "";
        snapshot = monitors;
        applied = Display.layout(draft, rel);
        writer.command = Display.applyArgs(applied, vrrCapable, applied.map(m => m.name));
        writer.running = true;
    }
    function revert() {
        if (!confirming) return;
        confirming = false;
        root.forceActiveFocus();
        reverting = true;
        writer.command = Display.applyArgs(snapshot, vrrCapable, connected());
        writer.running = true;
    }
    function keep() {
        if (!confirming) return;
        confirming = false;
        root.forceActiveFocus();
        const saved = Display.merge(Settings.get("display.monitors"), applied.map(Display.entry));
        Settings.set("display.monitors", saved);
        if (JSON.stringify(Settings.get("display.monitors")) !== JSON.stringify(saved)) error = "These settings could not be saved.";
        else if (Compositor.monitorRulesPath) rules.setText(Compositor.monitorRules(saved));
        refresh();
    }

    Component.onCompleted: screens = connected().sort().join()
    Component.onDestruction: if (confirming) Quickshell.execDetached(Display.applyArgs(snapshot, vrrCapable, snapshot.map(m => m.name)))

    Connections {
        target: Quickshell
        function onScreensChanged() {
            const now = root.connected().sort().join();
            if (now === root.screens) return;
            root.screens = now;
            if (root.confirming) root.revert();
            else root.refresh();
        }
    }

    Process {
        id: read
        running: true
        command: ["sh", "-c", "exec wlr-randr --json"]
        stdout: StdioCollector { id: readOut }
        stderr: StdioCollector { id: readErr }
        onExited: code => {
            root.missing = code === 127;
            if (code !== 0) {
                if (!root.missing) root.error = readErr.text.split("\n")[0] || "wlr-randr failed";
                return;
            }
            const ms = Display.parse(readOut.text);
            const r = {};
            for (const m of ms.slice(1)) r[m.name] = Display.relationOf(ms, m.name);
            root.monitors = ms;
            root.draft = ms;
            root.rel = r;
            const n = ms.map(m => m.name);
            if (JSON.stringify(n) !== JSON.stringify(root.names)) root.names = n;
            probe.command = ["sh", "-c", 'for o; do wlr-randr --dryrun --output "$o" --adaptive-sync enabled >/dev/null 2>&1 && echo "$o"; done', "sh"].concat(n);
            probe.running = true;
        }
    }
    Process {
        id: probe
        stdout: StdioCollector {
            onStreamFinished: {
                const ok = text.split("\n");
                const v = {};
                for (const m of root.monitors) v[m.name] = ok.includes(m.name);
                root.vrrCapable = v;
            }
        }
    }
    Process {
        id: writer
        stderr: StdioCollector { id: writeErr }
        onExited: code => {
            const failure = writeErr.text.split("\n")[0] || "wlr-randr failed";
            if (root.reverting) {
                root.reverting = false;
                if (code !== 0) root.error = "Could not revert: " + failure;
                root.refresh();
            } else if (code !== 0) {
                root.error = failure;
            } else {
                root.secondsLeft = 15;
                root.confirming = true;
                revertButton.forceActiveFocus(); // Enter pressed blindly on a black screen reverts
            }
        }
    }
    Timer {
        interval: 1000; repeat: true
        running: root.confirming
        onTriggered: if (--root.secondsLeft <= 0) root.revert()
    }
    FileView { id: rules; path: Compositor.monitorRulesPath; blockWrites: true; preload: false; printErrors: false }

    Label {
        visible: root.missing
        width: parent.width
        wrapMode: Text.Wrap
        text: "Install wlr-randr to change displays."
        color: Theme.text
        font.pixelSize: 15; font.weight: Font.Medium
    }
    Card {
        visible: root.confirming
        width: parent.width; height: dialog.implicitHeight + 32 + offset; offset: Theme.depth(3)
        line: Theme.accent
        Keys.onEscapePressed: root.revert()
        Column {
            id: dialog
            x: 16; y: 16
            width: parent.width - 32
            spacing: 10
            Label {
                text: "Keep these display settings?"
                color: Theme.text
                font.pixelSize: 15; font.weight: Font.Medium
            }
            Label {
                text: "Reverting in " + root.secondsLeft + " s"
                color: Theme.muted
                font.pixelSize: 12; font.weight: Font.Medium
            }
            Row {
                spacing: 10
                TextButton { id: revertButton; glyph: 0xf0e2; label: "Revert"; onClicked: root.revert() } // undo
                TextButton { glyph: 0xf00c; label: "Keep"; hot: true; onClicked: root.keep() }              // check
            }
        }
    }

    Repeater {
        model: root.names
        Column {
            id: block
            required property string modelData
            required property int index
            readonly property var m: root.draft.find(x => x.name === modelData) ?? root.monitors[0]
            readonly property var res: Display.resolutions(m.modes)
            readonly property var rates: Display.refreshes(m.modes, m.width, m.height)
            readonly property bool vrr: root.vrrCapable[modelData] === true
            width: root.width
            spacing: 14
            enabled: !root.confirming

            Label {
                width: parent.width
                wrapMode: Text.Wrap
                text: [block.modelData, [block.m.make, block.m.model].filter(s => s).join(" ")].filter(s => s).join(" · ")
                color: Theme.text
                font.pixelSize: 17; font.weight: Font.Medium
            }
            SettingRow {
                label: "Resolution"
                Stepper {
                    values: block.res.map((r, i) => i)
                    value: block.res.findIndex(r => r.width === block.m.width && r.height === block.m.height)
                    format: i => block.res[i] ? block.res[i].width + "x" + block.res[i].height : ""
                    onPicked: i => root.change(block.modelData, { width: block.res[i].width, height: block.res[i].height,
                        refresh: Display.refreshes(block.m.modes, block.res[i].width, block.res[i].height)[0] })
                }
            }
            SettingRow {
                label: "Refresh rate"
                Choice {
                    options: block.rates.map(r => ({ value: r, label: Display.refreshLabel(r, block.rates) }))
                    value: block.m.refresh
                    onPicked: v => root.change(block.modelData, { refresh: v })
                }
            }
            SettingRow {
                label: "Scale"
                Stepper {
                    values: Display.scales
                    value: block.m.scale
                    format: v => v + "x"
                    onPicked: v => root.change(block.modelData, { scale: v })
                }
            }
            SettingRow {
                label: "VRR"
                hint: block.vrr ? "Variable refresh rate" : "Not supported by this monitor"
                Choice {
                    enabled: block.vrr
                    opacity: enabled ? 1 : 0.4
                    value: block.m.vrr
                    onPicked: v => root.change(block.modelData, { vrr: v })
                }
            }
            SettingRow {
                visible: block.index > 0
                label: "Position"
                Choice {
                    options: root.sides
                    value: (root.rel[block.modelData] || {}).side || "right"
                    onPicked: v => root.relate(block.modelData, { side: v })
                }
            }
            SettingRow {
                visible: block.index > 0
                label: "Next to"
                Choice {
                    options: root.names.filter(n => n !== block.modelData).map(n => ({ value: n, label: n }))
                    value: (root.rel[block.modelData] || {}).ref || ""
                    onPicked: v => root.relate(block.modelData, { ref: v })
                }
            }
        }
    }

    Label {
        visible: root.error !== ""
        width: parent.width
        wrapMode: Text.Wrap
        text: root.error
        color: Theme.tint(Theme.danger)
        font.pixelSize: 13; font.weight: Font.Medium
    }
    TextButton {
        visible: !root.missing
        glyph: 0xf00c // check
        label: "Apply"
        hot: root.dirty
        enabled: root.dirty && !root.confirming && !writer.running && !probe.running
        onClicked: root.apply()
    }
}
