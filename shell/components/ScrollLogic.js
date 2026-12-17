.pragma library

// The arithmetic behind ScrollFeel.qml, kept apart so it can be tested without a pointer.
// Qt's Flickable scrolls far less than a browser for the same hand, hence our own distances.

// One wheel detent in Qt's angleDelta (eighths of a degree, 15 degrees a notch).
var NOTCH = 120
// Window the release speed is read from, in ms: several touchpad events, not the swipe's start.
var SAMPLE_WINDOW = 100
// Fingers still this long before lifting meant to stop; a moving stream sends every 8-17 ms.
var REST = 60
// Below this speed, in px/s, a lift is a stop and not a throw.
var FLING_MIN = 150
// A fling slower than this, in px/s, has ended (under a twentieth of a pixel per frame).
var STOP_SPEED = 20
// Positions are reals: this close to a bound counts as at it.
var EPSILON = 0.5

function clamp(value, low, high) {
    return Math.max(low, Math.min(high, value))
}

// Positive towards the end (down, right); angleDelta is positive for scrolling up, hence the sign.
function wheelPixels(angleDelta, perNotch) {
    return -angleDelta / NOTCH * perNotch
}

// Natural scrolling is already in the compositor's sign, so `inverted` is not read here.
function fingerPixels(pixelDelta, factor) {
    return -pixelDelta * factor
}

// Flickable's own bounds; a ListView moves its origin as delegates change size, so it is not just 0.
function range(origin, content, size, startMargin, endMargin) {
    const low = origin - startMargin
    return { low: low, high: Math.max(low, origin + content + endMargin - size) }
}

// A list at its end hands the wheel on to the page around it, as Flickable does.
function hasRoom(position, delta, low, high) {
    if (delta > 0) return position < high - EPSILON
    if (delta < 0) return position > low + EPSILON
    return false
}

// One UI's glide curve (Animations.easing, OutCubic).
function easeOut(progress) {
    const rest = 1 - clamp(progress, 0, 1)
    return 1 - rest * rest * rest
}

function easedAt(from, to, elapsed, duration) {
    if (duration <= 0 || elapsed >= duration) return to
    return from + (to - from) * easeOut(elapsed / duration)
}

// Exponential decay: speed falls by the same share each moment (`decay` is the time constant in ms),
// so the whole fling covers velocity x decay.
function flingOffset(velocity, decay, elapsed) {
    if (decay <= 0) return 0
    return velocity * decay / 1000 * (1 - Math.exp(-elapsed / decay))
}

function flingSpeed(velocity, decay, elapsed) {
    if (decay <= 0) return 0
    return velocity * Math.exp(-elapsed / decay)
}

function flingDistance(velocity, decay) {
    return Math.max(0, decay) / 1000 * velocity
}

function flingDone(velocity, decay, elapsed) {
    return Math.abs(flingSpeed(velocity, decay, elapsed)) < STOP_SPEED
}

// Lift speed in px/s over the last SAMPLE_WINDOW of `{ t, d }` samples, capped at `cap`; nothing if
// the fingers rested, there is too little to measure, or it is too slow to be a throw.
function releaseVelocity(samples, now, cap) {
    if (!samples || samples.length < 2) return 0
    const last = samples[samples.length - 1]
    if (now - last.t > REST) return 0
    const recent = samples.filter(sample => now - sample.t <= SAMPLE_WINDOW)
    if (recent.length < 2) return 0
    const span = recent[recent.length - 1].t - recent[0].t
    if (span <= 0) return 0
    // The first sample only starts the clock.
    let distance = 0
    for (let i = 1; i < recent.length; ++i) distance += recent[i].d
    const velocity = clamp(distance / span * 1000, -cap, cap)
    return Math.abs(velocity) < FLING_MIN ? 0 : velocity
}

// The one sample before the window is kept: it starts the window's clock.
function keepSamples(samples, sample) {
    const kept = samples.filter(old => sample.t - old.t <= SAMPLE_WINDOW * 2)
    kept.push(sample)
    return kept
}

// Simulates a whole swipe for the tests: `steps` events `interval` ms apart, then the lift.
function swipeLands(units, steps, interval, factor, cap, decay) {
    let samples = []
    let moved = 0
    for (let i = 0; i < steps; ++i) {
        const d = fingerPixels(-units / steps, factor)
        moved += d
        samples = keepSamples(samples, { t: i * interval, d: d })
    }
    const velocity = releaseVelocity(samples, (steps - 1) * interval + interval, cap)
    return moved + flingDistance(velocity, decay)
}
