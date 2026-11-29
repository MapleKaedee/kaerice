pragma Singleton

import Quickshell
import QtQuick
import "TaskManagerState.js" as State

// Processes and performance from kaericed, read every 2 s while the task manager window is open.
Singleton {
    id: root
    property var procs: []          // "proc.list" rows
    property var perf               // the last "perf.read" answer, undefined when there is none
    property var history: State.emptyHistory()
    property bool failed: false
    readonly property bool unavailable: Backend.down || failed
    property string error: ""       // code of the last failed Quit / Force quit, "" when none

    function signal(pid, start, force) {
        root.error = "";
        Backend.call("proc.signal", { pid: pid, start: start, force: force }, code => root.error = code);
    }

    Timer {
        id: poll
        interval: 2000; repeat: true; triggeredOnStart: true
        running: Ui.taskManager
        onTriggered: {
            Backend.call("proc.list", {}, (code, data) => {
                if (!poll.running) return; // closed meanwhile
                root.failed = code !== "";
                if (code === "") root.procs = data.procs;
            });
            Backend.call("perf.read", {}, (code, data) => {
                if (!poll.running) return;
                root.failed = code !== "";
                if (code !== "") return;
                root.perf = data;
                root.history = State.record(root.history, data);
            });
        }
        onRunningChanged: if (!running) {
            root.procs = [];
            root.perf = undefined;
            root.history = State.emptyHistory();
            root.failed = false;
            root.error = "";
        }
    }
}
