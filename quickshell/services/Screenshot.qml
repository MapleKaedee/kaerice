pragma Singleton

import Quickshell

Singleton {
    function take(mode) { Quickshell.execDetached([Quickshell.shellDir + "/scripts/screenshot.sh", mode]); }
}
