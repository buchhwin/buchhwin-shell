//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T

// NotificationService's Do Not Disturb and whose it is, against the runner's
// sandboxed state directory. Under the lock screen's shell id, where the
// service runs no notification server (LockLogic.lockProcess): a test that
// made one queued for org.freedesktop.Notifications on the session's bus and
// would have taken the user's notifications had the shell restarted meanwhile
// (pitfall 82). The pure halves are NotificationPopupTest's (dndOwner,
// dndAtBoot) and FocusTest's (dndOnFocus); this is the wiring between them:
// the owner written to state.json beside the mode, read back by a restart of
// the shell, gone with a timed one that ran out - and a mode's, stored before
// round 20, released as it is read.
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
            NotificationService.setDnd("manual", "focus")
            T.eq([NotificationService.dndActive, NotificationService.dndBy, NotificationService.dndLabel],
                 [true, "focus", "Until Focus ends"], "Focus's Do Not Disturb names Focus")
            root.tries = 0
            ownerWritten.start()
        }
    }

    Timer {
        id: ownerWritten
        interval: 50
        repeat: true
        onTriggered: {
            root.tries += 1
            const dnd = root.stored()
            if ((!dnd || dnd.by !== "focus") && root.tries < 60) return
            stop()
            T.eq(dnd ? [dnd.mode, dnd.by] : null, ["manual", "focus"], "state.json keeps the mode and whose it is")
            T.eq(dnd ? dnd.boot : "", NotificationService.bootId, "with the boot it belongs to")
            // A shell restart reads the file again: same boot, same owner.
            NotificationService.dndBy = ""
            NotificationService.dndMode = "off"
            NotificationService.loadState()
            T.eq([NotificationService.dndMode, NotificationService.dndBy], ["manual", "focus"],
                 "read back in the same boot, it is Focus's again")
            // Gaming's own, as a shell from before round 20 stored it: the
            // mode that would have ended it is gone, so it is released once
            // the file is read again (gamingWritten).
            NotificationService.dndBy = "gaming"
            NotificationService.saveState()
            root.tries = 0
            gamingWritten.start()
        }
    }

    Timer {
        id: gamingWritten
        interval: 50
        repeat: true
        onTriggered: {
            root.tries += 1
            const dnd = root.stored()
            if ((!dnd || dnd.by !== "gaming") && root.tries < 60) return
            stop()
            NotificationService.loadState()
            T.eq([NotificationService.dndMode, NotificationService.dndBy, NotificationService.dndActive], ["off", "", false],
                 "a mode's Do Not Disturb read back is released: off, and no owner")
            // Any change made anywhere else is the user's.
            NotificationService.setDnd("manual")
            T.eq(NotificationService.dndBy, "", "set again without an owner, it is the user's")
            // A timed one keeps its owner while it runs and loses it with the hour.
            NotificationService.setDnd("1h", "focus")
            T.eq(NotificationService.dndBy, "focus", "a timed one can be Focus's too")
            NotificationService.dndUntil = Date.now() - 1000
            NotificationService.checkDnd()
            T.eq([NotificationService.dndMode, NotificationService.dndBy, NotificationService.dndActive], ["off", "", false],
                 "and ends with its hour, owner and all")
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
            T.eq(dnd ? [dnd.mode, dnd.by] : null, ["off", ""], "and the file says so")
            T.finish("NotificationServiceTest")
        }
    }
}
