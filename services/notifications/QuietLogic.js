.pragma library

// When popups keep quiet by themselves and where they go instead, and what
// a screen share is (the privacy indicator). Unit tested
// (NotificationQuietTest).

// ---- the screen is shared ----------------------------------------------------
// A portal share is a PipeWire video node of xdg-desktop-portal-hyprland ("xdph-streaming-N"; wlr's
// "xdpw-..."), there exactly as long as the share runs and listed again by a shell that starts during
// one. Hyprland's `screencast>>` events also fire for the shell's own thumbnails and after workspace
// switches, so they are not used. A webcam is a video source too, so it goes by the name.
var SHARE_PREFIXES = ["xdph-streaming", "xdpw"]

function isShareNode(node) {
    const name = String((node && node.name) || "")
    return SHARE_PREFIXES.some(prefix => name.indexOf(prefix) === 0)
}

// How many shares run among PipeWire's nodes (objects with a `name`). Unit
// tested.
function shareCount(nodes) {
    let count = 0
    for (const node of nodes || []) if (isShareNode(node)) count += 1
    return count
}

// ---- fullscreen ---------------------------------------------------------------
//
// "Wfica, Example" -> ["wfica", "example"]: window classes, any case, commas
// or spaces between them.
function classList(text) {
    return String(text || "").split(/[,\s]+/).map(item => item.trim().toLowerCase()).filter(item => item.length)
}

// Whether a fullscreen window of `appId` still lets popups through: a remote desktop (Citrix's
// Wfica) is a workplace, not a film. Unit tested.
function isException(appId, exceptions) {
    const name = String(appId || "").trim().toLowerCase()
    return name.length > 0 && classList(exceptions).indexOf(name) >= 0
}

// The screen the popups go to: `focused`, unless it shows a fullscreen window and another screen does
// not - then the first of those. `screens` is [{ name, fullscreen }] in the shell's order. "" means
// the focused screen. Unit tested.
function popupScreen(focused, screens, elsewhere) {
    if (!elsewhere) return ""
    const list = screens || []
    const own = list.find(screen => screen && screen.name === focused)
    if (!own || !own.fullscreen) return ""
    const free = list.find(screen => screen && screen.name !== focused && !screen.fullscreen)
    return free ? String(free.name) : ""
}

// Why popups keep quiet by themselves now: "fullscreen", or "". `state`: the setting
// (suppressFullscreen), `fullscreenActive` with the window's `appId`, the classes it lets through
// (`exceptions`), and `elsewhere` (popups go to another screen, where nothing holds them back).
// Unit tested.
function reason(state) {
    const it = state || {}
    if (it.suppressFullscreen === true && it.fullscreenActive === true && it.elsewhere !== true
        && !isException(it.appId, it.exceptions)) return "fullscreen"
    return ""
}
