import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/appearance/DotGlyphLogic.js" as D
import "../../theme/Looks.js" as L
import "../../services/appearance/LookTemplateLogic.js" as Tpl

// The dot-matrix glyphs (services/appearance/DotGlyphLogic.js) and the look
// table (theme/Looks.js) behind them.
ShellRoot {
    Component.onCompleted: {
        T.eq(Object.keys(D.GLYPHS).length, 16, "ten digits, the colon, the point, the dash, the space, the percent and the degree")
        T.ok(Object.keys(D.GLYPHS).every(key => D.GLYPHS[key].length === 7 && D.GLYPHS[key].every(row => row.length === D.GLYPHS[key][0].length && /^[01]+$/.test(row))),
             "every glyph is seven rows of one width, lit or not")
        T.eq([D.glyph("8").cols, D.glyph(":").cols, D.glyph(" ").cols, D.glyph("x").cols], [5, 1, 2, 2], "digits are five wide, the colon one, a space and anything unknown two")
        T.eq([D.drawable("12:48"), D.drawable("-3\u00b0"), D.drawable("79%"), D.drawable("9:05 PM"), D.drawable(""), D.drawable(undefined)],
             [true, true, true, false, false, false], "a time, a temperature and a level are drawable; letters and nothing are not")
        T.eq([D.lit("1", 0, 2), D.lit("1", 0, 0), D.lit(":", 2, 0), D.lit(":", 3, 0), D.lit("0", 3, 2), D.lit("0", 3, 0)],
             [true, false, true, false, false, true], "the dots as the table says: the zero is an open oval")
        const m = D.metrics(14, 0.22)
        T.ok(Math.abs(m.dot * 7 + m.gap * 6 - 14) < 0.001, "seven dots and six gaps make the height")
        T.eq(D.metrics(14, -1).gap > 0 && D.metrics(14, undefined).pitch === m.pitch, true, "a nonsense gap is the normal one")
        T.ok(Math.abs(D.width("12", 14, 0.22) - (5 * m.pitch + m.pitch + 5 * m.pitch - m.gap)) < 0.001, "two digits with one empty column between them")
        T.eq(D.width("", 14, 0.22), 0, "no text, no width")
        T.ok(D.width("1:2", 14, 0.22) < D.width("1 2", 14, 0.22), "the colon is narrower than a space")

        // ---- the looks --------------------------------------------------------
        T.eq([L.look("nothing"), L.look("default"), L.look("neon"), L.look(undefined)], ["nothing", "default", "default", "default"], "an unknown look is the default")
        // Round 20: a look is a palette and a template of starting values.
        T.eq([L.of("nothing").template.digits, L.of("default").template.digits], ["dots", "text"], "Nothing starts with dots, the default with the font")
        T.ok(L.LOOKS.every(name => ["panelDark", "panelLight", "textDark", "textLight", "mutedDark", "mutedLight", "subtleDark", "subtleLight",
                                     "contrastBaseDark", "dangerDark", "dangerLight", "notchText", "template"]
                                    .every(key => L.of(name)[key] !== undefined)), "every look answers every value")
        T.ok(L.of("nothing").template.shellRadius > L.of("default").template.shellRadius, "Nothing starts rounder")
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
        T.finish("DotGlyphTest")
    }
}
