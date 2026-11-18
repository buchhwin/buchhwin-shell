import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/profile/ProfileLogic.js" as P

// The profile key (Super+Alt+P), from every state it can be pressed in. It
// cycled the five modes until round 20; it cycles the user's profiles now,
// and nothing else switches a profile, so there is nothing automatic for it
// to settle.
ShellRoot {
    readonly property var all: ["default", "buchhwin", "nothing", "studio"]

    Component.onCompleted: {
        // ---- the order ------------------------------------------------------
        T.eq(all.map(name => P.nextProfile(name, all)),
             ["buchhwin", "nothing", "studio", "default"], "each profile leads to the next, and the last wraps")
        T.eq(P.nextProfile("nonsense", all), "default", "an unknown profile starts at the beginning")
        T.eq(P.nextProfile("default", []), "", "and with nothing to cycle through there is no next")
        T.eq(P.nextProfile("default", null), "", "nor with no list at all")
        T.eq(P.nextProfile("a", ["a"]), "a", "one profile leads to itself")
        T.eq(P.nextProfile("a", ["", "a", 3, "b"]), "b", "an entry that is no name is skipped")

        // A whole round twice is the same round: nothing accumulates.
        let current = "default"
        const seen = []
        for (let step = 0; step < all.length * 2; ++step) {
            current = P.nextProfile(current, all)
            seen.push(current)
        }
        T.eq(seen, all.slice(1).concat(all).concat(all.slice(0, 1)), "two rounds, each the same")

        // ---- what the OSD shows --------------------------------------------------
        T.ok(P.profileIcon().length > 0, "a profile has a glyph of its own")

        // ---- naming one ------------------------------------------------------------
        T.eq(P.uniqueName("Work", ["work"]), "work-2", "a second Work gets an id of its own")
        T.eq(P.slug("  "), "profile", "and a name with nothing in it still gives an id")

        T.finish("ProfileTest")
    }
}
