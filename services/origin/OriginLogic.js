.pragma library

// Where something that appears on its own comes from.
//
// A panel grows out of whatever opened it - ShellPanel has done that for a
// while. A notification and an OSD have nobody to open them, so they grow out
// of the thing they belong to instead: the notch, which is what a notch is
// for. When there is no notch on that screen - another desktop mode, or one
// hidden behind a fullscreen window - they appear where they always did.
//
// Pure geometry, so "where does an OSD sit when the notch is 656 wide on a
// 1920 screen" is a test rather than a screenshot, and so the two callers
// cannot drift apart.

// The notch as it stands, for something that comes out from under it: the
// collapsed rectangle the layout knows, reaching down to the overview's foot
// while the overview is open (`state` is the notch's report: `expanded` and
// the body's `height`). A popup that arrived while the pointer held the
// overview open came out under the collapsed notch - over the middle of the
// open overview. Unit tested.
function notchBody(rect, state) {
    if (!rect) return null
    const height = state && state.expanded === true ? Number(state.height) || 0 : 0
    return height > Number(rect.height) ? Object.assign({}, rect, { height: height }) : rect
}

// Where a box of `width` sits under `origin`: centred on it, `gap` below it,
// and never closer than `margin` to either edge of the screen. Null when there
// is nothing to sit under.
function under(origin, width, screenWidth, margin, gap) {
    const w = Math.max(0, Number(width) || 0)
    const screen = Math.max(0, Number(screenWidth) || 0)
    // No origin, or a screen whose size is not known yet: there is nowhere to
    // put anything, and answering anyway pins the box to the left margin -
    // which is what "the volume bar is in the top left corner" looked like.
    if (!origin || screen <= 0 || w <= 0) return null
    const edge = Math.max(0, Number(margin) || 0)
    const space = Math.max(0, Number(gap) || 0)
    const centre = Number(origin.x) + Number(origin.width) / 2
    // A box wider than the screen has no room to be pushed into, so it starts
    // at the margin rather than at a negative number.
    const room = Math.max(edge, screen - w - edge)
    return { x: Math.round(Math.max(edge, Math.min(room, centre - w / 2))),
             y: Math.round(Number(origin.y) + Number(origin.height) + space) }
}

// The other pair, for a thing on a side (the notch's tab, round 25): a box of
// `width` x `height` centred on `origin` along **y** and `gap` to one side of
// it. `toLeft` puts it on the left, which is what a thing on the right edge
// needs.
//
// Written as its own function rather than by transposing `under`, because the
// clamp has to be against the screen's *height* here and the box's own height,
// and a transposed version of a function whose parameters are called `width`
// and `screenWidth` is a function nobody can read.
function beside(origin, width, height, screenWidth, screenHeight, margin, gap, toLeft) {
    const w = Math.max(0, Number(width) || 0)
    const h = Math.max(0, Number(height) || 0)
    const wide = Math.max(0, Number(screenWidth) || 0)
    const tall = Math.max(0, Number(screenHeight) || 0)
    // Same rule as `under`: a screen whose size is not known yet has nowhere
    // to put anything, and answering anyway pins the box to a margin.
    if (!origin || wide <= 0 || tall <= 0 || w <= 0 || h <= 0) return null
    const edge = Math.max(0, Number(margin) || 0)
    const space = Math.max(0, Number(gap) || 0)
    const centre = Number(origin.y) + Number(origin.height) / 2
    const room = Math.max(edge, tall - h - edge)
    const y = Math.round(Math.max(edge, Math.min(room, centre - h / 2)))
    const x = toLeft
        ? Math.round(Math.max(edge, Number(origin.x) - space - w))
        : Math.round(Math.min(Math.max(edge, wide - w - edge),
                              Number(origin.x) + Number(origin.width) + space))
    return { x: x, y: y }
}

// Where a box of `width` x `height` sits when it has no origin to come out of:
// centred on the bottom edge of the screen, which is where an OSD has always
// been. Given as a place rather than as an anchor, so the surface can keep one
// pair of anchors for its whole life - a layer surface that is already mapped
// does not reliably take a new anchor, which is why the bar remaps itself when
// its own zone changes.
function atBottom(width, height, screenWidth, screenHeight, bottomMargin, edgeMargin) {
    const w = Math.max(0, Number(width) || 0)
    const h = Math.max(0, Number(height) || 0)
    const screen = Math.max(0, Number(screenWidth) || 0)
    const tall = Math.max(0, Number(screenHeight) || 0)
    if (screen <= 0 || tall <= 0 || w <= 0) return null
    const edge = Math.max(0, Number(edgeMargin) || 0)
    const room = Math.max(edge, screen - w - edge)
    return { x: Math.round(Math.max(edge, Math.min(room, (screen - w) / 2))),
             y: Math.round(Math.max(0, tall - h - Math.max(0, Number(bottomMargin) || 0))) }
}

// The same for a box that belongs in a top corner: the notification popups,
// which have always used the right one.
function atTopRight(width, screenWidth, top, margin) {
    const w = Math.max(0, Number(width) || 0)
    const screen = Math.max(0, Number(screenWidth) || 0)
    if (screen <= 0 || w <= 0) return null
    const edge = Math.max(0, Number(margin) || 0)
    return { x: Math.round(Math.max(edge, screen - w - edge)),
             y: Math.round(Math.max(0, Number(top) || 0)) }
}

// How far a box at `target` would have to travel to sit on `origin`, centre on
// centre. A popup is drawn at its resting place and carried back by this while
// it appears, so it travels out of the origin rather than fading in on top of
// it - which is the same motion a panel growing out of a pill makes.
function offsetTo(origin, target) {
    if (!origin || !target) return { x: 0, y: 0 }
    return { x: Math.round((Number(origin.x) + Number(origin.width) / 2)
                           - (Number(target.x) + Number(target.width) / 2)),
             y: Math.round((Number(origin.y) + Number(origin.height) / 2)
                           - (Number(target.y) + Number(target.height) / 2)) }
}
