import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/arrange/ArrangeLogic.js" as A
import "../../services/LayoutLogic.js" as L

// The geometry behind the grids the shell lays out itself - the control
// center's tiles, the dashboard's cards, the lock screen's blocks - and the
// size of the two panels.
ShellRoot {
    Component.onCompleted: {
        // ---- the control center's own arrangement -------------------------
        // The seven default tiles, three of them wide, in the two-column panel.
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

        // A placed cell carries the size it was really granted, which is what
        // a tile draws for.
        T.eq(sized.cells.map(c => [c.id, c.w, c.h]),
             [["a", 1, 1], ["b", 2, 2], ["c", 1, 1], ["d", 4, 1]],
             "a placed cell says how wide and tall it ended up")
        T.eq(A.gridLayout([g("a", 9, 1)], 2, 210, 10, 40).cells[0].w, 2, "and that is the clamped size")

        // ---- how wide the panel is, in columns -------------------------------
        // Measured against the content width (card minus padding twice). Floored, so
        // a column is never narrower than the metric says, and the last one is reachable.
        T.eq(A.columnsFor(320, 210, 4), 1, "the narrowest panel is a single column")
        T.eq(A.columnsFor(600, 210, 4), 2, "the default panel is two")
        T.eq(A.columnsFor(860, 210, 4), 4, "and the widest reaches the last column")
        T.eq(A.columnsFor(419, 210, 4), 1, "a width that does not pay for a column does not get one")
        T.eq(A.columnsFor(99999, 210, 4), 4, "never more columns than the grid has")
        T.eq(A.columnsFor(0, 210, 4), 1, "nor fewer than one")

        // ---- how wide the panel is, as settings.json keeps it ------------------
        const bounds = { minWidth: 360, maxWidth: 900, width: 640 }
        T.eq(A.panelBox(0, bounds), { width: 640 }, "a panel without a width is its default width")
        T.eq(A.panelBox(700, bounds), { width: 700 }, "a stored width is kept")
        T.eq(A.panelBox(99999, bounds), { width: 900 }, "never wider than it may be")
        T.eq(A.panelBox(10, bounds), { width: 360 }, "nor narrower")
        T.eq(A.panelBox(-5, bounds), { width: 640 }, "nonsense is the default")
        T.eq(A.panelBox("nonsense", { minWidth: 360, maxWidth: 900 }), { width: 360 },
             "and without a default width the narrowest")

        T.finish("arrange")
    }
}
