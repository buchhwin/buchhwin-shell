import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/timer/TimerLogic.js" as L
import qs.services
import qs.shell.widgets

// TimerService itself, in the runner's sandboxed state directory: a timer
// stopped and started, written to timer.json and read back by a service that
// starts after the file was written (the shell restarted); and the bar's
// TimerWidget over it. No run is let end - an end would announce itself
// through NotificationService (pitfall 82); what an end does is
// TimerRunsTest's.
ShellRoot {
    id: root
    property int stage: 0
    readonly property string boot: bootFile.text().trim()
    readonly property real seededAt: Date.now()

    FileView {
        id: bootFile
        path: "/proc/sys/kernel/random/boot_id"
        blockLoading: true
        printErrors: false
    }
    // The file a shell before the restart left: a timer with five minutes
    // to go. Written before the service is first
    // asked for anything, so it reads this at its start.
    FileView {
        id: seed
        path: Paths.stateDir + "/timer.json"
        atomicWrites: true
        printErrors: false
        onSaved: wait.start()
    }
    // Read back with a FileView whose path is set when it is wanted: one that
    // has read the file before can keep its old text (pitfall 91).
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
            T.eq([TimerService.running, TimerService.kind, TimerService.has("timer"), TimerService.endOf("timer")],
                 [true, "timer", true, seededAt + 300000], "and shows it")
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
            // The write a turn after the change.
            stage = 2
            wait.stop()
            readBack.path = Paths.stateDir + "/timer.json"
            const kept = JSON.parse(readBack.text())
            T.eq([kept.boot, kept.runs.map(item => item.kind + ":" + item.total)], [boot, ["timer:120"]],
                 "timer.json holds what runs, with the boot")
            // Under the session lock the tick waits for the end, not a second.
            T.eq(TimerService.lockedQuiet, false, "unlocked: the tick is a second's")
            LockStateService.locked = true
            T.eq(TimerService.lockedQuiet, true, "locked: quiet")
            T.ok(TimerService.lockedWait > 110000 && TimerService.lockedWait <= 120050,
                 "the wait runs to the end (" + TimerService.lockedWait + " ms)")
            LockStateService.locked = false
            T.eq([TimerService.stopTimer(), TimerService.runs], [true, []], "\"Timer: stop\" stops it")
            T.eq([widget.item.hasData, TimerService.running, TimerService.remainingText], [false, false, ""],
                 "nothing runs: the item hides")
            T.finish("TimerServiceTest")
        }
    }

    Component.onCompleted: {
        const runs = L.withRun([], L.run("timer", seededAt + 300000, 300))
        seed.setText(L.stateText(runs, boot))
    }
}
