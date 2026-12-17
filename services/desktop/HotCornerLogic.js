.pragma library

// The hot corner at the bottom right of a screen: the pointer pushed into the corner for a moment
// opens the control center there, in one column, and leaving it closes it. A dwell
// (Animations.hotCornerDelay), so a pointer passing through opens nothing. Unit tested (HotCornerTest).

// Whether a screen's bottom-right corner is one the pointer can be pushed into: no other screen
// continues past its right or bottom edge there. Screens as Quickshell's ShellScreen gives them (x, y,
// width, height in logical pixels; HyprlandMonitor's geometry reads 0).
function outerCorner(screen, screens) {
    if (!screen) return false
    const right = Number(screen.x) + Number(screen.width)
    const bottom = Number(screen.y) + Number(screen.height)
    const list = Array.isArray(screens) ? screens : Array.from(screens || [])
    return !list.some(other => other && other !== screen && (
        contains(other, right, bottom - 1) || contains(other, right - 1, bottom) || contains(other, right, bottom)))
}

function contains(screen, x, y) {
    const left = Number(screen.x), top = Number(screen.y)
    return x >= left && x < left + Number(screen.width) && y >= top && y < top + Number(screen.height)
}

// Whether a dwell that has run its time opens the panel: the pointer is still in the corner, the
// corner is on, no panel is open and nothing fullscreen covers the screen.
function mayOpen(state) {
    const s = state || {}
    return s.enabled === true && s.hovered === true && s.armed !== false
        && !s.panelOpen && !s.fullscreen
}

// The control center's arguments from the corner of a screen `width` x
// `height` (logical px): on that screen, its bottom right `margin` in from
// the corner, growing out of the corner's square of `size`.
function openArgs(screenName, width, height, size, margin) {
    const w = Number(width), h = Number(height), s = Number(size), m = Number(margin)
    return {
        corner: true,
        onScreen: String(screenName || ""),
        anchorRight: w - m,
        anchorBottom: h - m,
        originX: w - s,
        originY: h - s,
        originWidth: s,
        originHeight: s
    }
}

// A press in the corner's square opens the panel at once: the square is an Overlay input region above
// everything, so a click into the very corner would land on nothing. Not while a panel is open, nor for
// the press that just closed one (Hyprland hands that press on here; `sinceClose`, ms since the last
// panel closed).
var TAP_AFTER_CLOSE_MS = 250
function tapOpens(state) {
    const s = state || {}
    const since = Number(s.sinceClose)
    return s.enabled === true && !s.panelOpen && !s.fullscreen
        && !(isFinite(since) && since >= 0 && since < TAP_AFTER_CLOSE_MS)
}
