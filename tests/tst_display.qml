import QtQuick
import QtTest
import "../quickshell/services/DisplayState.js" as Display

TestCase {
    name: "DisplayState"

    // the shape of `wlr-randr --json` (0.5.0), made-up monitors; HDMI first to check the sort, DP-3 disabled
    readonly property string fixture: JSON.stringify([
        { name: "HDMI-A-1", description: "ACME Y (HDMI-A-1)", make: "ACME", model: "Y", serial: "", enabled: true,
          modes: [{ width: 2560, height: 1440, refresh: 59.951, preferred: true, current: true },
                  { width: 1920, height: 1080, refresh: 60.0, preferred: false, current: false }],
          position: { x: 1920, y: 0 }, transform: "normal", scale: 1.0, adaptive_sync: false },
        { name: "eDP-2", description: "ACME X1 (eDP-2)", make: "ACME", model: "X1", serial: "S1", enabled: true,
          modes: [{ width: 1920, height: 1080, refresh: 144.003006, preferred: true, current: true },
                  { width: 1920, height: 1080, refresh: 60.004002, preferred: false, current: false }],
          position: { x: 0, y: 0 }, transform: "normal", scale: 1.0, adaptive_sync: false },
        { name: "DP-3", description: "ACME Z (DP-3)", make: "ACME", model: "Z", serial: "", enabled: false,
          modes: [{ width: 1920, height: 1080, refresh: 60.0, preferred: true, current: false }] }
    ])

    function test_parse_skips_disabled_and_sorts() {
        const ms = Display.parse(fixture);
        compare(ms.map(m => m.name), ["eDP-2", "HDMI-A-1"]);
        compare([ms[0].width, ms[0].height, ms[0].scale, ms[0].vrr], [1920, 1080, 1, false]);
        compare(Display.parse("{"), []);
    }

    function test_refresh_label_decimals_only_when_needed() {
        compare(Display.refreshLabel(144.003006, [144.003006, 60]), "144 Hz");
        compare(Display.refreshLabel(59.94, [60, 59.94]), "59.94 Hz");
    }

    function test_right_of_uses_logical_size() {
        const a = { name: "A", width: 1920, height: 1080, scale: 1.5, x: 0, y: 0 };
        const b = { name: "B", width: 1920, height: 1080, scale: 1, x: 0, y: 0 };
        const out = Display.layout([a, b], { B: { side: "right", ref: "A" } });
        compare([out[1].x, out[1].y], [1280, 0]);
    }

    function test_left_of_is_normalized() {
        const a = { name: "A", width: 1920, height: 1080, scale: 1, x: 0, y: 0 };
        const b = { name: "B", width: 2560, height: 1440, scale: 1, x: 1920, y: 0 };
        const out = Display.layout([a, b], { B: { side: "left", ref: "A" } });
        compare([out[0].x, out[1].x], [2560, 0]);
    }

    function test_relation_from_touching_edge() {
        const a = { name: "A", width: 1920, height: 1080, scale: 1, x: 0, y: 0 };
        const b = { name: "B", width: 1920, height: 1080, scale: 1, x: 0, y: 1080 };
        compare(Display.relationOf([a, b], "B"), { side: "below", ref: "A" });
    }

    function test_revert_skips_unplugged() {
        const ms = Display.parse(fixture);
        compare(Display.applyArgs(ms, { "eDP-2": false }, ["eDP-2"]),
            ["wlr-randr", "--output", "eDP-2", "--mode", "1920x1080@144.003Hz", "--pos", "0,0", "--scale", "1"]);
        const capable = Display.applyArgs(ms, { "eDP-2": true }, ["eDP-2"]);
        compare(capable.slice(-2), ["--adaptive-sync", "disabled"]);
    }

    // a virtual output (mmsg dispatch create_virtual_output) has one mode at refresh 0: "@0.000Hz" is refused
    function test_mode_without_refresh() {
        const v = { name: "HEADLESS-1", make: "", model: "", serial: "", width: 1280, height: 720, refresh: 0, x: 0, y: 0, scale: 1, vrr: false };
        compare(Display.applyArgs([v], {}, ["HEADLESS-1"]).slice(3, 5), ["--mode", "1280x720"]);
        verify(Display.valid([v]));
    }

    function test_merge_keeps_unplugged_monitors() {
        const old = [{ name: "DP-1", make: "ACME", model: "Y", serial: "", width: 2560, height: 1440, refresh: 60, x: 0, y: 0, scale: 1, vrr: false },
                     { name: "eDP-1", make: "ACME", model: "X1", serial: "S1", width: 1920, height: 1080, refresh: 60, x: 0, y: 0, scale: 1, vrr: false }];
        const now = [{ name: "eDP-2", make: "ACME", model: "X1", serial: "S1", width: 1920, height: 1080, refresh: 144.003, x: 0, y: 0, scale: 1, vrr: false }];
        // the panel under its other port name is replaced, not doubled
        compare(Display.merge(old, now).map(e => e.name), ["DP-1", "eDP-2"]);
    }

    function test_valid_rejects_bad_entries() {
        verify(Display.valid([]));
        verify(!Display.valid([{ name: "eDP-2", make: "A", model: "B", serial: "", width: 1920, height: 1080, refresh: 60, x: -10, y: 0, scale: 1, vrr: false }]));
        verify(!Display.valid({}));
        // make/model/serial come from the monitor's EDID and end up as lines in the compositor config
        verify(!Display.valid([{ name: "eDP-2", make: "A\nexec=x", model: "B", serial: "", width: 1920, height: 1080, refresh: 60, x: 0, y: 0, scale: 1, vrr: false }]));
    }
}
