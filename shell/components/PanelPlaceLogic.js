.pragma library

// What panels and notification popups keep clear of: they are Overlay surfaces that ignore every
// reserved zone. `dock` is { position, shown, reach, from, to }, or null while the dock is off.

// Where a dock's body (global coordinates) runs along its edge on this screen: { from, to } or null.
function dockSpan(body, position, screenX, screenY) {
    if (!body || !isFinite(body.x) || !isFinite(body.y) || !(body.width > 0) || !(body.height > 0)) return null
    if (position === "left" || position === "right")
        return { from: body.y - (Number(screenY) || 0), to: body.y - (Number(screenY) || 0) + body.height }
    return { from: body.x - (Number(screenX) || 0), to: body.x - (Number(screenX) || 0) + body.width }
}

// Reach is measured from the dock surface's edge, beyond any bar, so a bar's inset adds to it.
// A dock that does not run beside [low, high] takes nothing, or panels would shrink for it.
function dockReach(dock, edge, low, high) {
    if (!dock || dock.position !== edge || dock.shown !== true) return 0
    if (isFinite(low) && isFinite(high) && isFinite(dock.from) && isFinite(dock.to)
        && (Number(high) <= dock.from || Number(low) >= dock.to)) return 0
    return Math.max(0, Number(dock.reach) || 0)
}

// `barInset` below zero is no bar on that edge; with neither bar nor dock only `margin` applies.
function edgeClear(barInset, dockDepth, gap, margin) {
    const bar = Number(barInset)
    const dock = Math.max(0, Number(dockDepth) || 0)
    const space = Math.max(0, Number(gap) || 0)
    const edge = Math.max(0, Number(margin) || 0)
    if (isFinite(bar) && bar >= 0) return bar + dock + space
    if (dock > 0) return Math.max(edge, dock + space)
    return edge
}

// Only the dock's edge moves the popup. A bottom dock only moves a stack growing up from a bottom
// bar: a stack hanging from the top would be pushed into the bar or the notch.
function clearOfDock(place, width, height, screenWidth, screenHeight, dock, barEdge, barInset, gap) {
    if (!place || !dock) return place
    const w = Math.max(0, Number(width) || 0)
    const h = Math.max(0, Number(height) || 0)
    const bar = String(barEdge)
    const inset = Math.max(0, Number(barInset) || 0)
    const space = Math.max(0, Number(gap) || 0)
    let x = Number(place.x), y = Number(place.y)
    const reach = (edge) => {
        const across = edge === "bottom" ? [x, x + w] : [y, y + h]
        const depth = dockReach(dock, edge, across[0], across[1])
        return depth > 0 ? depth + (bar === edge ? inset : 0) + space : 0
    }
    const bottom = reach("bottom"), left = reach("left"), right = reach("right")
    if (bottom > 0 && bar === "bottom") y = Math.min(y, Number(screenHeight) - h - bottom)
    if (right > 0) x = Math.min(x, Number(screenWidth) - w - right)
    if (left > 0) x = Math.max(x, left)
    if (x === Number(place.x) && y === Number(place.y)) return place
    return { x: Math.round(Math.max(0, x)), y: Math.round(Math.max(0, y)) }
}

// ---- the surface -------------------------------------------------------------
// The layer surface covers the card and its origin, not the screen.
// `pad` leaves room for the shadow and tooltips; `fullHeight` is for a card that changes height.
// `overshoot`: the share of the way from the origin an easing carries the card past its target
// (OutBack about 0.1); each edge goes on beyond it by that share of its own travel.
function cardSurface(card, origin, pad, screenWidth, screenHeight, fullHeight, overshoot) {
    let x0 = card.x, y0 = card.y
    let x1 = card.x + card.width, y1 = card.y + card.height
    if (origin) {
        const over = Math.max(0, Number(overshoot) || 0)
        const past = (to, from) => to + (to - from) * over
        x0 = Math.min(x0, origin.x, past(x0, origin.x))
        y0 = Math.min(y0, origin.y, past(y0, origin.y))
        x1 = Math.max(x1, origin.x + origin.width, past(x1, origin.x + origin.width))
        y1 = Math.max(y1, origin.y + origin.height, past(y1, origin.y + origin.height))
    }
    x0 = Math.max(0, Math.floor(x0 - pad))
    y0 = Math.max(0, Math.floor(y0 - pad))
    x1 = Math.min(screenWidth, Math.ceil(x1 + pad))
    y1 = Math.min(screenHeight, Math.ceil(y1 + pad))
    if (fullHeight) { y0 = 0; y1 = screenHeight }
    return { x: x0, y: y0, width: Math.max(1, x1 - x0), height: Math.max(1, y1 - y0) }
}

// ---- out of a bar's pill ---------------------------------------------------------
// The bar's last pill sits nearer the edge than the screen margin, so a panel out of it may stand
// that far out to line up. `originNear` below zero is no origin.
function outerClear(clear, margin, originNear) {
    const near = Number(originNear)
    if (!isFinite(near) || near < 0 || clear > margin) return clear
    return Math.max(0, Math.min(clear, near))
}

// ---- a pane beside the card ------------------------------------------------------
// Where a card with a pane `side` px wide at its left stands (ShellPanel's placedX); `x` is
// its place without one. A card centred on something (the notch, the screen) moves right by
// half the pane, so the two stand centred as one, no further than `rightClear` from the right
// edge; near the left edge it moves on as far as the pane needs to keep `leftClear`.
function sideX(x, width, side, centred, screenWidth, rightClear, leftClear) {
    if (!(side > 0)) return x
    const moved = centred ? Math.min(screenWidth - width - rightClear, x + side / 2) : x
    return Math.max(moved, Math.min(screenWidth - width, leftClear + side))
}
