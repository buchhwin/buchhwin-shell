.pragma library

// When the on-screen display keeps quiet, for shell/osd/Osd.qml.

// Whether the OSD for `kind` stays hidden because the panel that is open (`active`,
// PanelService.active) already shows that control. Per kind, not per panel: with the volume
// popup open the brightness keys still need their OSD. The control center shows what the
// page it is on (`page`, "" for the overview) shows: on the overview its tiles (`quickTypes`,
// LayoutService.quickTypes), the volume with an audio tile, the brightness with a brightness
// tile; on its audio page, the volume popup's widget, the volume and the microphone; on any
// other page none of them.
function suppressed(kind, active, quickTypes, page) {
    const types = quickTypes || []
    const levels = kind === "volume" || kind === "mic"
    const shown = String(page || "")
    if (active === "volumePopup") return levels
    if (active !== "controlCenter") return false
    if (shown === "audio") return levels
    if (shown.length) return false
    if (kind === "volume") return types.indexOf("audio") >= 0
    if (kind === "brightness") return types.indexOf("brightness") >= 0
    return false
}

// Whether the default device moving from `previous` to `next` is a change the user did not
// make (headphones connecting, a headset unplugged, a dock), so its level and mute state
// are not news for a moment (Osd's settle timers). `seen` says a device has been known
// before: the first one the shell meets at start is where it begins, not a change. One that
// goes and comes back (`null` in between) is a change both ways.
function deviceChanged(previous, next, seen) {
    return seen === true && previous !== next
}

// How far from the screen's sides the box out of `origin` (a rect, or null) stays: the
// screen margin, but never further in than what it comes out of (never less than 0), as
// ShellPanel's PanelPlaceLogic.outerClear.
function sideMargin(origin, screenWidth, margin) {
    if (!origin) return margin
    const width = Number(screenWidth) || 0
    return Math.max(0, Math.min(margin, origin.x, width - origin.x - origin.width))
}
