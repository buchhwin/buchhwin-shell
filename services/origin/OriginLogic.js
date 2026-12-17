.pragma library

// Where something that appears on its own comes from. A notification or an OSD has nobody to open
// it, so it grows out of the notch on its screen; without a notch there (hidden behind a fullscreen
// window) it appears at its usual place. Pure geometry, so the callers cannot drift apart.

// The notch as it stands, for something that comes out from under it: the collapsed rectangle the
// layout knows, reaching down to the overview's foot while it is open (`state`: the notch's
// `expanded` and the body's `height`). Unit tested.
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
    // No origin, or a screen whose size is not known yet: there is nowhere to put anything (answering
    // anyway would pin the box to the left margin).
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

// The other pair, for a thing on a side (the notch's side tab): a box of `width` x `height` centred
// on `origin` along **y** and `gap` to one side of it; `toLeft` for a thing on the right edge. Its own
// function, as the clamp is against the screen's and the box's height.
function beside(origin, width, height, screenWidth, screenHeight, margin, gap, toLeft) {
    const w = Math.max(0, Number(width) || 0)
    const h = Math.max(0, Number(height) || 0)
    const wide = Math.max(0, Number(screenWidth) || 0)
    const tall = Math.max(0, Number(screenHeight) || 0)
    // Same rule as `under`: a screen of unknown size has nowhere to put anything.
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

// Where a box of `width` x `height` sits without an origin: centred on the bottom edge of the screen.
// Given as a place rather than an anchor, so the surface keeps one pair of anchors for its whole life (a
// mapped layer surface does not reliably take a new anchor).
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

// The same for a box that belongs in the top right corner: the notification popups.
function atTopRight(width, screenWidth, top, margin) {
    const w = Math.max(0, Number(width) || 0)
    const screen = Math.max(0, Number(screenWidth) || 0)
    if (screen <= 0 || w <= 0) return null
    const edge = Math.max(0, Number(margin) || 0)
    return { x: Math.round(Math.max(edge, screen - w - edge)),
             y: Math.round(Math.max(0, Number(top) || 0)) }
}

// How far a box at `target` would travel to sit on `origin`, centre on centre. A popup is drawn at its
// resting place and carried back by this while it appears, so it travels out of the origin.
function offsetTo(origin, target) {
    if (!origin || !target) return { x: 0, y: 0 }
    return { x: Math.round((Number(origin.x) + Number(origin.width) / 2)
                           - (Number(target.x) + Number(target.width) / 2)),
             y: Math.round((Number(origin.y) + Number(origin.height) / 2)
                           - (Number(target.y) + Number(target.height) / 2)) }
}
