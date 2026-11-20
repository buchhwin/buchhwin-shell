import Quickshell
import QtQuick
import "Harness.js" as T
import "../../theme/Looks.js" as L
import "../../services/appearance/LookTemplateLogic.js" as Tpl

// The look table (theme/Looks.js) and a look's template. The dot-matrix
// glyph table this test began with went in round 22: the dots are a font.
ShellRoot {
    Component.onCompleted: {
        // ---- the looks --------------------------------------------------------
        T.eq([L.look("nothing"), L.look("default"), L.look("neon"), L.look(undefined)], ["nothing", "default", "default", "default"], "an unknown look is the default")
        // Round 20: a look is a palette and a template of starting values.
        T.eq([L.of("nothing").template.digits, L.of("default").template.digits], ["dots", "text"], "Nothing starts with dots, the default with the font")
        T.ok(L.LOOKS.every(name => ["panelDark", "panelLight", "textDark", "textLight", "mutedDark", "mutedLight", "subtleDark", "subtleLight",
                                     "contrastBaseDark", "dangerDark", "dangerLight", "warningDark", "warningLight", "notchText", "template"]
                                    .every(key => L.of(name)[key] !== undefined)), "every look answers every value")
        T.ok(L.of("nothing").template.shellRadius > L.of("default").template.shellRadius, "Nothing starts rounder")
        // Round 23 (#58): the warning is palette data. Nothing's is its red,
        // Default keeps the amber.
        T.eq([L.of("nothing").warningDark, L.of("nothing").warningLight], [L.of("nothing").dangerDark, L.of("nothing").dangerLight],
             "Nothing warns in its red")
        T.eq([L.of("default").warningDark, L.of("default").warningLight], ["#f2b84b", "#95600e"], "Default in amber")
        T.eq(Tpl.settingsFor("nothing"), { "appearance.look": "nothing", "appearance.digits": "dots", "appearance.labelFont": "mono",
             "appearance.accentInk": true, "appearance.statusColors": "accent", "appearance.shellRadius": 25 }, "a Nothing card writes its template")
        T.eq(Tpl.settingsFor("neon")["appearance.look"], "default", "an unknown look's card is the default's")
        // The migration: what the Nothing look decided becomes its settings, once.
        const old = { appearance: { look: "nothing", shellRadius: 16, accent: "#50e2cb" }, notch: { size: "large" } }
        const moved = Tpl.migrate(old)
        T.eq([moved.appearance.digits, moved.appearance.labelFont, moved.appearance.accentInk, moved.appearance.statusColors, moved.appearance.shellRadius,
              moved.appearance.accent, moved.notch.size], ["dots", "mono", true, "accent", 20, "#50e2cb", "large"], "old Nothing settings keep their face")
        T.eq(old.appearance.digits, undefined, "the tree it was given is left alone")
        T.eq(Tpl.migrate(moved), moved, "once: a tree that says its digits is not moved again")
        T.eq(Tpl.migrate({ appearance: { look: "default" } }).appearance.digits, undefined, "the default look decided nothing to move")
        T.eq(Tpl.migrate({ appearance: { look: "nothing" } }).appearance.shellRadius, 25, "no stored corner: the designed 20 times 1.25")
        T.eq([Tpl.migrate(null), Tpl.migrate([1])], [null, [1]], "anything else passes")
        T.finish("LooksTest")
    }
}
