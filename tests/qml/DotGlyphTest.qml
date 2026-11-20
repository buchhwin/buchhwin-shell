import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/appearance/DotGlyphLogic.js" as D

// The dot-matrix glyphs (services/appearance/DotGlyphLogic.js); the looks
// are LooksTest's.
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

        T.finish("DotGlyphTest")
    }
}
