import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/timer/TimerLogic.js" as L
import qs.services
import qs.shell.widgets

// TimerService in the runner's sandboxed state directory: a timer stopped and
// started, written to timer.json and read back by a service started after the
// write (a restart); and the bar's TimerWidget over it. No run is let end (it
// would announce itself through NotificationService); that is TimerRunsTest's.
ShellRoot {
    id: root
    property int stage: 0
    property int reads: 0
    readonly property string boot: bootFile.text().trim()
    readonly property real seededAt: Date.now()

    FileView {
        id: bootFile
        path: "/proc/sys/kernel/random/boot_id"
        blockLoading: true
        printErrors: false
    }
    // The file a shell before the restart left: five minutes to go. Written before
    // the service is first asked for anything, so it reads this at its start.
    FileView {
        id: seed
        path: Paths.stateDir + "/timer.json"
        atomicWrites: true
        printErrors: false
        onSaved: wait.start()
    }
    // Read back with a FileView whose path is set when wanted: one that has read
    // the file before can keep its old text.
    FileView {
        id: readBack
        path: ""
        blockLoading: true
        printErrors: false
    }
    Loader {
        id: widget
        active: false
        sourceComponent: Component { TimerWidget {} }
    }
    Timer {
        id: wait
        interval: 50
        repeat: true
        onTriggered: root.advance()
    }

    function advance() {
        if (stage === 0) {
            if (!TimerService.loaded) return
            stage = 1
            wait.stop()
            T.eq(TimerService.runs.map(item => item.kind + ":" + item.total), ["timer:300"], "a restart keeps the run")
            T.eq([TimerService.running, TimerService.kind, TimerService.endsAt],
                 [true, "timer", seededAt + 300000], "and shows it")
            T.ok(TimerService.remaining > 290000 && TimerService.remaining <= 300000, "about five minutes left")

            T.eq(TimerService.stop(), true, "the chip's stop")
            T.eq(TimerService.runs, [], "stops it")
            T.eq(TimerService.stop(), false, "nothing running stops nothing")
            T.eq([TimerService.start(60), TimerService.startText("2m"), TimerService.start(0),
                  TimerService.startText("soon")], [true, true, false, false], "started by seconds and by text")
            T.eq(TimerService.runs.map(item => item.kind + ":" + item.total), ["timer:120"], "a new one replaced the old one")
            T.eq(TimerService.describe(), [{ kind: "timer", remaining: 120 }], "`timer get` lists what runs")

            widget.active = true
            const item = widget.item
            T.eq([item.hasData, TimerService.remainingText], [true, "2:00"], "the bar's item shows the timer")
            wait.interval = 100
            wait.start()
            return
        }
        if (stage === 1) {
            // The write lands a turn after the change, asynchronously: read again (a
            // fresh path each time) until it is there, for 3 s at most.
            readBack.path = ""
            readBack.path = Paths.stateDir + "/timer.json"
            let kept = null
            try { kept = JSON.parse(readBack.text()) } catch (error) { kept = null }
            const written = kept !== null && JSON.stringify((kept.runs || []).map(item => item.kind + ":" + item.total)) === '["timer:120"]'
            root.reads += 1
            if (!written && root.reads < 30) return
            stage = 2
            wait.stop()
            T.eq(kept ? [kept.boot, kept.runs.map(item => item.kind + ":" + item.total)] : null, [boot, ["timer:120"]],
                 "timer.json holds what runs, with the boot")
            // Under the session lock the tick waits for the end, not a second.
            T.eq(TimerService.lockedQuiet, false, "unlocked: the tick is a second's")
            LockStateService.locked = true
            T.eq(TimerService.lockedQuiet, true, "locked: quiet")
            T.ok(TimerService.lockedWait > 110000 && TimerService.lockedWait <= 120050,
                 "the wait runs to the end (" + TimerService.lockedWait + " ms)")
            LockStateService.locked = false
            // The screens off (idle) quiet it the same way: nobody sees the countdown.
            LockStateService.screensOff = true
            T.eq(TimerService.lockedQuiet, true, "screens off: quiet too")
            LockStateService.screensOff = false
            T.eq(TimerService.lockedQuiet, false, "and back on, a second's tick again")
            T.ok(TimerService.remaining > 110000 && TimerService.remaining <= 120000,
                 "with what is left read anew (" + TimerService.remaining + " ms)")
            T.eq([TimerService.stopTimer(), TimerService.runs], [true, []], "\"Timer: stop\" stops it")
            T.eq([widget.item.hasData, TimerService.running, TimerService.remainingText], [false, false, ""],
                 "nothing runs: the item hides")
            T.finish("TimerServiceTest")
        }
    }

    Component.onCompleted: {
        const runs = L.withRun([], L.run(seededAt + 300000, 300))
        seed.setText(L.stateText(runs, boot))
    }
}
