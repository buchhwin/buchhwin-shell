import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/timer/TimerLogic.js" as L
import "../../services/notifications/NotificationLogic.js" as N

// The countdown TimerService keeps (services/timer/TimerLogic.js): kept
// across a restart in timer.json, and what its end does - the notification,
// the shell's own notice through Do Not Disturb, the alarm. Pure; no service
// is started.
ShellRoot {
    Component.onCompleted: {
        // ---- runs -------------------------------------------------------------------
        T.eq([L.kindOf("timer"), L.kindOf(""), L.kindOf(undefined), L.kindOf("focus")], ["timer", "timer", "timer", "timer"],
             "one kind")
        T.eq(L.run("timer", 5000, 25), { kind: "timer", endsAt: 5000, total: 25 }, "a run")
        T.eq([L.run("timer", 0, 5), L.run("timer", 5000, 0), L.run("timer", 5000, L.MAX_SECONDS + 1),
              L.run("timer", NaN, 5)], [null, null, null, null], "no end, no length or past a day is no run")

        const tea = L.run("timer", 9000, 300)
        const runs = L.withRun([], tea)
        T.eq(L.withRun(runs, L.run("timer", 2000, 60)).map(item => item.endsAt), [2000], "a new timer replaces the timer")
        T.eq(L.withoutRun(runs, "timer"), [], "stopped")
        T.ok(L.withoutRun([], "timer").length === 0, "nothing to stop")
        const none = []
        T.ok(L.withoutRun(none, "timer") === none, "the very same list when nothing goes, so no binding runs again")
        T.eq([L.find(runs, "timer").endsAt, L.find([], "timer"), L.find(null, "timer")], [9000, null, null], "found")
        T.eq([L.shown(runs).kind, L.shown([]), L.shown(undefined)], ["timer", null, null], "the one shown")
        T.eq(L.due(runs, 9000).map(item => item.kind), ["timer"], "due by now")
        T.eq(L.due(runs, 100), [], "none before its end")
        T.eq(L.describe(runs, 3000), [{ kind: "timer", remaining: 6 }], "`timer get` lists it with its seconds left")

        // ---- across a restart ----------------------------------------------------------
        const text = L.stateText(runs, "boot-a")
        T.eq(JSON.parse(text), { boot: "boot-a", runs: [{ kind: "timer", endsAt: 9000, total: 300 }] },
             "timer.json: the boot and the runs")
        T.eq(L.restored(text, "boot-a", 3000), runs, "read back in the same boot")
        T.eq(L.restored(JSON.stringify({ boot: "boot-a", runs: [{ kind: "focus", endsAt: 4000, total: 1500 }] }), "boot-a", 3000),
             [], "a kind there is no more is dropped")
        T.eq(L.restored(text, "boot-b", 3000), [], "a reboot ends them")
        T.eq(L.restored(text, "", 3000), [], "and so does a boot that cannot be read")
        T.eq(L.restored(text, "boot-a", 9000 + L.STALE_MS).map(item => item.kind), ["timer"],
             "one that ran out while the shell was away is still there to ring")
        T.eq(L.restored(text, "boot-a", 9001 + L.STALE_MS), [], "unless that was too long ago to be news")
        T.eq([L.restored("", "boot-a", 0), L.restored("{", "boot-a", 0), L.restored("[]", "boot-a", 0),
              L.restored('{"boot":"boot-a","runs":{}}', "boot-a", 0)], [[], [], [], []], "no file, a broken one: none")
        T.eq(L.restored(JSON.stringify({ boot: "x", runs: [{ kind: "tea", endsAt: 5000, total: 5 }, null,
                                                             { kind: "timer", endsAt: 5000, total: 99999999 },
                                                             { kind: "timer", endsAt: 6000, total: 6 },
                                                             { kind: "timer", endsAt: 7000, total: 7 }] }), "x", 0),
             [{ kind: "timer", endsAt: 7000, total: 7 }], "unknown kinds and lengths out, one of a kind - the last")

        // ---- the end ---------------------------------------------------------------------
        T.eq(L.endTexts("timer", 300), { summary: "Timer done", body: "Your timer of 5 minutes has run out" },
             "a timer's words, as before")

        const plan = (popsUp, extra) => L.endActions(Object.assign({ real: true, popsUp: popsUp,
                                                                    sound: true, canNotice: true }, extra || {}))
        T.eq(plan(true), { send: true, notice: false, sound: true },
             "it pops up anyway: the notification as always, and the alarm")
        T.eq(plan(false), { send: true, notice: true, sound: true },
             "held back by Do Not Disturb: in the history still, and the shell's own notice says it")
        T.eq(plan(false, { sound: false }), { send: true, notice: true, sound: false }, "the alarm only with its setting")
        T.eq(plan(false, { canNotice: false }), { send: true, notice: false, sound: true },
             "a shell without the notices: the notification alone, as before")
        T.eq(plan(true, { real: false }), { send: false, notice: true, sound: false },
             "nested: nothing sent, nothing played on the host's speakers, the notice stands in")

        // What NotificationService decides for the timer's urgent notification,
        // which `popsUp` is: the manual Do Not Disturb holds it back, a
        // timed one lets it through.
        const urgent = state => N.shouldPopup(state, true)
        T.eq([urgent({ suppressed: false, dndMode: "off" }),
              urgent({ suppressed: true, dndMode: "manual" }),
              urgent({ suppressed: true, dndMode: "1h" })], [true, false, true],
             "the manual Do Not Disturb is the one the notice is for")

        T.eq(L.notifyCommand(L.endTexts("timer", 300)),
             ["notify-send", "--app-name=Timer", "--icon=alarm-symbolic", "--urgency=critical",
              "--", "Timer done", "Your timer of 5 minutes has run out"],
             "the notification, urgent")
        T.eq([L.announceStep(true, true), L.announceStep(true, false), L.announceStep(false, true),
              L.announceStep(false, false)], ["now", "wait", "none", "none"],
             "an end at the start waits for the Do Not Disturb read back; the lock screen announces nothing")

        T.eq(L.soundCommand(), ["timeout", "15", "pw-play", "--media-role", "Notification",
                                "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"],
             "the alarm through pw-play, bounded")
        T.eq(L.soundCommand(L.ALARM_SOUND)[5], L.ALARM_SOUND, "the freedesktop alarm clock")

        T.finish("TimerRunsTest")
    }
}
