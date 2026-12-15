.pragma library

// The pieces of the pill bar's geometry the surfaces that still carry pills
// use: the dock (shell/dock), its editor and the band the notch grows into
// (shell/notch/NotchBar.qml). The bar itself, with its styles, positions and
// spots, went in round 26. Pixel values come from theme tokens passed in by
// the caller.

// The screen edges a row of pills can hang from. Top and bottom make it
// horizontal, left and right vertical.
var EDGES = ["top", "bottom", "left", "right"]

function oneOf(value, choices, fallback) {
    return choices.indexOf(value) >= 0 ? value : fallback
}

function edge(value) { return oneOf(value, EDGES, "top") }

// Whether a row of pills runs down the screen rather than across it.
function vertical(value) {
    const side = edge(value)
    return side === "left" || side === "right"
}

function nonNegative(value) {
    const number = Number(value)
    return isFinite(number) && number > 0 ? number : 0
}

// Hover highlight inside the bar: concentric with the bar corners (bar radius
// minus the inset), at most a round end of the highlight itself. Items with a
// round cover at an end get round ends, concentric with the cover.
function highlightRadius(barRadius, inset, highlightHeight, roundEnd) {
    const round = nonNegative(highlightHeight) / 2
    return roundEnd ? round : Math.min(round, nonNegative(nonNegative(barRadius) - nonNegative(inset)))
}

// Separator before each group of a zone: only between visible groups, never
// before the first visible one. `visible` is an array of booleans.
function separators(visible) {
    const result = []
    let seen = false
    for (const shown of (Array.isArray(visible) ? visible : [])) {
        result.push(Boolean(shown) && seen)
        if (shown) seen = true
    }
    return result
}

// Padding at the two ends of one bar segment (one item), along the bar. A
// round cover at an end keeps the same gap to the highlight edge as to its
// side; icon-only items use the smaller padding.
//
// `start` and `end` rather than `left` and `right`: on a vertical bar they are
// above and below, and a name that is wrong half the time is worse than one
// that is abstract.
function segmentPadding(coverStart, coverEnd, iconOnly, pads) {
    const coverPad = Math.max(0, nonNegative(pads.cover) - nonNegative(pads.highlight))
    const plain = iconOnly ? nonNegative(pads.icon) : nonNegative(pads.text)
    return { start: coverStart ? coverPad : plain, end: coverEnd ? coverPad : plain }
}

// Screen-relative place along the bar that a popup centres on, for an item
// segment. x on a horizontal bar, y on a vertical one - the caller knows which
// it is handing over, because it is the one that read the geometry.
function anchorAlong(segmentStart, segmentSize) {
    return Math.round(Number(segmentStart) + nonNegative(segmentSize) / 2)
}

// A zone's pills without the item types in `types` (the readouts a taskbar on
// the same screen shows already, NotchService.dockDuplicatesOn). A pill left
// with nothing goes; with no types the zone is the very list it was.
function withoutTypes(pills, types) {
    const list = Array.isArray(pills) ? pills : []
    if (!Array.isArray(types) || !types.length) return list
    return list.map(pill => Object.assign({}, pill, {
        items: (Array.isArray(pill && pill.items) ? pill.items : []).filter(item => !(item && types.indexOf(item.type) >= 0))
    })).filter(pill => pill.items.length > 0)
}
