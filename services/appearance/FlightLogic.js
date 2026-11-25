.pragma library

// The travelling clock (shell/components/ClockFlight.qml): where it stands
// between its two places, and how far a growing shape has carried it. Unit
// tested (FlightTest).

function mix(a, b, t) { return a + (b - a) * t }

function inkOf(color) {
    if (!color || !isFinite(color.r) || !isFinite(color.g) || !isFinite(color.b)) return null
    return { r: color.r, g: color.g, b: color.b, a: isFinite(color.a) ? color.a : 1 }
}

// A place is { x, y, size, color, weight, alpha } (color a Qt color or
// anything with r, g, b, a in 0..1; what comes back holds a plain
// { r, g, b, a }; alpha is the clock's own let-through, 1 when not said).
// Between two of them at `t` (0 the first, 1 the second; a spring may carry
// it past 1 a little, and the clock goes with it). Only one known: that
// one. Neither: null.
function between(from, to, t) {
    if (!from && !to) return null
    if (!from || !to) {
        const only = Object.assign({}, from || to)
        only.color = inkOf(only.color)
        only.alpha = isFinite(only.alpha) ? only.alpha : 1
        only.fromWeight = only.weight
        only.toWeight = only.weight
        only.blend = 1
        return only
    }
    const k = isFinite(t) ? t : 0
    // The ink does not overshoot: a colour past its end is another colour.
    // Plain numbers (r, g, b, a in 0..1): the item makes the colour.
    const c = Math.max(0, Math.min(1, k))
    const a = inkOf(from.color), b = inkOf(to.color)
    const color = a && b ? { r: mix(a.r, b.r, c), g: mix(a.g, b.g, c), b: mix(a.b, b.b, c), a: mix(a.a, b.a, c) }
        : a || b
    // Two clocks of another weight (the notch's bold, the dashboard's light)
    // cross over in place as it travels: `blend` is the target's share.
    const alphaFrom = isFinite(from.alpha) ? from.alpha : 1, alphaTo = isFinite(to.alpha) ? to.alpha : 1
    return { x: mix(from.x, to.x, k), y: mix(from.y, to.y, k), size: Math.max(1, mix(from.size, to.size, k)), color: color,
             alpha: mix(alphaFrom, alphaTo, c), fromWeight: from.weight, toWeight: to.weight, blend: c }
}

// How far a size has come from where it was when the flight began to where
// it is heading: the notch's width as it springs open or shut, so the clock
// moves with the shape that carries it and never runs ahead of its edge.
// The same start and end (nothing to grow): there.
function progressOf(value, start, end) {
    if (!isFinite(value) || !isFinite(start) || !isFinite(end)) return 1
    if (Math.abs(end - start) < 0.5) return 1
    return Math.max(0, Math.min(1.25, (value - start) / (end - start)))
}

// The flight is over once the size has settled at its end and what holds
// the clock at the end is fully there (its content faded in).
function landed(value, end, shownOpacity) {
    return Math.abs(value - end) < 0.5 && shownOpacity >= 0.999
}
