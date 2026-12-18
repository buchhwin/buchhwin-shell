import Quickshell
import QtQuick
import "Harness.js" as T
import "../../shell/components/PanelPlaceLogic.js" as P

// What a panel and a notification popup keep clear of (PanelPlaceLogic,
// ShellPanel's offsets, the popup stack): the bar and the dock beyond it.
// Pure logic: no service, no window.
ShellRoot {
    Component.onCompleted: {
        // ---- the dock's reach -----------------------------------------------
        const bottom = { position: "bottom", shown: true, reach: 56 }
        T.eq(P.dockReach(bottom, "bottom"), 56, "a shown bottom dock reaches in by its reach")
        T.eq(P.dockReach(bottom, "left"), 0, "and not from another edge")
        T.eq(P.dockReach({ position: "bottom", shown: false, reach: 56 }, "bottom"), 0, "a hidden dock keeps nothing clear")
        T.eq(P.dockReach(null, "bottom"), 0, "the dock off: nothing (DockService never asked)")
        T.eq(P.dockReach({ position: "right", shown: true, reach: "x" }, "right"), 0, "no number is no reach")
        // Where the body runs: a floating dock in the middle of a second
        // screen at x 1920 (DockService.bodies are global).
        const span = P.dockSpan({ x: 2720, y: 1130, width: 320, height: 62 }, "bottom", 1920, 0)
        T.eq(span, { from: 800, to: 1120 }, "the body's run along the bottom, on its own screen")
        T.eq(P.dockSpan({ x: 0, y: 400, width: 62, height: 300 }, "left", 0, 0), { from: 400, to: 700 }, "down a side")
        T.eq(P.dockSpan(null, "bottom", 0, 0), null, "no body: no span")
        const floating = Object.assign({ position: "bottom", shown: true, reach: 64 }, span)
        T.eq(P.dockReach(floating, "bottom", 1500, 1880), 0, "a corner beside a floating dock is not under it")
        T.eq(P.dockReach(floating, "bottom", 1000, 1400), 64, "one that comes over it is")
        T.eq(P.dockReach(floating, "bottom"), 64, "without a place along the edge, the whole edge counts")

        // ---- one edge ---------------------------------------------------------
        T.eq(P.edgeClear(-1, 0, 8, 16), 16, "no bar, no dock: the screen margin")
        T.eq(P.edgeClear(40, 0, 8, 16), 48, "a bar alone: its inset and the gap, as before")
        T.eq(P.edgeClear(0, 0, 8, 16), 8, "a bar of nothing still says the gap, as before")
        T.eq(P.edgeClear(-1, 56, 8, 16), 64, "the taskbar alone: above it by the gap (the notification center ended at 1184 of 1200)")
        T.eq(P.edgeClear(-1, 4, 8, 16), 16, "a dock thinner than the margin leaves the margin")
        T.eq(P.edgeClear(40, 56, 8, 16), 104, "a bottom bar with the dock beyond it: both and the gap")

        // ---- popups -----------------------------------------------------------
        // A 1920x1200 screen, a 380 x 300 stack, a gap of 8.
        const above = { x: 1524, y: 852 }       // above a 40 px bottom bar
        T.eq(P.clearOfDock(above, 380, 300, 1920, 1200, null, "bottom", 40, 8), above, "dock off: where the bar put it")
        T.eq(P.clearOfDock(above, 380, 300, 1920, 1200, bottom, "bottom", 40, 8), { x: 1524, y: 796 },
             "a bottom bar with the dock beyond: the stack stands above the dock")
        const corner = { x: 1524, y: 16 }
        T.eq(P.clearOfDock(corner, 380, 300, 1920, 1200, bottom, "top", 40, 8), corner,
             "a stack hanging from the top is not pushed by a bottom dock")
        const tall = { x: 1524, y: 860 }
        T.eq(P.clearOfDock(tall, 380, 300, 1920, 1200, bottom, "top", 40, 8), tall,
             "not even one that reaches it: it would be pushed into the bar")
        const right = { position: "right", shown: true, reach: 64 }
        T.eq(P.clearOfDock(corner, 380, 300, 1920, 1200, right, "top", 40, 8), { x: 1468, y: 16 },
             "the corner stack keeps off a right dock")
        T.eq(P.clearOfDock({ x: 1492, y: 400 }, 380, 300, 1920, 1200, right, "right", 40, 8), { x: 1428, y: 400 },
             "beside a right bar it keeps off the dock beyond the bar")
        const left = { position: "left", shown: true, reach: 64 }
        T.eq(P.clearOfDock({ x: 48, y: 400 }, 380, 300, 1920, 1200, left, "left", 40, 8), { x: 112, y: 400 },
             "beside a left bar too")
        T.eq(P.clearOfDock({ x: 700, y: 60 }, 380, 300, 1920, 1200, left, "top", 40, 8), { x: 700, y: 60 },
             "a stack clear of the dock stays where it is")
        T.eq(P.clearOfDock(null, 380, 300, 1920, 1200, bottom, "bottom", 40, 8), null, "nowhere stays nowhere")
        T.eq(P.clearOfDock(above, 380, 300, 1920, 1200, floating, "bottom", 40, 8), above,
             "the bell's popups at the bar's end stay where they are beside a floating dock in the middle")
        T.eq(P.clearOfDock({ x: 760, y: 852 }, 380, 300, 1920, 1200, floating, "bottom", 40, 8), { x: 760, y: 788 },
             "popups that would come down over it stand above it")

        // ---- the surface ------------------------------------------------------
        // Settings centred on 1920 x 1200 and moved by (100, -50), the pad 56.
        const settings = { x: (1920 - 980) / 2 + 100, y: (1200 - 680) / 2 - 50, width: 980, height: 680 }
        const surface = P.cardSurface(settings, null, 56, 1920, 1200, false)
        T.eq(surface, { x: 514, y: 154, width: 1092, height: 792 }, "the moved card and its pad, where it was moved to")
        T.ok(surface.width * surface.height < 0.4 * 1920 * 1200, "under two fifths of the screen's pixels")
        T.eq(P.cardSurface({ x: 10, y: 1000, width: 300, height: 180 }, null, 56, 1920, 1200, false),
             { x: 0, y: 944, width: 366, height: 256 }, "kept inside the screen")
        T.eq(P.cardSurface({ x: 1500, y: 60, width: 400, height: 500 }, { x: 860, y: 0, width: 200, height: 34 }, 56, 1920, 1200, false),
             { x: 804, y: 0, width: 1116, height: 616 }, "with what it grows out of")
        // Out of the 200 x 34 notch into a 400 x 500 card below it, an easing that peaks at
        // 1.1: the card's bottom overshoots by a tenth of its 526 px way down, its sides by a
        // tenth of theirs (100 each), the top stays at the notch's.
        T.eq(P.cardSurface({ x: 760, y: 0, width: 400, height: 560 }, { x: 860, y: 0, width: 200, height: 34 }, 56, 1920, 1200, false, 0.1),
             { x: 694, y: 0, width: 532, height: 669 }, "and as far as an overshooting open carries the card")
        T.eq(P.cardSurface({ x: 760, y: 0, width: 400, height: 560 }, { x: 860, y: 0, width: 200, height: 34 }, 56, 1920, 1200, false, 0),
             P.cardSurface({ x: 760, y: 0, width: 400, height: 560 }, { x: 860, y: 0, width: 200, height: 34 }, 56, 1920, 1200, false),
             "no overshoot: as before")
        T.eq(P.cardSurface({ x: 1500, y: 60, width: 400, height: 500 }, null, 56, 1920, 1200, true),
             { x: 1444, y: 0, width: 476, height: 1200 }, "or the screen's whole height for a card that changes height")
        T.eq(P.cardSurface({ x: 5.5, y: 7.25, width: 100.2, height: 50 }, null, 0, 1920, 1200, false),
             { x: 5, y: 7, width: 101, height: 51 }, "whole pixels, outwards")

        // ---- out of a pill at the edge ----------------------------------------
        // A panel out of the bar's last pill lines up with the pill's edge.
        T.eq(P.outerClear(16, 16, 6), 6, "out of a pill nearer the edge: as far out as the pill")
        T.eq(P.outerClear(16, 16, 400), 16, "out of one further in: the screen margin, as before")
        T.eq(P.outerClear(16, 16, -1), 16, "out of nothing: as before")
        T.eq(P.outerClear(64, 16, 6), 64, "a dock on that side stays clear, whatever opened the panel")
        T.eq(P.outerClear(16, 16, -0.5), 16, "a negative distance is no origin")

        // ---- a pane beside the card (the dashboard's day pane) -----------------
        // 1920 px, the month card 460 wide out of the notch at 730 (centred on 960), its pane
        // 432 with the gap, 16 clear at either edge.
        const card = x => ({ from: x - 432, to: x + 460 })
        T.eq(P.sideX(730, 460, 0, true, 1920, 16, 16), 730, "no pane: where it was")
        T.eq(card(P.sideX(730, 460, 432, true, 1920, 16, 16)), { from: 514, to: 1406 },
             "centred with its pane: card and pane span 514-1406, around 960 (not 298-1190)")
        T.eq(P.sideX(1400, 460, 432, true, 1920, 16, 16), 1444, "near the right edge: as far right as stays clear")
        T.eq(P.sideX(16, 460, 432, false, 1920, 16, 16), 448, "near the left edge: moved right as far as the pane needs")
        T.eq(P.sideX(800, 460, 432, false, 1920, 16, 16), 800, "placed elsewhere and clear: it stays, the pane at its left")
        T.eq(P.sideX(16, 460, 432, true, 1920, 16, 16), 448, "centred near the left edge: the pane's need wins")

        T.finish("PanelPlaceTest")
    }
}
