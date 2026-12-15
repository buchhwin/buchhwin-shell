.pragma library

// Pure geometry for the grids the shell lays out itself: the control
// center's tiles, the dashboard's cards and the lock screen's blocks
// (shell/components/ArrangeArea.qml), and the size of the two panels.
// The grids place their cells themselves instead of leaving it to a
// GridLayout, which owns its children's geometry and cannot let them glide.
//
// Until round 26 the cells were arranged by dragging, and this file also
// answered where a drop would land; what each surface shows is the profile's
// stored list since then, read and never edited.
//
// Everything is plain data: a cell going in is { id, w, h }, a cell coming
// out is { id, w, h, x, y, width, height }. No QML, no units beyond the
// pixels the caller passes in.

// ---- the grid -------------------------------------------------------------

// A cell's width in columns, never wider than the grid.
function clampSpan(span, columns) {
    const wanted = Math.round(Number(span) || 1)
    return Math.max(1, Math.min(Math.max(1, columns), wanted))
}

// A grid every cell claims a piece of: `w` columns wide and `h` rows tall.
// Cells are placed in order, each in the first free slot found scanning top to
// bottom and left to right - so a cell two rows tall leaves room beside it for
// two one-row cells, one under the other, instead of wasting the second row.
// A shelf packer, which is what this was first, could only ever put one thing
// beside a tall neighbour.
//
// The order of the list is what decides the layout.
function gridLayout(cells, columns, width, gap, unit) {
    const list = cells || []
    const count = Math.max(1, Math.round(columns) || 1)
    const space = Math.max(0, Number(gap) || 0)
    const total = Math.max(0, Number(width) || 0)
    const step = Math.max(1, Number(unit) || 1)
    const column = count > 0 ? (total - space * (count - 1)) / count : total
    // One entry per grid row, each a list of booleans as wide as the grid.
    const taken = []
    const rowAt = index => {
        while (taken.length <= index) taken.push(new Array(count).fill(false))
        return taken[index]
    }
    const fits = (col, row, w, h) => {
        if (col + w > count) return false
        for (let r = row; r < row + h; ++r)
            for (let c = col; c < col + w; ++c)
                if (rowAt(r)[c]) return false
        return true
    }
    const claim = (col, row, w, h) => {
        for (let r = row; r < row + h; ++r)
            for (let c = col; c < col + w; ++c) rowAt(r)[c] = true
    }
    const placed = []
    let rows = 0
    for (const cell of list) {
        const w = clampSpan(cell.w, count)
        const h = Math.max(1, Math.round(Number(cell.h) || 1))
        let row = 0
        let col = 0
        // The scan always terminates: a row of its own always fits.
        for (;; ++row) {
            let found = -1
            for (let c = 0; c + w <= count; ++c) {
                if (fits(c, row, w, h)) { found = c; break }
            }
            if (found >= 0) { col = found; break }
        }
        claim(col, row, w, h)
        rows = Math.max(rows, row + h)
        placed.push({
            id: cell.id,
            // The size as it was granted, not as it was asked for: what a
            // cell draws for (FitLogic.fitClass) is the room it really has.
            w: w,
            h: h,
            x: col * (column + space),
            y: row * (step + space),
            width: column * w + space * (w - 1),
            height: step * h + space * (h - 1)
        })
    }
    return { cells: placed, height: rows > 0 ? rows * step + space * (rows - 1) : 0, rows: rows }
}

// How many rows a list of sized cells packs into - the same packing as
// gridLayout, with no pixel in the sum (BuiltinProfileTest measures the
// shipped dashboards with it; until round 26 the launcher's arranged grid
// sized its rows from it).
function gridRows(cells, columns) {
    return gridLayout(cells, columns, 0, 0, 1).rows
}

// ---- the size of the surface itself ---------------------------------------
// The control center and the dashboard keep a size of their own, so the
// arithmetic lives with their grids rather than in either one's catalogue.

function clamp(value, low, high) {
    return Math.max(low, Math.min(high, value))
}

// A panel's own size, as settings.json keeps it (it was dragged from the
// panel's corner until round 26).
//
// `bounds` carries what the surface knows and this file cannot: minWidth,
// maxWidth and the default width, a minHeight that keeps the body from
// collapsing, and `room` - what is really left below the panel's top edge.
//
// The height used to be a bare floor with no ceiling and no floor worth the
// name. Dragged past the bottom of the screen it was stored as given: the card
// stopped growing where the room ended, and the grip on its bottom corner
// walked off the display and could not be reached again. Dragged small it went
// to 72, at which the body computed a negative height and clamped to nothing -
// the whole panel, every page of it, became empty and stayed empty across
// restarts. Both ends are real clamps now. A height of 0 still means "follow
// the content", which is what a panel without a stored size does.
function panelBox(wantedWidth, wantedHeight, bounds) {
    const b = bounds || {}
    const minWidth = Math.max(1, Number(b.minWidth) || 1)
    const maxWidth = Math.max(minWidth, Number(b.maxWidth) || minWidth)
    const asked = Number(wantedWidth) > 0 ? Number(wantedWidth) : Number(b.width) || minWidth
    const width = clamp(Math.round(asked), minWidth, maxWidth)
    const minHeight = Math.max(1, Number(b.minHeight) || 1)
    const room = Number(b.room) > 0 ? Math.round(Number(b.room)) : 0
    const maxHeight = room > 0 ? Math.max(minHeight, room) : 0
    const wanted = Number(wantedHeight) > 0 ? Math.round(Number(wantedHeight)) : 0
    const height = wanted <= 0 ? 0
        : maxHeight > 0 ? clamp(wanted, minHeight, maxHeight) : Math.max(minHeight, wanted)
    return { width: width, height: height }
}

// How many grid columns a panel of that width is worth. Floored, not rounded:
// rounding up handed out a column the width did not pay for, so every column
// came out narrower than the metric says one is worth.
function columnsFor(width, cell, most) {
    const step = Math.max(1, Number(cell) || 1)
    const top = Math.max(1, Math.round(Number(most) || 1))
    return Math.max(1, Math.min(top, Math.floor(Number(width) / step)))
}
