pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "system/WallClockLogic.js" as Logic
import "lock/LockLogic.js" as LockLogic

// The minute every clock shows, and "the wall clock jumped" (a suspend, the time set). Qt's
// timers run on the monotonic clock, which stands still in suspend, and SystemClock does
// nothing on a resume, so clocks could be up to an hour late after a night in suspend.
// One minute clock for the whole shell: everything that shows the time reads `minute`
// instead of a SystemClock of its own. The SystemClocks left bind `enabled` to `ticking`; a
// jump toggles it, which re-arms each from the time now, and `jumped` tells the services that
// keep a day or a fetch time of their own.
// Two ways to hear of a jump: IdleService's swayidle calls kick() right after a resume, and
// each tick compares the wall clock with the step it took (the time being set, no swayidle).
// The lock process runs no swayidle: the desktop shell's kick writes a file in the lock's
// directory, which the lock watches (inotify), so it hears of a resume without waking.
Singleton {
    id: root

    property bool ticking: true
    signal jumped()
    // The current minute (seconds 0), for every binding that shows the time or the day. In the
    // desktop shell it holds while the session is locked or the screens are off and catches up
    // as they come back: nobody sees those clocks then, and each minute would draw a frame on
    // every surface. The lock process never holds it.
    readonly property date minute: shownMinute
    // The minute that goes on under the lock too, for what acts on the time rather than shows
    // it.
    readonly property date now: minuteClock.date
    property date shownMinute
    Binding {
        target: root
        property: "shownMinute"
        value: minuteClock.date
        when: !LockStateService.unseen
        restoreMode: Binding.RestoreNone
    }

    readonly property bool lockProcess: LockLogic.lockProcess(Quickshell)
    // The wall clock at the last tick (or kick), in ms.
    property double lastWall: Date.now()

    function kick() {
        // Before the re-arm: a minute clock re-enabled on a minute it has not shown yet sets
        // its date at once, inside the toggle, and that tick would read the stale time as a
        // jump of its own (a binding loop, `jumped` twice).
        lastWall = Date.now()
        ticking = false
        ticking = true
        // The lock hears of it (kickFile); one written per jump, which is rare.
        if (!lockProcess && LockStateService.runtime.length) kickFile.setText(String(lastWall) + "\n")
        jumped()
    }

    SystemClock {
        id: minuteClock
        precision: SystemClock.Minutes
        enabled: root.ticking
        onDateChanged: root.tick()
    }
    // Two ticks of the minute clock are at most a minute apart on the monotonic clock, so a
    // wall clock that moved much more or went back has jumped (Logic.tickJumped).
    function tick() {
        const now = Date.now()
        const moved = Logic.tickJumped(lastWall, now, 60000)
        lastWall = now
        if (moved) kick()
    }

    // Written by the desktop shell's kick, watched by the lock process. Only a change counts:
    // the file a lock finds at its start is an older jump.
    FileView {
        id: kickFile
        path: LockStateService.runtime.length ? LockStateService.dir + "/clock-jumped" : ""
        watchChanges: root.lockProcess
        printErrors: false
        onFileChanged: {
            reload()
            root.kick()
        }
    }
}
