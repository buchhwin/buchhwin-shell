import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/desktop/HotCornerLogic.js" as H

// The bottom-right hot corner (round 21): which corners count on a layout of
// screens, when a dwell opens the panel, and where it opens.
ShellRoot {
    Component.onCompleted: {
        const left = { name: "A", x: 0, y: 0, width: 2560, height: 1440 }
        const right = { name: "B", x: 2560, y: 0, width: 2560, height: 1440 }
        T.eq(H.outerCorner(left, [left]), true, "one screen: its corner stops the pointer")
        T.eq(H.outerCorner(left, [left, right]), false, "side by side: the left one's corner is an edge the pointer crosses")
        T.eq(H.outerCorner(right, [left, right]), true, "the right one's is the outer corner")
        const below = { name: "C", x: 0, y: 1440, width: 2560, height: 1440 }
        T.eq(H.outerCorner(left, [left, below]), false, "a screen below continues past the bottom edge")
        T.eq(H.outerCorner(below, [left, below]), true, "and the lower one's corner is outer")
        // A taller neighbour that starts lower down still continues the edge
        // at the corner's height; one that ends above it does not.
        const offset = { name: "D", x: 2560, y: 1000, width: 1920, height: 1080 }
        T.eq(H.outerCorner(left, [left, offset]), false, "a neighbour beside the corner's row takes the pointer")
        const high = { name: "E", x: 2560, y: -1080, width: 1920, height: 1080 }
        T.eq(H.outerCorner(left, [left, high]), true, "one that ends above the corner leaves it a corner")
        T.eq(H.outerCorner(null, [left]), false, "no screen, no corner")

        const ok = { enabled: true, hovered: true, armed: true, panelOpen: false, editing: false, fullscreen: false }
        T.eq(H.mayOpen(ok), true, "on, still in the corner, nothing open: it opens")
        T.eq(H.mayOpen(Object.assign({}, ok, { hovered: false })), false, "the pointer passed through: nothing")
        T.eq(H.mayOpen(Object.assign({}, ok, { enabled: false })), false, "switched off in Settings")
        T.eq(H.mayOpen(Object.assign({}, ok, { panelOpen: true })), false, "another panel is open")
        T.eq(H.mayOpen(Object.assign({}, ok, { editing: true })), false, "the layout editor is open")
        T.eq(H.mayOpen(Object.assign({}, ok, { fullscreen: true })), false, "a fullscreen window covers the screen")
        T.eq(H.mayOpen(Object.assign({}, ok, { armed: false })), false, "not again before the pointer has left the corner")
        T.eq(H.mayOpen({}), false, "nothing known: nothing opens")

        T.eq(H.openArgs("DP-1", 2560, 1440, 4, 16), { corner: true, onScreen: "DP-1", anchorRight: 2544, anchorBottom: 1424,
                                                     originX: 2556, originY: 1436, originWidth: 4, originHeight: 4 },
             "on its screen, a margin in from the corner, grown out of the corner's square")
        // Round 22: a press in the square opens at once, but not the press
        // that has just ended an open panel's grab.
        const tap = { enabled: true, panelOpen: false, editing: false, fullscreen: false, sinceClose: 5000 }
        T.eq(H.tapOpens(tap), true, "a click into the corner opens it")
        T.eq([H.tapOpens(Object.assign({}, tap, { enabled: false })), H.tapOpens(Object.assign({}, tap, { panelOpen: true })),
              H.tapOpens(Object.assign({}, tap, { editing: true })), H.tapOpens(Object.assign({}, tap, { fullscreen: true }))],
             [false, false, false, false], "not off, over a panel, in the editor or under fullscreen")
        T.eq(H.tapOpens(Object.assign({}, tap, { sinceClose: 30 })), false, "the click that closed a panel does not reopen it")
        T.eq(H.tapOpens(Object.assign({}, tap, { sinceClose: H.TAP_AFTER_CLOSE_MS })), true, "a later one does")
        T.eq([H.tapOpens(Object.assign({}, tap, { sinceClose: undefined })), H.tapOpens({})], [true, false],
             "no close known: it opens; nothing known: nothing")

        T.finish("HotCornerTest")
    }
}
