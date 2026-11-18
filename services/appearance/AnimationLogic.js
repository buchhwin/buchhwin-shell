.pragma library

// The pace of the session, shared by both halves of it: the shell's own
// motion (theme/Animations.qml) and the compositor's (services/hypr/
// HyprAnimations.js). One setting, one place, or the desktop moves at two
// rhythms at once.
//
// The slider runs from half speed to double. Beyond that the old range only
// ever produced complaints in both directions - a 0.25x session that felt
// broken, a 3x session that the floors had to hold back anyway.
var SPEED_MIN = 0.5
var SPEED_MAX = 2

function speed(value) {
    const pace = Number(value)
    if (!isFinite(pace) || pace <= 0) return 1
    return Math.min(SPEED_MAX, Math.max(SPEED_MIN, pace))
}

// What "1x" plays at. The session was tuned at 1.5x and that is the pace
// that feels normal, so the slider's 1 now means the
// designed durations played 1.5 times as fast, on both sides of the session.
// The tables keep their designed numbers; this is the one place that moves
// them, and 1 here is the way back.
var BASE_PACE = 1.5

// The setting (the slider, 0.5-2) as the multiplier the animations play at.
function pace(value) {
    return speed(value) * BASE_PACE
}

// A multiplier kept sane: the slider's whole range at the base pace, and
// nonsense is the base itself.
function rate(value) {
    const r = Number(value)
    if (!isFinite(r) || r <= 0) return 1
    return Math.min(SPEED_MAX * BASE_PACE, Math.max(SPEED_MIN, r))
}

// A floor for anything that travels: six frames at 60 Hz. Below it a motion
// stops being one picture after another. The old second floor - four fifths
// of the designed duration - froze every travelling motion from 1.25x up,
// so the top half of the slider only ever reached hover tints; with the range
// ending at 2x this one floor is enough.
var FLOOR_MS = 100

// Hyprland counts its `speed` in deciseconds, so the same six frames are 1.
var FLOOR_SPEED = 1

// A duration, scaled and then floored. `base` is the designed duration at 1x.
// The floor is capped at the base, so a motion that was always shorter is not
// lengthened by it. `moving` is false in Reduced and Off, where shortness is
// the point.
function travel(base, factor, moving) {
    const scaled = Math.round(base * factor)
    if (!moving) return scaled
    return Math.max(scaled, Math.min(base, FLOOR_MS))
}

// The same, for a compositor speed (larger is slower).
function travelSpeed(base, factor, moving) {
    const scaled = base * factor
    if (!moving) return scaled
    return Math.max(scaled, Math.min(base, FLOOR_SPEED))
}

// ---- springs ---------------------------------------------------------------
// Movement follows springs rather than durations: a spring has no length to
// get wrong, it settles where it is sent and can be interrupted mid-way
// without a jump. Three of them, in the Material 3 sense of "spatial":
// fast for small controls, default for most things that move, slow for large
// surfaces. Tints and fades stay timed.
//
// QML's SpringAnimation, and the same shape for Hyprland's Lua curves. A
// spring ignores any duration, so the speed setting scales the spring itself:
// stiffness by s² and damping by s is the same motion played s times as fast
// - the damping ratio, and with it the amount of overshoot, stays the same.
var SPRINGS = {
    fast: { spring: 7, damping: 0.5 },
    standard: { spring: 4.5, damping: 0.42 },
    slow: { spring: 2.8, damping: 0.34 },
    // The notch's shape: a little push, like the Dynamic Island, without the
    // ring-out 0.3 had (shell/notch/NotchValue.qml).
    notch: { spring: 5, damping: 0.5 }
}

// ---- presets ---------------------------------------------------------------
// The character of the motion, on both sides of the session: how stiff the
// springs are and how hard they are damped, how long the timed animations
// take (`lengths`, a factor on every duration), and how far a window pops in. `balanced` is the table as written -
// the session as it was tuned; `snappy` is stiffer, firmer and shorter;
// `bouncy` softens the damping so a window, a knob and the notch overshoot
// and settle; `smooth` is soft, firm and unhurried. The effects springs (the
// fades) stay critically damped in every preset: a cross-fade has nothing to
// overshoot. The pace slider scales whichever preset is on, as before.
var PRESETS = {
    balanced: { stiffness: 1, damping: 1, lengths: 1, popin: 87 },
    snappy: { stiffness: 1.6, damping: 1.3, lengths: 0.8, popin: 92 },
    bouncy: { stiffness: 0.9, damping: 0.62, lengths: 1, popin: 80 },
    smooth: { stiffness: 0.6, damping: 0.85, lengths: 1.3, popin: 75 }
}
var PRESET_NAMES = ["balanced", "snappy", "bouncy", "smooth"]

function preset(value) {
    return PRESETS[value] !== undefined ? value : "balanced"
}

function presetOf(value) {
    return PRESETS[preset(value)]
}

// How a window comes and goes, and how workspaces change, as Hyprland names
// the styles. "bouncy" is a pop-in on the bouncy spring, from further away -
// the one way to have windows overshoot: the animation style is the shell's
// own panels', not the windows' (round 20, the user: bouncy belongs to our
// popups and Settings, not to every app that opens).
var WINDOW_STYLES = ["popin", "slide", "gnomed", "bouncy"]
// "bouncy" is a slide on the bouncy spring, whatever the preset is - the one
// way to have workspaces overshoot (HyprAnimations.curves).
var WORKSPACE_STYLES = ["slide", "slidefade", "fade", "bouncy"]

function windowStyle(value) {
    return WINDOW_STYLES.indexOf(value) >= 0 ? value : "popin"
}

function workspaceStyle(value) {
    return WORKSPACE_STYLES.indexOf(value) >= 0 ? value : "slide"
}

// The window style as Hyprland names it: a bouncy window pops in further.
function windowHyprStyle(value) {
    const style = windowStyle(value)
    if (style === "bouncy") return "popin " + PRESETS.bouncy.popin + "%"
    return style === "popin" ? "popin " + PRESETS.balanced.popin + "%" : style
}

// The style as Hyprland names it: a bouncy change is a slide.
function workspaceHyprStyle(value) {
    const style = workspaceStyle(value)
    return style === "bouncy" ? "slide" : style
}

// { spring, damping, mass, epsilon } for SpringAnimation at a pace, in a
// preset (balanced when none is named).
function spring(kind, pace, presetName) {
    const base = SPRINGS[kind] || SPRINGS.standard
    const shape = presetOf(presetName)
    const s = rate(pace)
    return { spring: Math.round(base.spring * shape.stiffness * s * s * 100) / 100,
             damping: Math.min(1, Math.round(base.damping * shape.damping * s * 100) / 100),
             mass: 1, epsilon: 0.25 }
}

// A Hyprland spring in a preset: the spatial family takes the preset's
// stiffness and damping, the effects family stays as written.
function presetSpring(curve, presetName) {
    const shape = presetOf(presetName)
    if (curve.name.indexOf("Spatial") < 0 && curve.name !== "buchhwinWorkspace") return curve
    return { name: curve.name, mass: curve.mass,
             stiffness: Math.round(curve.stiffness * shape.stiffness * 10) / 10,
             dampening: Math.round(curve.dampening * shape.damping * 10) / 10 }
}

// A Hyprland spring curve at a scale (the same rule, in its own units).
function scaleSpring(curve, scale) {
    const s = Number(scale) > 0 ? Number(scale) : 1
    return { name: curve.name, mass: curve.mass,
             stiffness: Math.round(curve.stiffness * s * s * 10) / 10,
             dampening: Math.round(curve.dampening * s * 10) / 10 }
}

// ---- the modes, and the one that stopped meaning anything -----------------

// Fast and Normal differed in exactly two numbers: a duration factor of 1
// against 1.25, and the notch spring. Everything else - whether movement
// happens at all, whether a dragged window interpolates, whether the
// compositor animates - was identical. Since the speed setting arrived, "Fast
// at 0.8x" and "Normal at 1x" are the same session, so the two were a choice
// between a thing and itself.
//
// Reduced and Off are not like that. They turn *movement* off and keep the
// fades, and Reduced stops a dragged or resized window following the pointer.
// No pace can say that. So: Full, Reduced, Off, and the slider carries the
// pace it was built to carry.
var MODES = ["full", "reduced", "off"]

// What a stored value means now. `fast` and `normal` are what sessions written
// before this have; anything unknown is Full, the same way an unknown theme is
// dark.
function mode(value) {
    if (value === "off" || value === "reduced") return value
    return "full"
}


