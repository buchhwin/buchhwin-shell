.pragma library

// The screen zoom (magnifier): Hyprland's `cursor:zoom_factor`, set at run time, scales the output
// around the pointer. Pure, unit tested in ScreenEffectsTest.qml; ScreenEffectsService holds the state.

// ---- Zoom ----------------------------------------------------------------
// Steps on a ladder rather than a factor: every press reads the same, finer at the start (125 % for
// small text on a 4K screen), and two presses out land back where two presses in started.
var ZOOM_STEPS = [1, 1.25, 1.5, 2, 2.5, 3, 4, 5, 6, 8]
var ZOOM_MAX = ZOOM_STEPS[ZOOM_STEPS.length - 1]

// A factor Hyprland can take: 1 (off) to the top of the ladder.
function clampZoom(factor) {
    const value = Number(factor)
    if (!isFinite(value) || value <= 1) return 1
    return Math.min(ZOOM_MAX, Math.round(value * 100) / 100)
}

// One step in (`direction` > 0) or out (< 0) from `current`: the next rung
// past it, so a factor between two rungs (set over IPC) goes to the nearer
// one in that direction rather than skipping it.
function zoomStep(current, direction) {
    const now = clampZoom(current)
    const dir = Number(direction)
    if (!isFinite(dir) || dir === 0) return now
    if (dir > 0) {
        const up = ZOOM_STEPS.filter(step => step > now + 0.001)
        return up.length ? up[0] : ZOOM_MAX
    }
    const down = ZOOM_STEPS.filter(step => step < now - 0.001)
    return down.length ? down[down.length - 1] : 1
}

function zoomActive(factor) {
    return clampZoom(factor) > 1
}

// Whether a zoom of `next` has to be sent when the shell holds `current`: any change, and 100 %
// always - a restarted shell starts at 1 whatever the compositor has, and Super+0 must still undo it.
function zoomNeedsSend(current, next) {
    const target = clampZoom(next)
    return target === 1 || target !== clampZoom(current)
}

// "2×", "1.25×": what the OSD and the control center's tile say.
function zoomLabel(factor) {
    const value = clampZoom(factor)
    return value > 1 ? String(value) + "×" : "Off"
}

// The option map for HyprCompat.setOptions.
function zoomOptions(factor) {
    return { "cursor:zoom_factor": clampZoom(factor) }
}
