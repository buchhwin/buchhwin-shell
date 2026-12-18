import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/system/WallClockLogic.js" as W
import "../../services/calendar/CalendarLogic.js" as C

// When the wall clock counts as jumped (WallClock.qml re-arms every
// SystemClock then), at a detector's step and at the shared minute's tick,
// and when the calendar's day has changed under it.
ShellRoot {
    property int jumps: 0
    property bool tickInToggle: false
    Connections {
        target: WallClock
        function onJumped() { jumps += 1 }
        // Waiting for a real minute boundary takes longer than a test may.
        function onTickingChanged() { if (tickInToggle && WallClock.ticking) WallClock.tick() }
    }
    Component.onCompleted: {
        const minute = 60000
        const t = 1760000000000
        T.ok(!W.jumped(t, t + minute, minute), "one step on both clocks: no jump")
        T.ok(!W.jumped(t, t + minute + 20000, minute), "a tick 20 s late (a busy moment) is no jump")
        T.ok(!W.jumped(t, t + minute - 400, minute), "an NTP nudge is no jump")
        T.ok(W.jumped(t, t + minute + 8.5 * 3600000, minute), "a night in suspend between two ticks is one")
        T.ok(W.jumped(t, t + minute + 31000, minute), "half a minute more than the step is one")
        T.ok(W.jumped(t, t - 3600000, minute), "the time set back an hour is one")
        // The lock screen's process looks every 5 s; the slack is never below 5 s.
        T.ok(!W.jumped(t, t + 5000 + 4000, 5000), "the 5-s step: 4 s late is no jump")
        T.ok(W.jumped(t, t + 5000 + 6000, 5000), "a suspend of a few seconds is one")

        // The shared minute's own ticks: a minute apart at most, the first after a
        // start or a re-arm sooner.
        T.ok(!W.tickJumped(t, t + minute, minute), "a tick on the minute: no jump")
        T.ok(!W.tickJumped(t, t + 7000, minute), "the first tick after a start, 7 s in: no jump")
        T.ok(!W.tickJumped(t, t + 200, minute), "nor the re-armed clock's tick right after a kick")
        T.ok(!W.tickJumped(t, t + minute + 20000, minute), "a tick 20 s late is no jump")
        T.ok(W.tickJumped(t, t + minute + 8.5 * 3600000, minute), "a night in suspend between two ticks is one")
        T.ok(W.tickJumped(t, t + 3 * minute, minute), "three minutes on the wall clock between two ticks is one")
        T.ok(W.tickJumped(t, t - 3600000, minute), "the time set back an hour is one")
        // The minute itself: this minute, on the minute.
        const shown = WallClock.minute
        T.ok(shown instanceof Date && shown.getSeconds() === 0 && Math.abs(Date.now() - shown.getTime()) < 61000,
             "WallClock.minute is the current minute")
        T.eq(WallClock.minute.getTime(), WallClock.now.getTime(), "unlocked, the shown minute is the one going on")

        // Under the lock the shown minute holds (nobody sees the clocks) and
        // catches up at the unlock; `now` goes on.
        LockStateService.locked = true
        const before = new Date(WallClock.now.getTime() - 5 * minute)
        WallClock.shownMinute = before
        T.eq(WallClock.minute.getTime(), before.getTime(), "locked: the minute holds what it showed")
        T.ok(WallClock.now.getTime() > before.getTime(), "locked: now goes on")
        LockStateService.locked = false
        T.eq(WallClock.minute.getTime(), WallClock.now.getTime(), "unlocked: the minute catches up at once")
        // The screens off for idleness (IdleService) hold it the same way.
        LockStateService.screensOff = true
        WallClock.shownMinute = before
        T.eq([LockStateService.unseen, WallClock.minute.getTime()], [true, before.getTime()], "screens off: the minute holds too")
        LockStateService.screensOff = false
        T.eq(WallClock.minute.getTime(), WallClock.now.getTime(), "screens on: it catches up at once")

        // One kick is one jump. A minute clock re-armed on a minute it has not shown
        // yet ticks inside the kick's toggle (the stand-in does, with the last tick an
        // hour back); that tick must not read the stale time as a jump of its own.
        jumps = 0
        WallClock.lastWall = Date.now() - 3600000
        tickInToggle = true
        WallClock.kick()
        tickInToggle = false
        T.eq(jumps, 1, "a kick after an hour's sleep emits jumped once")
        T.ok(WallClock.ticking, "and the minute clock ticks again")

        // The calendar's day after a jump.
        const evening = new Date(2026, 9, 18, 23, 30)
        const key = C.dayKey(evening)
        T.ok(C.dayChanged(key, new Date(2026, 9, 19, 8, 0)), "lid shut at 23:30, opened at 8:00: a new day")
        T.ok(!C.dayChanged(key, new Date(2026, 9, 18, 23, 55)), "the same evening: the same day")
        T.ok(C.dayChanged("", evening), "no day shown yet counts as changed")
        T.finish("WallClockTest")
    }
}
