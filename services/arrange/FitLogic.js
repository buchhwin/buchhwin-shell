.pragma library

// What a cell of a given size should draw, for the surfaces with sized tiles: the control center,
// the dashboard and the notch. A smaller cell shows *something else*, not a clipped part of the big one.
// Two questions: which shape (grid steps: one column stacks, two or more go side by side; `fitClass`)
// and how much fits (pixels, as a row is 30 px in the control center and 64 px in the dashboard;
// `rowsFor`). Nothing here is stored: a class is derived from the cell the packer granted, every time.

function step(value, fallback) {
    const number = Math.round(Number(value))
    return isFinite(number) && number >= 1 ? number : fallback
}

// The shape of a cell `w` columns wide and `h` rows tall.
//
//   icon   1x1      a glyph and one value, nothing else fits
//   small  1x2-3    the glyph, a name and a value, stacked
//   wide   2+x1-2   the same parts in a row, because there is width but no
//                   height - a short wide cell is the one shape a stack
//                   cannot serve at all
//   tall   1x4+     the full stacked form: a list, a forecast, controls
//   large  2+x3+    both, so everything a tile has to say
//
// Anything unreadable is `small`, which is what a tile starts as and the only
// answer that is wrong in no direction.
function fitClass(w, h) {
    const across = step(w, 0)
    const down = step(h, 0)
    if (across < 1 || down < 1) return "small"
    if (across === 1) {
        if (down === 1) return "icon"
        return down <= 3 ? "small" : "tall"
    }
    return down <= 2 ? "wide" : "large"
}

// The size name a widget understands (WidgetBase.sizeClass) for a cell of this many **pixels**: a
// widget's ladder is a width ladder (longer text in bigger type), so height only lifts a cell off
// `icon`, and one column is 175 px on the notch but 420 on the dashboard. The thresholds are about text:
// roughly a glyph, a glyph and a value, a name in front of it, and a detail line after it.
var WIDGET_ICON_WIDTH = 120
var WIDGET_SMALL_WIDTH = 260
var WIDGET_MEDIUM_WIDTH = 400
var WIDGET_MIN_HEIGHT = 26

// `expanded` is deliberately never produced: it is the bar's pill display,
// not a shape a grid cell can have.
function widgetSize(width, height) {
    const across = Number(width)
    const down = Number(height)
    if (!isFinite(across) || across <= 0) return "small"
    if (isFinite(down) && down > 0 && down < WIDGET_MIN_HEIGHT) return "icon"
    if (across < WIDGET_ICON_WIDTH) return "icon"
    if (across < WIDGET_SMALL_WIDTH) return "small"
    if (across < WIDGET_MEDIUM_WIDTH) return "medium"
    return "large"
}

// How many rows of `rowHeight` fit in `height`, with `gap` between them, never fewer than one: a
// cut-off line says more than an empty field.
function rowsFor(height, rowHeight, gap) {
    const room = Number(height)
    const row = Number(rowHeight)
    const space = Number(gap) || 0
    if (!isFinite(room) || !isFinite(row) || row <= 0) return 1
    return Math.max(1, Math.floor((room + space) / (row + space)))
}

// The smallest cell a tile may be pulled to. A catalogue entry says so with
// `minW`/`minH`; most do not, and one step in each direction is the answer for
// them. A media player at 1x1 is not a smaller player, it is not a player.
function minSize(entry) {
    const found = entry || {}
    return { w: step(found.minW, 1), h: step(found.minH, 1) }
}
