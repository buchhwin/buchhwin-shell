import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/appearance/FlightLogic.js" as F

// The travelling clock's places and progress (services/appearance/FlightLogic.js).
ShellRoot {
    Component.onCompleted: {
        const white = { r: 1, g: 1, b: 1, a: 1 }, ink = { r: 0, g: 0.5, b: 1, a: 0.5 }
        const strip = { x: 300, y: 8, size: 14, color: white }
        const open = { x: 40, y: 30, size: 48, color: ink }

        // Its two ends are exactly the two clocks: the swap at either end is unseen.
        const start = F.between(strip, open, 0), end = F.between(strip, open, 1)
        T.eq([start.x, start.y, start.size], [300, 8, 14], "at 0: the source's place and size")
        T.eq([end.x, end.y, end.size], [40, 30, 48], "at 1: the target's place and size")
        T.eq(end.color, ink, "at 1: the target's ink")
        const half = F.between(strip, open, 0.5)
        T.eq([half.x, half.y, half.size], [170, 19, 31], "half-way: half of each")
        T.eq(half.color, { r: 0.5, g: 0.75, b: 1, a: 0.75 }, "the ink mixes")
        // A spring carries it past its end; the ink stays the target's.
        const over = F.between(strip, open, 1.1)
        T.near(over.x, 14, "past 1: the place overshoots with the shape")
        T.eq(over.color, ink, "past 1: the ink does not")
        // A Qt colour is read by its parts, and handed back as plain numbers.
        T.eq(F.between({ x: 0, y: 0, size: 10, color: Qt.rgba(1, 0, 0, 1) }, null, 0.5).color,
             { r: 1, g: 0, b: 0, a: 1 }, "one place known: that one, its ink plain")
        T.eq(F.between(null, null, 0.3), null, "no place: nowhere")
        T.eq(F.between(strip, open, NaN).x, 300, "no progress: at the source")

        // Weight and let-through: two weights cross over, the alpha mixes.
        const bold = Object.assign({}, strip, { weight: 700, alpha: 0.8 })
        const light = Object.assign({}, open, { weight: 300, alpha: 1 })
        const mid = F.between(bold, light, 0.25)
        T.eq([mid.fromWeight, mid.toWeight, mid.blend], [700, 300, 0.25], "two weights, the target's share")
        T.near(mid.alpha, 0.85, "the let-through mixes")
        T.eq(F.between(bold, light, 1.2).blend, 1, "the cross-over does not overshoot")
        T.eq(F.between(strip, null, 0.5).alpha, 1, "an unsaid let-through is whole")

        // Progress is how far the carrying shape has come.
        T.eq(F.progressOf(164, 164, 640), 0, "the notch's width at its start: 0")
        T.eq(F.progressOf(640, 164, 640), 1, "at its end: 1")
        T.near(F.progressOf(402, 164, 640), 0.5, "half-way open: 0.5")
        T.near(F.progressOf(402, 640, 164), 0.5, "half-way shut: 0.5 (the other way round)")
        T.eq(F.progressOf(700, 164, 640) <= 1.25 && F.progressOf(700, 164, 640) > 1, true, "an overshoot, held at 1.25")
        T.eq(F.progressOf(100, 164, 640), 0, "never before its start")
        T.eq(F.progressOf(300, 300, 300), 1, "nothing to grow: there at once")
        T.eq(F.progressOf(NaN, 164, 640), 1, "no width: there")

        // Landed: the shape at its end and what holds the clock fully shown.
        T.ok(F.landed(640.2, 640, 1), "settled and shown")
        T.ok(!F.landed(630, 640, 1), "still growing")
        T.ok(!F.landed(640, 640, 0.6), "the open notch's content still fading in")
        T.finish("FlightTest")
    }
}
