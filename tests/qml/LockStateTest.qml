import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T

// LockStateService watches the lock screen's marker in the runner's own
// runtime directory: it makes the directory, says `locked` when the marker
// appears, not when it goes, and again when it comes back - with inotify,
// nothing polled.
ShellRoot {
    id: root
    property int step: 0
    property int tries: 0

    // Written and removed by other processes, as the lock screen's are.
    Process { id: write; command: ["sh", "-c", "echo 1 > \"$1\"", "sh", LockStateService.dir + "/locked"] }
    Process { id: remove; command: ["rm", "-f", "--", LockStateService.dir + "/locked"] }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.tries += 1
            if (root.tries > 100) {
                T.ok(false, "step " + root.step + " timed out (locked: " + LockStateService.locked + ")")
                stop()
                T.finish("LockStateTest")
                return
            }
            if (root.step === 0) {
                if (!LockStateService.dirReady) return
                T.ok(LockStateService.dir.endsWith("/buchhwin-shell/lock"), "the real session's directory, outside a nested one")
                T.eq(LockStateService.locked, false, "no marker: not locked")
                write.running = true
                root.next()
            } else if (root.step === 1) {
                if (!LockStateService.locked) return
                T.ok(true, "the marker written: locked")
                remove.running = true
                root.next()
            } else if (root.step === 2) {
                if (LockStateService.locked) return
                T.ok(true, "the marker removed: unlocked")
                write.running = true
                root.next()
            } else if (root.step === 3) {
                if (!LockStateService.locked) return
                T.ok(true, "written again: locked again")
                remove.running = true
                root.next()
            } else if (root.step === 4) {
                if (LockStateService.locked) return
                T.ok(true, "and unlocked again")
                stop()
                T.finish("LockStateTest")
            }
        }
    }
    function next() { step += 1; tries = 0 }
}
