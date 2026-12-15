import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/arrange/ArrangeLogic.js" as A
import "../../services/LayoutLogic.js" as L

// The geometry behind the grids the shell lays out itself - the control
// center's tiles, the dashboard's cards, the lock screen's blocks - and the
// size of the two panels. (Until round 26 also where a drag would drop.)
ShellRoot {
    Component.onCompleted: {
        // ---- the control center's own arrangement -------------------------
        // The regression guard for replacing its GridLayout: the seven default
        // tiles (the Default profile's since round 26), three of them wide, in
        // the two-column panel.
        const quick = L.quickItems(L.defaultQuick()).map(item => ({ id: item.id, w: item.w, h: item.h }))
        const panel = A.gridLayout(quick, 2, 410, 10, 30)
        T.eq(panel.cells.length, 7, "every default tile is placed")
        T.ok(panel.cells.every(cell => cell.width === 200 || cell.width === 410),
             "a tile is one column or both, never something between")
        T.eq(panel.cells[0].height, 70, "a plain tile is two rows of the panel's grid")
        T.ok(panel.height > 0, "the panel has a height")

        // ---- a grid of sized cells ---------------------------------------
        // Four columns of 100 with gaps of 10 in 430, rows of 40.
        const g = (id, w, h) => ({ id: id, w: w, h: h })
        const sized = A.gridLayout([g("a", 1, 1), g("b", 2, 2), g("c", 1, 1), g("d", 4, 1)], 4, 430, 10, 40)
        T.eq(sized.cells.map(c => [c.id, c.x, c.y, c.width, c.height]),
             [["a", 0, 0, 100, 40], ["b", 110, 0, 210, 90], ["c", 330, 0, 100, 40], ["d", 0, 100, 430, 40]],
             "cells take the columns and rows they ask for, and a full row wraps")
        T.eq(sized.height, 140, "the grid is as tall as its rows, with no gap under the last")

        // Two short cells fit beside one tall cell, one under the other. A
        // shelf packer could only ever put one thing beside a tall neighbour.
        const beside = A.gridLayout([g("tall", 2, 2), g("one", 2, 1), g("two", 2, 1)], 4, 430, 10, 40)
        T.eq(beside.cells.map(c => [c.id, c.x, c.y]),
             [["tall", 0, 0], ["one", 220, 0], ["two", 220, 50]],
             "the second short cell goes under the first, beside the tall one")
        T.eq(beside.height, 90, "and the grid is only two rows tall")
        // A cell slots into a hole an earlier row left open.
        const hole = A.gridLayout([g("a", 3, 1), g("b", 1, 1), g("c", 1, 1)], 4, 430, 10, 40)
        T.eq(hole.cells.map(c => [c.id, c.x, c.y]), [["a", 0, 0], ["b", 330, 0], ["c", 0, 50]],
             "the first free slot wins, scanning top to bottom")
        T.eq(A.gridLayout([g("a", 9, 1)], 2, 210, 10, 40).cells[0].width, 210, "a cell never asks for more columns than there are")
        T.eq(A.gridLayout([g("a", 1, 0)], 2, 210, 10, 40).cells[0].height, 40, "nor for less than one row")
        T.eq(A.gridLayout([], 4, 430, 10, 40), { cells: [], height: 0, rows: 0 }, "an empty grid")
        T.eq(sized.rows, 3, "and the placement says how many rows it took")

        // The rows a layout takes, in steps and with no pixel involved (the
        // shipped dashboards are measured with it).
        T.eq(A.gridRows([g("s", 3, 1), g("m", 1, 1), g("c", 1, 6), g("r", 3, 6)], 4), 7,
             "a cell beside a row's rest packs up, the tall ones side by side")
        T.eq(A.gridRows([g("s", 3, 1), g("m", 1, 1), g("p", 4, 1), g("c", 1, 6), g("r", 3, 6)], 4), 8,
             "and a full row more is one row more")
        T.eq(A.gridRows([], 4), 0, "no cells, no rows")

        // A placed cell carries the size it was really granted, which is what
        // a tile draws for.
        T.eq(sized.cells.map(c => [c.id, c.w, c.h]),
             [["a", 1, 1], ["b", 2, 2], ["c", 1, 1], ["d", 4, 1]],
             "a placed cell says how wide and tall it ended up")
        T.eq(A.gridLayout([g("a", 9, 1)], 2, 210, 10, 40).cells[0].w, 2, "and that is the clamped size")

        // ---- how wide the panel is, in columns -------------------------------
        // Measured against the panel's content width: the card minus its
        // padding twice. Floored, so a column is never narrower than the metric
        // says one is worth - and the last column is reachable, which it was
        // not while the count was rounded.
        T.eq(A.columnsFor(320, 210, 4), 1, "the narrowest panel is a single column")
        T.eq(A.columnsFor(600, 210, 4), 2, "the default panel is two")
        T.eq(A.columnsFor(860, 210, 4), 4, "and the widest reaches the last column")
        T.eq(A.columnsFor(419, 210, 4), 1, "a width that does not pay for a column does not get one")
        T.eq(A.columnsFor(99999, 210, 4), 4, "never more columns than the grid has")
        T.eq(A.columnsFor(0, 210, 4), 1, "nor fewer than one")

        // ---- how big the panel is, as settings.json keeps it ------------------
        const bounds = { minWidth: 360, maxWidth: 900, width: 640, minHeight: 200, room: 800 }
        T.eq(A.panelBox(0, 0, bounds), { width: 640, height: 0 },
             "a panel without a size is its default width and follows its content")
        T.eq(A.panelBox(700, 500, bounds), { width: 700, height: 500 }, "a stored size is kept")
        T.eq(A.panelBox(99999, 99999, bounds), { width: 900, height: 800 },
             "never wider than it may be, nor taller than the room below it")
        T.eq(A.panelBox(10, 10, bounds), { width: 360, height: 200 },
             "nor narrower, nor short enough to empty its own body")
        T.eq(A.panelBox(700, 500, { minWidth: 360, maxWidth: 900, width: 640, minHeight: 200 }),
             { width: 700, height: 500 }, "with no room given the height is only floored")
        // A floor that is taller than the room still wins: a panel with no body
        // is worse than one that runs a little past the bottom.
        T.eq(A.panelBox(700, 500, { minWidth: 360, maxWidth: 900, width: 640, minHeight: 200, room: 100 }).height,
             200, "the floor beats a room too small to hold it")
        T.eq(A.panelBox(-5, -5, bounds), { width: 640, height: 0 }, "nonsense is the default")

        T.finish("arrange")
    }
}
