.pragma library
.import "../appearance/AnimationLogic.js" as Anim

// The compositor's animation table, in one place. The same numbers live in hypr/hyprland.lua (read
// at startup); this copy is what the shell re-emits when the animation mode changes, as Hyprland has
// no global speed multiplier. `scripts/lib/checks.py hypr` holds the two against each other.
// Hyprland's `speed` is a duration in deciseconds (larger = slower), scaling like theme/Animations.qml's
// `factor`, so one setting drives both.

// Springs, for everything that moves (a legacy-config Hyprland has no springs and uses each leaf's
// `bezier`). A spatial family that may overshoot a little and a critically damped effects family;
// mass 1 throughout, the damping ratio d / (2·√k) in the comment.
var SPRINGS = [
    { name: "buchhwinSpatialFast", mass: 1, stiffness: 700, dampening: 50 },   // 0.94
    { name: "buchhwinSpatial", mass: 1, stiffness: 380, dampening: 34 },       // 0.87
    { name: "buchhwinSpatialSlow", mass: 1, stiffness: 200, dampening: 26 },   // 0.92
    { name: "buchhwinWorkspace", mass: 1, stiffness: 380, dampening: 34 },     // 0.87
    { name: "buchhwinEffectsFast", mass: 1, stiffness: 3200, dampening: 113 }, // 1.00
    { name: "buchhwinEffects", mass: 1, stiffness: 1400, dampening: 75 },      // 1.00
    { name: "buchhwinEffectsSlow", mass: 1, stiffness: 700, dampening: 53 }    // 1.00
]

// Beziers (hl.curve in hypr/hyprland.lua): the layers keep a timed curve (a
// surface fading in has nothing to spring), and a legacy config uses them for
// every leaf.
//   buchhwinFast      fast off the mark, long soft landing (OutQuint-like)
//   buchhwinSpring    a hint of push, the bezier stand-in for a spatial spring
//   buchhwinStandard  Material's standard curve
//   buchhwinAccel     Material's emphasized accelerate, for leaving

// The leaves. `spring` is what the Lua configuration animates with; `bezier` and `speed` are what the
// legacy one uses (and a leaf without a spring in both). The windows' style is the one Settings
// starts with; the shell sends the chosen one (styleOf).
var BASE = [
    { leaf: "windows", speed: 2.0, spring: "buchhwinSpatial", bezier: "buchhwinSpring", style: "gnomed" },
    { leaf: "windowsOut", speed: 1.7, spring: "buchhwinSpatialFast", bezier: "buchhwinFast", style: "gnomed" },
    { leaf: "windowsMove", speed: 2.0, spring: "buchhwinSpatial", bezier: "buchhwinFast", style: "" },
    { leaf: "fade", speed: 1.7, spring: "buchhwinEffects", bezier: "buchhwinFast", style: "" },
    // A new window's fade-in only, sooner than the other fades (hyprland.lua).
    { leaf: "fadeIn", speed: 1.2, spring: "buchhwinEffectsFast", bezier: "buchhwinFast", style: "" },
    { leaf: "layers", speed: 1.7, spring: "", bezier: "buchhwinStandard", style: "fade" },
    { leaf: "layersOut", speed: 1.5, spring: "", bezier: "buchhwinAccel", style: "fade" },
    // A plain slide: `slidefade` blends every window of both workspaces for the whole switch, which
    // dropped frames on two 4K outputs.
    { leaf: "workspaces", speed: 2.2, spring: "buchhwinWorkspace", bezier: "buchhwinFast", style: "slide" },
    { leaf: "specialWorkspace", speed: 2.0, spring: "buchhwinSpatialSlow", bezier: "buchhwinFast", style: "slidevert" },
    { leaf: "border", speed: 2.0, spring: "buchhwinEffectsSlow", bezier: "buchhwinFast", style: "" },
    // Off in every mode: a border that cycles its hue forever is motion with
    // nothing to say.
    { leaf: "borderangle", speed: 1, spring: "", bezier: "buchhwinFast", style: "", off: true }
]

// How the shell's three animation modes read on the compositor.
// off      nothing animates
// reduced  shorter, nothing travels: workspaces cross-fade, windows come and go with a fade alone,
// dragged or resized windows stop interpolating
// full     the table as written; the pace within it is the speed setting
// Reduced is what the shell's own surfaces call "shorter, no movement" (theme/Animations.qml); gaming
// mode uses it.
function plan(mode) {
    if (mode === "off") return { enabled: false, factor: 1, pointer: false, moving: false }
    if (mode === "reduced") return { enabled: true, factor: 0.6, pointer: false, moving: false }
    return { enabled: true, factor: 1, pointer: true, moving: true }
}

// What Reduced changes per leaf, beyond the durations. The fades are the
// critically damped effects spring: a cross-fade has nothing to overshoot.
var REDUCED = {
    windows: { enabled: false },
    windowsOut: { enabled: false },
    windowsMove: { enabled: false },
    workspaces: { style: "fade", spring: "buchhwinEffects" },
    specialWorkspace: { style: "fade", spring: "buchhwinEffects" }
}

// The table as one mode wants it, at one speed, rounded to two decimals (Hyprland takes them as text).
// `speed` is the multiplier (`pace()`; 1 is the designed pace) and divides the duration as it does for
// the shell's own animations, so the session moves at one rhythm. So does the floor of six frames
// (AnimationLogic.travelSpeed), for the bezier leaves; a spring has no duration and is scaled in
// `curves()`. `presetName` (AnimationLogic.PRESETS) scales the timed leaves' durations; `styles`
// ({ windows, workspaces }) is how windows come and go and workspaces change (Settings > Appearance).
// Reduced's own overrides win over both.
function styleOf(leaf, entry, styles) {
    const wanted = styles || {}
    if (leaf === "windows" || leaf === "windowsOut") return Anim.windowHyprStyle(wanted.windows)
    if (leaf === "workspaces") return Anim.workspaceHyprStyle(wanted.workspaces)
    // The special workspace slides down; a fading workspace change fades it too.
    if (leaf === "specialWorkspace") return Anim.workspaceStyle(wanted.workspaces) === "fade" ? "fade" : entry.style
    return entry.style
}

function entries(mode, speed, presetName, styles) {
    const wanted = plan(mode)
    const pace = Anim.rate(speed === undefined ? 1 : speed)
    const shape = Anim.presetOf(presetName)
    return BASE.map(entry => {
        const change = mode === "reduced" ? REDUCED[entry.leaf] || {} : {}
        return {
            leaf: entry.leaf,
            enabled: wanted.enabled && !entry.off && change.enabled !== false,
            speed: Math.max(0.1, Math.round(Anim.travelSpeed(entry.speed, wanted.factor * shape.lengths / pace, wanted.moving) * 100) / 100),
            spring: change.spring !== undefined ? change.spring : entry.spring,
            bezier: entry.bezier,
            style: change.style !== undefined ? change.style : styleOf(entry.leaf, entry, styles)
        }
    })
}

// The springs as one mode wants them at one speed. A spring ignores the leaf's `speed`, so the pace
// goes into the spring: faster by `scale` means stiffer by scale² and damped by scale. Reduced is faster
// again. The workspace springs (WORKSPACE_CURVES) keep the balanced shape whatever the preset and take
// the bouncy one only under the Bouncy workspace style: a whole screen overshooting is not a window
// popping in.
var WORKSPACE_CURVES = ["buchhwinWorkspace", "buchhwinSpatialSlow"]
// The same for windows: their springs keep the balanced shape and take the bouncy one only under
// the Bouncy window style, so the preset shapes no compositor spring - only the shell's panels.
var WINDOW_CURVES = ["buchhwinSpatial", "buchhwinSpatialFast"]

function curves(mode, speed, presetName, styles) {
    const wanted = plan(mode)
    const scale = Anim.rate(speed === undefined ? 1 : speed) / (wanted.factor > 0 ? wanted.factor : 1)
    const workspaceShape = Anim.workspaceStyle((styles || {}).workspaces) === "bouncy" ? "bouncy" : "balanced"
    const windowShape = Anim.windowStyle((styles || {}).windows) === "bouncy" ? "bouncy" : "balanced"
    const shapeOf = name => WORKSPACE_CURVES.indexOf(name) >= 0 ? workspaceShape
        : WINDOW_CURVES.indexOf(name) >= 0 ? windowShape : presetName
    return SPRINGS.map(curve => Anim.scaleSpring(Anim.presetSpring(curve, shapeOf(curve.name)), scale))
}

// The multiplier `entries` and `curves` take: the session's base pace
// (AnimationLogic.BASE_PACE), as theme/Animations.qml plays the shell's.
function pace() {
    return Anim.BASE_PACE
}

function pointerAnimated(mode) {
    return plan(mode).pointer
}

function enabled(mode) {
    return plan(mode).enabled
}

// Hyprland's newer frame scheduling: start a frame from when the last one finished rather than from
// the vblank alone. One output: on (animations on an idle iGPU otherwise step). Several outputs: off,
// as the option also stops asking an unfocused output for frames (a video on another screen nearly
// freezes). The config ships `false`, and only exactly one screen turns it on - not an unknown count
// or 0, which the shell holds before it has seen its outputs.
function frameScheduling(screenCount) {
    return Math.round(Number(screenCount)) === 1
}
