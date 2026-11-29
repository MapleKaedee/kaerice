import QtQuick
import QtTest
import "../quickshell/services/TaskManagerState.js" as State

// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests
TestCase {
    name: "TaskManagerState"

    readonly property var procs: [
        { pid: 1, start: 1, name: "systemd", cmd: "/usr/lib/systemd/systemd --system", user: "root", own: false, cpu: 0.01, mem: 40, read: null, write: null },
        { pid: 300, start: 5, name: "fish", cmd: "/usr/bin/fish", user: "me", own: true, cpu: null, mem: 10, read: 5, write: 5 },
        { pid: 400, start: 6, name: "Firefox", cmd: "/usr/lib/firefox/firefox -contentproc", user: "me", own: true, cpu: 0.2, mem: 900, read: 100, write: 0 }
    ]

    function names(list) {
        return list.map(p => p.name).join(",");
    }

    function test_visible_filters() {
        compare(names(State.visible(procs, "all", "")), "systemd,fish,Firefox");
        compare(names(State.visible(procs, "user", "")), "fish,Firefox");
        compare(names(State.visible(procs, "system", "")), "systemd");
    }

    function test_visible_search_cmd() {
        compare(names(State.visible(procs, "all", "FIRE")), "Firefox");
        compare(names(State.visible(procs, "all", "contentproc")), "Firefox");
        compare(names(State.visible(procs, "system", "fish")), "");
    }

    function test_sorted_nulls_last() {
        compare(names(State.sorted(procs, "cpu", true)), "Firefox,systemd,fish");
        compare(names(State.sorted(procs, "cpu", false)), "systemd,Firefox,fish");
        compare(names(procs), "systemd,fish,Firefox", "the input stays as it was");
    }

    function test_sorted_disk_sum() {
        compare(names(State.sorted(procs, "disk", true)), "Firefox,fish,systemd");
    }

    function test_sorted_name_ignores_case() {
        compare(names(State.sorted(procs, "name", false)), "Firefox,fish,systemd");
    }

    function test_push_caps() {
        let list = [];
        for (let i = 0; i < 61; i++)
            list = State.push(list, i);
        compare(list.length, 60);
        compare(list[0], 1);
        compare(list[59], 60);
    }

    function test_push_skips_null() {
        compare(State.push([0.5], null), [0.5]);
    }

    function test_record() {
        let h = State.record(State.emptyHistory(), {
            cpu: { usage: null, cores: [null, null] }, mem: { total: 100, available: 25 },
            disks: [{ name: "nvme0n1", read: null, write: null }], nets: [{ name: "wlan0", rx: null, tx: null }],
            gpus: [{ key: "card1", usage: 0.05 }]
        });
        compare(h.cpu, []);
        compare(h.cores, [[], []]);
        compare(h.mem, [0.75]);
        compare(h.gpus.card1, [0.05]);
        h = State.record(h, {
            cpu: { usage: 0.5, cores: [1, 0] }, mem: { total: 100, available: 50 },
            disks: [{ name: "nvme0n1", read: 10, write: 5 }], nets: [{ name: "wlan0", rx: 1, tx: 2 }],
            gpus: [{ key: "card1", usage: null }]
        });
        compare(h.cpu, [0.5]);
        compare(h.cores, [[1], [0]]);
        compare(h.mem, [0.75, 0.5]);
        compare(h.disks.nvme0n1, [15]);
        compare(h.nets.wlan0, [3]);
        compare(h.gpus.card1, [0.05], "a sleeping GPU adds nothing");
    }

    function test_format() {
        compare(State.bytes(0), "0 B");
        compare(State.bytes(2048), "2.0 KB");
        compare(State.bytes(188743680), "180 MB");
        compare(State.bytes(1288490188), "1.2 GB");
        compare(State.rate(null), "—");
        compare(State.rate(409600), "400 KB/s");
        compare(State.percent(null), "—");
        compare(State.percent(0.123), "12.3%");
    }
}
