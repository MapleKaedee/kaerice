import QtQuick
import QtTest
import "../quickshell/services/LockKeysState.js" as State

TestCase {
    name: "LockKeysState"

    function test_two_keyboards() {
        const k = State.fromLeds("input3::capslock 1\ninput3::numlock 0\ninput9::capslock 0\n");
        compare(k.length, 2);
        compare(k[0].name, "input3");
        compare(k[0].capsLock, true);
        compare(k[0].numLock, false);
        compare(k[1].name, "input9");
        compare(k[1].capsLock, false);
    }

    function test_missing_led() {
        const k = State.fromLeds("input9::capslock 1\n");
        compare(k[0].numLock, false);
    }
}
