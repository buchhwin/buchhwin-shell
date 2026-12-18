pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "lock/LockLogic.js" as LockLogic

// Whether the session is locked, for the desktop shell. The lock screen runs in its own
// process (lock.qml) and writes `locked` into session-action.sh's directory while locked; this
// watches that file (inotify) and says `locked`. What nobody can see under the lock waits on
// it (popups, the OSD, ticks that only move something on screen), and what must not happen
// behind the lock waits for its end. The lock process itself never watches.
Singleton {
    id: root

    readonly property bool lockProcess: LockLogic.lockProcess(Quickshell)
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || ""
    readonly property string dir: runtime + "/buchhwin-shell/lock"
        + (Quickshell.env("BUCHHWIN_NESTED") === "1" ? "-nested" : "")
    readonly property string signature: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
    // A property, so a test can stand in for the lock.
    property bool locked: false
    // The screens off for idleness: IdleService writes it, a plain flag, so the lock process
    // never pulls IdleService in. `unseen` is what ticks that only move something on screen
    // wait on: the lock, or screens nobody can see.
    property bool screensOff: false
    readonly property bool unseen: locked || screensOff

    // A FileView does not see a file appear in a directory that does not exist yet, and the
    // lock makes its directory only the first time it runs: made here first, the same way.
    property bool dirReady: false
    Process {
        stderr: ErrorLog { label: "LockStateService.dir" }
        running: !root.lockProcess && root.runtime.length > 0 && !root.dirReady
        command: ["install", "-d", "-m", "700", "--", root.dir]
        onExited: code => { if (code === 0) root.dirReady = true }
    }
    FileView {
        path: root.dirReady ? root.dir + "/locked" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.locked = LockLogic.markerLocked(text(), root.signature)
        onLoadFailed: root.locked = false
    }
}
