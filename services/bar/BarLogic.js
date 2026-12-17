.pragma library

// The pieces of pill geometry the surfaces that still carry pills use (shell/bar/Pill.qml, in the
// dock and the band the notch grows into). Pixel values come from theme tokens passed in by the caller.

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

// Padding at the two ends of one bar segment (one item), along the bar. A round cover at an end keeps
// the same gap to the highlight edge as to its side; icon-only items use the smaller padding. `start`
// and `end` because on a vertical bar they are above and below.
function segmentPadding(coverStart, coverEnd, iconOnly, pads) {
    const coverPad = Math.max(0, nonNegative(pads.cover) - nonNegative(pads.highlight))
    const plain = iconOnly ? nonNegative(pads.icon) : nonNegative(pads.text)
    return { start: coverStart ? coverPad : plain, end: coverEnd ? coverPad : plain }
}

// Screen-relative place along the bar that a popup centres on, for an item segment: x on a horizontal
// bar, y on a vertical one (the caller knows which).
function anchorAlong(segmentStart, segmentSize) {
    return Math.round(Number(segmentStart) + nonNegative(segmentSize) / 2)
}

