.pragma library

// The pace of the session, shared by the shell's own motion (theme/Animations.qml) and the
// compositor's (services/hypr/HyprAnimations.js): one number, one place, one rhythm. The pace is
// BASE_PACE; the range bounds a multiplier (`rate`).
var SPEED_MIN = 0.5
var SPEED_MAX = 2

// What the session plays at: the designed durations 1.5 times as fast, on both sides. The tables
// keep their designed numbers; this is the one place that moves them.
var BASE_PACE = 1.5

// A multiplier kept sane: half to double the base pace, and nonsense is the
// base itself.
function rate(value) {
    const r = Number(value)
    if (!isFinite(r) || r <= 0) return 1
    return Math.min(SPEED_MAX * BASE_PACE, Math.max(SPEED_MIN, r))
}

// A floor for anything that travels: six frames at 60 Hz. Below it a motion stops being one
// picture after another.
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
// Movement follows springs rather than durations: a spring settles where it is sent and can be
// interrupted without a jump. Three spatial ones: fast for small controls, default, slow for large
// surfaces. Tints and fades stay timed. The same shape for QML's SpringAnimation and Hyprland's Lua
// curves; the pace scales a spring itself (stiffness by s², damping by s), keeping its overshoot.
var SPRINGS = {
    fast: { spring: 7, damping: 0.5 },
    standard: { spring: 4.5, damping: 0.42 },
    slow: { spring: 2.8, damping: 0.34 },
    // The notch's shape: a little push without ringing out (shell/notch/NotchValue.qml).
    notch: { spring: 5, damping: 0.5 }
}

// ---- presets ---------------------------------------------------------------
// The character of the motion on both sides: spring stiffness and damping, how long timed animations
// take (`lengths`, a factor on every duration), and how far a window pops in. `balanced` is the table
// as written; `snappy` stiffer and shorter; `bouncy` softer damping so windows, knobs and the notch
// overshoot; `smooth` soft and unhurried. The effects springs (fades) stay critically damped in every
// preset. The pace scales whichever preset is on.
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

// How a window comes and goes, and how workspaces change, as Hyprland names the styles. "bouncy" is
// a pop-in on the bouncy spring, from further away - the one way to have windows overshoot, as the
// animation preset is the shell's own panels', not every app's.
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
