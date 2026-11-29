import QtQuick
import QtTest
import "../quickshell/services/CompositorState.js" as State

TestCase {
    name: "CompositorState"

    // the systemd environment keeps the signature of a Hyprland session that already ended
    function test_stale_hyprland_in_mango() {
        compare(State.detect({ desktop: "mango:wlroots", mango: "", hyprland: "abc" }), "mango");
    }

    function test_stale_mango_in_hyprland() {
        compare(State.detect({ desktop: "Hyprland", mango: "/run/user/1000/mango-1.sock", hyprland: "abc" }), "hyprland");
    }

    function test_signature_only() {
        compare(State.detect({ desktop: "", mango: "", hyprland: "abc" }), "hyprland");
        compare(State.detect({ desktop: "", mango: "", hyprland: "" }), "");
    }

    function test_mango_rules_match_by_identity() {
        const t = State.mangoMonitorRules([{ name: "eDP-2", make: "ACME", model: "X1", serial: "", width: 1920, height: 1080, refresh: 144.003006, x: 0, y: 0, scale: 1.25, vrr: true }]);
        compare(t.split("\n")[1], "monitor_rule=make:ACME,model:X1,width:1920,height:1080,refresh:144.003,x:0,y:0,scale:1.25,vrr:1");
    }

    // one rule matching both would put two identical monitors at the same position
    function test_mango_rules_duplicates_use_name() {
        const e = n => ({ name: n, make: "ACME", model: "Y", serial: "", width: 1920, height: 1080, refresh: 60, x: 0, y: 0, scale: 1, vrr: false });
        const lines = State.mangoMonitorRules([e("DP-1"), e("DP-2")]).split("\n");
        verify(lines[1].startsWith("monitor_rule=name:^DP-1$,"), lines[1]);
        verify(lines[2].startsWith("monitor_rule=name:^DP-2$,"), lines[2]);
    }

    // Mango wants width, height and refresh together; a virtual output's refresh is 0
    function test_rules_without_refresh_leave_the_mode() {
        const v = [{ name: "HEADLESS-1", make: "", model: "", serial: "", width: 1280, height: 720, refresh: 0, x: 0, y: 0, scale: 1, vrr: false }];
        compare(State.mangoMonitorRules(v).split("\n")[1], "monitor_rule=name:^HEADLESS-1$,x:0,y:0,scale:1,vrr:0");
        verify(State.hyprlandMonitorRules(v).includes('mode = "preferred"'));
    }

    function test_hyprland_rules_keep_port() {
        const t = State.hyprlandMonitorRules([{ name: "eDP-2", make: "ACME", model: "X1", serial: "S1", width: 1920, height: 1080, refresh: 144.003006, x: 0, y: 0, scale: 1, vrr: false }]);
        verify(t.includes('port = "eDP-2"'), t);
        verify(t.includes('output = "desc:ACME X1 S1"'), t);
        verify(t.includes('mode = "1920x1080@144.003"'), t);
    }
}
