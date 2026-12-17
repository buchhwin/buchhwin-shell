//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T

// NotificationService's Do Not Disturb against the runner's sandboxed state
// directory. Under the lock screen's shell id, where the service runs no
// notification server (LockLogic.lockProcess): a test that made one queued
// for org.freedesktop.Notifications on the session's bus and would have
// taken the user's notifications had the shell restarted meanwhile (pitfall
// 82). The pure half is NotificationPopupTest's (dndAtBoot); this is the
// wiring: the mode written to state.json with its boot, read back by a
// restart of the shell, gone with a timed one that ran out.
ShellRoot {
    id: root
    property int tries: 0

    FileView {
        id: written
        path: Paths.stateDir + "/state.json"
        blockLoading: true
        printErrors: false
    }

    function stored() {
        written.reload()
        try { return JSON.parse(written.text()).dnd || null } catch (error) { return null }
    }

    Timer {
        id: ready
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            root.tries += 1
            if (!NotificationService.stateLoaded && root.tries < 200) return
            stop()
            T.ok(NotificationService.stateLoaded, "the state is read in the sandbox (" + Paths.stateDir + ")")
            T.eq([NotificationService.serverWanted, NotificationService.server], [false, null], "and no server runs")
            NotificationService.setDnd("manual")
            T.eq([NotificationService.dndActive, NotificationService.dndLabel], [true, "Until turned off"], "manual")
            root.tries = 0
            manualWritten.start()
        }
    }

    Timer {
        id: manualWritten
        interval: 50
        repeat: true
        onTriggered: {
            root.tries += 1
            const dnd = root.stored()
            if ((!dnd || dnd.mode !== "manual") && root.tries < 60) return
            stop()
            T.eq(dnd ? [dnd.mode, dnd.by] : null, ["manual", undefined], "state.json keeps the mode, and no owner")
            T.eq(dnd ? dnd.boot : "", NotificationService.bootId, "with the boot it belongs to")
            // A shell restart reads the file again: same boot, same mode.
            NotificationService.dndMode = "off"
            NotificationService.loadState()
            T.eq(NotificationService.dndMode, "manual", "read back in the same boot, it is on again")
            // A timed one ends with its hour.
            NotificationService.setDnd("1h")
            NotificationService.dndUntil = Date.now() - 1000
            NotificationService.checkDnd()
            T.eq([NotificationService.dndMode, NotificationService.dndActive], ["off", false], "a timed one ends with its hour")
            root.tries = 0
            offWritten.start()
        }
    }

    Timer {
        id: offWritten
        interval: 50
        repeat: true
        onTriggered: {
            root.tries += 1
            const dnd = root.stored()
            if ((!dnd || dnd.mode !== "off") && root.tries < 60) return
            stop()
            T.eq(dnd ? dnd.mode : null, "off", "and the file says so")
            T.finish("NotificationServiceTest")
        }
    }
}
