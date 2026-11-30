pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "Binds.js" as Binds
import "CompositorState.js" as State
import "LockKeysState.js" as LockKeysState
import "Placement.js" as Placement

// What the Wayland protocols leave out: a Mango branch, empty elsewhere. Another compositor is a branch here.
Singleton {
    id: root
    readonly property string name: State.detect({
        desktop: Quickshell.env("XDG_CURRENT_DESKTOP") || "",
        mango: Quickshell.env("MANGO_INSTANCE_SIGNATURE") || ""
    })
    readonly property bool mango: name === "mango"
    readonly property string label: mango ? "Mango" : ""

    readonly property string versionCommand: mango ? "mmsg get version | jq -r .version" : ""

    // $1 theme, $2 size. Mango reads the cursor theme "default", the link kaericed points at the copy, at a reload.
    readonly property string cursorCommand: mango ? "mmsg dispatch reload_config" : ""

    // Settings > Display writes the saved monitors here at Keep; mango/config.conf reads it
    readonly property string monitorRulesPath: mango
        ? (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/kaerice/monitors.conf" : ""
    function monitorRules(entries) { return mango ? State.mangoMonitorRules(entries) : ""; }

    readonly property var bindsCommand: mango
        ? ["sh", "-c", 'cat "${XDG_CONFIG_HOME:-$HOME/.config}"/mango/conf/binds*.conf'] : ["true"]
    readonly property string bindsSource: mango ? "mango/conf/binds*.conf" : ""
    function parseBinds(text) { return mango ? Binds.mango(text) : []; }

    // Mango shares one lock state across keyboards, so the LEDs are right.
    readonly property var lockKeysCommand: ["sh", "-c", `for f in /sys/class/leds/*::capslock /sys/class/leds/*::numlock; do
            [ -e "$f" ] && echo "\${f##*/} $(cat "$f/brightness")"; done`]
    function parseLockKeys(text) { return LockKeysState.fromLeds(text); }

    function dpms(on) {
        if (mango) Quickshell.execDetached(["mmsg", "dispatch", on ? "wakeup_monitor" : "sleep_monitor"]);
    }

    // Workspace and position of each window, for the switcher and overview: asked for when they open.
    function refreshPlacement() {
        if (mango) clients.running = true;
    }

    // -> { workspace, order, x, id } | null. Read in a binding: it changes when the answer arrives.
    function place(t) {
        if (!mango || !mangoClients.length) return null;
        const all = ToplevelManager.toplevels.values;
        return Placement.match(all.map(w => ({ appId: w.appId, title: w.title })), mangoClients)[all.indexOf(t)] ?? null;
    }

    // Mango ignores the protocol's activate (tested headless, also with focus_on_activate=1): focus by client id,
    // which also shows the window's tag
    function activate(t) {
        const id = mango ? place(t)?.id : undefined;
        if (id !== undefined) Quickshell.execDetached(["mmsg", "dispatch", "focusid", "client," + id]);
        else t.activate();
    }

    property var mangoClients: []

    Process {
        id: clients
        command: ["mmsg", "get", "all-clients"]
        stdout: StdioCollector {
            id: clientsOut
            onStreamFinished: { try { root.mangoClients = JSON.parse(clientsOut.text).clients; } catch (e) {} }
        }
    }
}
