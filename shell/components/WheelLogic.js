.pragma library

// Steps for things that move in steps (volume pill, sliders). A step is a distance, not an event:
// a swipe sends 12-41 updates and a high-res wheel eighths of a notch. Only the scroll phase tells
// a touchpad from a wheel (Qt on Wayland gives a notch a pixelDelta too).

// Qt.ScrollPhase values, so plain objects can stand in for events.
var NO_PHASE = 0
var BEGIN = 1
var UPDATE = 2
var END = 3
var MOMENTUM = 4

// One wheel detent in Qt's angleDelta.
var NOTCH = 120
// Finger travel per step, in px: a recorded swipe (184-350 px) makes 4 to 8 steps.
var FINGER_STEP = 40

// `carry` is the previous result (null to start). Returns { steps, remainder, finger }, steps
// positive for up.
function step(carry, phase, angle, pixels, fingerStep) {
    if (phase === BEGIN || phase === END) return { steps: 0, remainder: 0, finger: true }
    const finger = phase === UPDATE || phase === MOMENTUM
    const distance = Number(finger ? pixels : angle) || 0
    const unit = finger ? (fingerStep > 0 ? fingerStep : FINGER_STEP) : NOTCH
    // Angle and pixels are different units: a remainder only carries within one kind.
    let rest = carry && carry.finger === finger ? Number(carry.remainder) || 0 : 0
    if (distance === 0) return { steps: 0, remainder: rest, finger: finger }
    if (rest * distance < 0) rest = 0
    const total = rest + distance
    const steps = total > 0 ? Math.floor(total / unit) : -Math.floor(-total / unit)
    return { steps: steps, remainder: total - steps * unit, finger: finger }
}

// Only a focused slider or one under Ctrl takes the wheel, so a scrolled page leaves the sliders it
// passes alone. A swipe needs Ctrl; its begin and end always go on, every list keeps books on them.
function sliderStep(carry, phase, angle, pixels, focused, ctrl) {
    if (phase === BEGIN || phase === END) return { taken: false, steps: 0, carry: null }
    const finger = phase !== NO_PHASE
    if (!ctrl && !(focused && !finger)) return { taken: false, steps: 0, carry: carry }
    if (!(Number(angle) || 0) && !(finger && (Number(pixels) || 0)))
        return { taken: false, steps: 0, carry: carry }
    const next = step(carry, phase, angle, pixels)
    return { taken: true, steps: next.steps, carry: next }
}
