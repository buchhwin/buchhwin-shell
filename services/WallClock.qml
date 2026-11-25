pragma Singleton
import Quickshell
import QtQuick
import "system/WallClockLogic.js" as Logic
import "lock/LockLogic.js" as LockLogic

// The minute every clock shows, and "the wall clock jumped": after a
// suspend, and when the time is set. Qt's timers run on the monotonic clock,
// which stands still while the machine sleeps, and Quickshell's SystemClock
// arms one timer for its next boundary and does nothing on a resume (0.3.x).
// After a night in suspend an hour clock ticked up to 59 minutes late and a
// minute clock up to one: yesterday's "today" in the calendar and the clock's
// event hint, the forecast of the evening before, the lock screen showing the
// time the lid was shut.
//
// One minute clock for the whole shell (round 23): the clocks, the date and
// day widgets, the notch's strip, overview and day page, the lock face, the
// event lists and the night light's schedule read `minute` instead of a
// SystemClock each - some dozen timers, each armed for the same boundary,
// and a detector of its own at another phase. The SystemClocks left (an hour
// clock, the ones that run only while their panel is shown) bind `enabled`
// to `ticking`. A jump turns it off and on again, which arms each clock -
// this one too - anew from the time it is now, and `jumped` tells the
// services that keep a day or a fetch time of their own.
//
// Two ways to hear of one. IdleService's swayidle calls kick() right after a
// resume. And the minute's own tick compares the wall clock with the step it
// took: that catches the time being set and a session without swayidle. The
// lock screen's process, which runs no swayidle of its own and is the first
// thing a resume shows, looks every 5 s on a timer of its own.
Singleton {
    id: root

    property bool ticking: true
    signal jumped()
    // The current minute (seconds 0), for every binding that shows the time
    // or the day: it changes once a minute, on the minute. In the desktop
    // shell it holds while the session is locked (LockStateService) and
    // catches up as the lock goes: nobody sees those clocks then, and each
    // minute drew a frame in every surface that shows one (the notch's strip
    // on each screen, clock and date widgets). The lock screen's own process
    // never holds it.
    readonly property date minute: shownMinute
    // The minute that goes on under the lock too, for what acts on the time
    // rather than shows it (NightLightService's schedule).
    readonly property date now: minuteClock.date
    property date shownMinute
    Binding {
        target: root
        property: "shownMinute"
        value: minuteClock.date
        when: !LockStateService.locked
        restoreMode: Binding.RestoreNone
    }

    readonly property bool lockProcess: LockLogic.lockProcess(Quickshell)
    // The wall clock at the last tick (or kick), in ms.
    property double lastWall: Date.now()

    function kick() {
        // Before the re-arm: a minute clock re-enabled on a minute it has not
        // shown yet (after a resume) sets its date at once, inside the
        // toggle, and that tick read the stale time as a jump of its own -
        // a second kick within the `enabled` binding (a binding loop) and
        // `jumped` twice.
        lastWall = Date.now()
        ticking = false
        ticking = true
        // A full step from now: the tick due soon would otherwise read the
        // short way since the kick as a jump of its own.
        if (lockProcess) detector.restart()
        jumped()
    }

    SystemClock {
        id: minuteClock
        precision: SystemClock.Minutes
        enabled: root.ticking
        onDateChanged: root.tick()
    }
    // Two ticks of the minute clock are a minute apart on the monotonic
    // clock at most (the first after a start or a kick comes sooner), so a
    // wall clock that moved much more (a suspend in between) or went back
    // has jumped (Logic.tickJumped).
    function tick() {
        if (lockProcess) return
        const now = Date.now()
        const moved = Logic.tickJumped(lastWall, now, 60000)
        lastWall = now
        if (moved) kick()
    }

    Timer {
        id: detector
        interval: 5000
        repeat: true
        running: root.lockProcess
        onTriggered: {
            const now = Date.now()
            const moved = Logic.jumped(root.lastWall, now, interval)
            root.lastWall = now
            if (moved) root.kick()
        }
    }
}
