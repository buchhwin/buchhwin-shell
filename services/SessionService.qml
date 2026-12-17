pragma Singleton
import Quickshell
import QtQuick

// Session and power actions through scripts/session-action.sh.
Singleton {
    id: root
    readonly property var allowed: ["lock", "suspend", "logout", "reboot", "poweroff"]

    function run(actionId) {
        if (allowed.indexOf(actionId) < 0) return false
        Quickshell.execDetached([Paths.script("session-action.sh"), actionId])
        return true
    }

    // What Super+Ctrl+R does: reload-shell.sh ends this shell and starts it
    // again through start-shell.sh, which picks the icon theme anew. Detached,
    // so it outlives the shell it ends.
    function restartShell() {
        Quickshell.execDetached([Paths.script("reload-shell.sh")])
    }
}
