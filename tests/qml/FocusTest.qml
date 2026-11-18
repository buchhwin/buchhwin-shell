import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/adaptive/FocusLogic.js" as F
import "../../services/notifications/NotificationLogic.js" as N

// Focus mode's Do Not Disturb (services/adaptive/FocusLogic.js): Focus owns
// the one it turns on, and ending Focus turns off only that one. Pure, so it
// runs without the services (NotificationService would reach the session's
// notification server, pitfall 82).
ShellRoot {
    // Do Not Disturb as NotificationService holds it, moved by a list of
    // steps: ["focus", true|false] or ["user", mode]. Each change goes
    // through the same functions the services call, and dndOwner keeps an
    // owner only while on, as setDnd does.
    function play(steps, start) {
        let dnd = Object.assign({ active: false, by: "" }, start || {})
        const apply = change => {
            if (!change) return
            dnd = { active: change.mode !== "off", by: N.dndOwner(change.mode, change.by) }
        }
        for (const step of steps) {
            if (step[0] === "focus") apply(F.dndOnFocus(step[1], dnd.by, dnd.active))
            else apply({ mode: step[1], by: "" })
        }
        return { active: dnd.active, by: dnd.by }
    }

    Component.onCompleted: {
        // ---- starting and ending Focus ---------------------------------------
        T.eq(F.dndOnFocus(true, "", false), { mode: "manual", by: "focus" },
             "Focus finds Do Not Disturb off: it turns it on and owns it")
        T.eq(F.dndOnFocus(false, "focus", true), { mode: "off", by: "" }, "and ending Focus turns it off")
        T.eq(F.dndOnFocus(true, "", true), null, "the user's own stays theirs")
        T.eq(F.dndOnFocus(false, "", true), null, "and ending Focus leaves it on")
        T.eq(F.dndOnFocus(true, "gaming", true), { mode: "manual", by: "focus" },
             "one another owner holds (a mode's, stored before round 20) is taken over")
        T.eq(F.dndOnFocus(false, "focus", false), null, "one that is off already stays off")
        T.eq(F.dndOnFocus(true, "focus", true), null, "Focus's own found on again asks nothing")

        // ---- with the user's own changes in between --------------------------
        T.eq(play([["focus", true], ["user", "manual"], ["focus", false]]), { active: true, by: "" },
             "Do Not Disturb set by hand under Focus is the user's, and ending Focus leaves it on")
        T.eq(play([["focus", true], ["focus", false]], { active: true, by: "" }), { active: true, by: "" },
             "the user's own, on before Focus, outlives it")
        T.eq(play([["focus", true], ["focus", false]]), { active: false, by: "" }, "Focus's own ends with Focus")

        // ---- a restart ---------------------------------------------------------
        T.eq([F.focusRestored("focus", true), F.focusRestored("focus", false), F.focusRestored("", true),
              F.focusRestored("gaming", true)], [true, false, false, false],
             "Focus comes back after a restart only with its own Do Not Disturb still on")
        T.eq(N.dndOwner("manual", F.OWNER), "focus", "and the owner's name is one state.json keeps")

        // Round 20: Focus quiets the motion and gives it back.
        T.eq(F.motionOnFocus(true, "full", ""), { mode: "reduced", saved: "full" }, "entering Focus: Reduced, Full remembered")
        T.eq(F.motionOnFocus(false, "reduced", "full"), { mode: "full", saved: "" }, "leaving it: Full back")
        T.eq(F.motionOnFocus(true, "reduced", ""), { mode: null, saved: "" }, "already Reduced: nothing to set or remember")
        T.eq(F.motionOnFocus(true, "off", ""), { mode: null, saved: "" }, "Off stays Off")
        T.eq(F.motionOnFocus(false, "full", "full"), { mode: null, saved: "" }, "changed meanwhile: the user's choice stays")
        T.eq(F.motionOnFocus(false, "reduced", ""), { mode: null, saved: "" }, "nothing remembered (after a restart): Reduced stays")
        T.finish("FocusTest")
    }
}
