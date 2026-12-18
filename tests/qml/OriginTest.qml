import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/origin/OriginLogic.js" as O

// Where a notification and an OSD come from. Both ask the same two functions,
// so the only way they can disagree is if these are wrong.
ShellRoot {
    Component.onCompleted: {
        // A collapsed notch on a 1920 screen: 202 wide, at the top centre.
        const notch = { x: 859, y: 0, width: 202, height: 32 }

        // ---- sitting under it ------------------------------------------------
        T.eq(O.under(notch, 400, 1920, 16, 8), { x: 760, y: 40 },
             "centred on the notch, below it")
        T.eq(O.under(notch, 202, 1920, 16, 8).x, 859, "a box as wide as the notch lines up with it")
        T.eq(O.under(null, 400, 1920, 16, 8), null, "with no notch there is nothing to sit under")
        // A screen whose width is not known yet refuses, instead of answering with
        // the left-hand margin.
        T.eq(O.under(notch, 400, 0, 16, 8), null, "nor before the screen's width is known")
        T.eq(O.under(notch, 0, 1920, 16, 8), null, "nor for a box with no width")

        // ---- where it goes when there is no notch ------------------------------
        T.eq(O.atBottom(300, 60, 1920, 1200, 96, 16), { x: 810, y: 1044 },
             "centred on the bottom edge, one bottom margin up")
        T.eq(O.atBottom(300, 60, 0, 1200, 96, 16), null, "and nothing before the screen is known")
        T.eq(O.atBottom(4000, 60, 1920, 1200, 96, 16).x, 16, "a box wider than the screen starts at the margin")
        T.eq(O.atTopRight(380, 1920, 40, 16), { x: 1524, y: 40 }, "the corner the popups have always used")
        T.eq(O.atTopRight(380, 0, 40, 16), null, "and nothing before the screen is known")
        T.eq(O.atTopRight(4000, 1920, 40, 16).x, 16, "a popup wider than the screen starts at the margin")

        // Pushed back onto the screen rather than hanging off it.
        const corner = { x: 1700, y: 0, width: 200, height: 32 }
        T.eq(O.under(corner, 400, 1920, 16, 8).x, 1920 - 400 - 16,
             "a box that would hang off the right edge stops at the margin")
        const left = { x: 0, y: 0, width: 100, height: 32 }
        T.eq(O.under(left, 400, 1920, 16, 8).x, 16, "and one off the left edge does too")
        T.eq(O.under(notch, 4000, 1920, 16, 8).x, 16,
             "a box wider than the screen starts at the margin rather than off it")

        // ---- travelling out of it ---------------------------------------------
        const card = { x: 760, y: 40, width: 400, height: 120 }
        T.eq(O.offsetTo(notch, card), { x: 0, y: -84 },
             "a box centred under the notch only has to travel up")
        const right = { x: 1520, y: 40, width: 384, height: 120 }
        T.eq(O.offsetTo(notch, right), { x: -752, y: -84 },
             "one at the right edge travels left as well")
        T.eq(O.offsetTo(null, card), { x: 0, y: 0 }, "with no origin it travels nowhere")
        T.eq(O.offsetTo(notch, null), { x: 0, y: 0 }, "and so does nothing at all")
        // The offset carries a box's centre onto the origin's, wherever the box stands.
        const centre = (box, offset) => ({ x: box.x + offset.x + box.width / 2, y: box.y + offset.y + box.height / 2 })
        const notchCentre = { x: notch.x + notch.width / 2, y: notch.y + notch.height / 2 }
        T.eq([centre(card, O.offsetTo(notch, card)), centre(right, O.offsetTo(notch, right))], [notchCentre, notchCentre],
             "the offset is a journey to the notch's centre, not a place")

        // ---- beside, for the notch's tab on a side ------------------------

        const pill = { x: 0, y: 500, width: 40, height: 40 }
        const pastBar = O.beside(pill, 400, 300, 1920, 1080, 8, 8, false)
        T.eq(pastBar.x, 48, "a box beside a left-hand bar starts past it, with the gap")
        T.eq(pastBar.y, 370, "and is centred on the pill along the screen's height")

        const farPill = { x: 1880, y: 500, width: 40, height: 40 }
        const beforeBar = O.beside(farPill, 400, 300, 1920, 1080, 8, 8, true)
        T.eq(beforeBar.x, 1472, "a box beside a right-hand bar sits to the left of it")
        T.eq(beforeBar.y, 370, "centred the same way")

        // Clamped into the screen, top and bottom, the way `under` clamps left
        // and right.
        T.eq(O.beside({ x: 0, y: 0, width: 40, height: 40 }, 400, 300, 1920, 1080, 8, 8, false).y, 8,
             "a pill at the very top does not push the box off the screen")
        T.eq(O.beside({ x: 0, y: 1070, width: 40, height: 40 }, 400, 300, 1920, 1080, 8, 8, false).y, 772,
             "nor one at the very bottom")
        T.eq(O.beside({ x: 0, y: 500, width: 40, height: 40 }, 400, 2000, 1920, 1080, 8, 8, false).y, 8,
             "a box taller than the screen starts at the margin rather than above it")

        // The same refusal `under` has: a screen whose size is not known is
        // not a screen to place anything on.
        T.eq(O.beside(pill, 400, 300, 0, 1080, 8, 8, false), null, "no width, no place")
        T.eq(O.beside(pill, 400, 300, 1920, 0, 8, 8, false), null, "nor before the height is known")
        T.eq(O.beside(null, 400, 300, 1920, 1080, 8, 8, false), null, "and nothing to sit beside is nothing")
        T.eq(O.beside(pill, 0, 300, 1920, 1080, 8, 8, false), null, "a box with no width has no place either")

        // Out from under the notch as it stands: the open overview's foot.
        const collapsed = { x: 867, y: 0, width: 186, height: 34 }
        T.eq(O.notchBody(collapsed, { expanded: false, height: 34 }), collapsed, "collapsed: the rectangle the layout knows")
        T.eq(O.notchBody(collapsed, { expanded: true, height: 172 }), { x: 867, y: 0, width: 186, height: 172 },
             "open: down to the overview's foot, centred as before")
        T.eq(O.under(O.notchBody(collapsed, { expanded: true, height: 172 }), 380, 1920, 16, 8).y, 180,
             "so a popup comes out below the open overview, not over it")
        T.eq(O.notchBody(collapsed, undefined), collapsed, "a notch that has not reported yet")
        T.eq(O.notchBody(null, { expanded: true, height: 172 }), null, "no notch on that screen")

        T.finish("OriginTest")
    }
}
