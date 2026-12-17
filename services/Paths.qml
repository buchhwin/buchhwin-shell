pragma Singleton
import Quickshell
import QtQuick

// Central file-system locations. XDG variables are honoured so nested test sessions can
// sandbox configuration and state. The shell's own three directories are the user's alone
// (0700): SettingsService makes them so once a start.
Singleton {
    readonly property string home: Quickshell.env("HOME")
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || home + "/.config") + "/buchhwin-shell"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/buchhwin-shell"
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || home + "/.cache") + "/buchhwin-shell"
    // For what must not outlive the session: a frozen screen capture is the whole screen, so
    // it belongs in the runtime directory and nowhere else.
    readonly property string runtimeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/buchhwin-shell"

    function script(name) {
        return Quickshell.shellPath("scripts/" + name)
    }

    function shellFile(relativePath) {
        return Quickshell.shellPath(relativePath)
    }

    // A long-running helper that must end with the shell: a shell killed by a signal runs no
    // destructors, and monitors that never read stdin and ignore SIGPIPE (`nmcli monitor`,
    // `udevadm monitor`) would live on under PID 1. The kernel sends TERM when the forking
    // thread dies; QProcess forks on the GUI thread, so that is the shell itself.
    function bound(command) {
        return ["setpriv", "--pdeathsig", "TERM", "--"].concat(command)
    }
}
