.pragma library
.import "../quick/QuickLogic.js" as Quick

// What shell.qml's IPC `get` handlers hand out. They answer agents, tests and
// CI logs (`buchhwin <target> get`), so they return counts and flags, never a
// name, a title or a place (docs: "get() handlers return counts and flags").
// And, at the end, what a few other handlers take: a rect, a page, settings
// set together. Unit tested (IpcLogicTest).

// ---- settings get PATH -----------------------------------------------------------
// The settings that say where this person is, what they did or what this
// machine is rather than how the desktop looks: the weather place, the
// calendars, the colours picked, the folders used, the screens, the keys and
// the hardware's own answers - and the paths on disk, since a file name says
// something about whose machine it is.
var PRIVATE_SETTINGS = ["configVersion",
                        "weather.locationName", "weather.lat", "weather.lon",
                        "calendar.hiddenCalendars", "calendar.newEventCalendar",
                        "colorPicker.history", "wallpaper.recentFolders",
                        "display.xwaylandSharp", "input.kbLayout", "input.kbVariant",
                        "input.sensitivity", "input.mouseNaturalScroll",
                        "input.touchpadNaturalScroll", "input.touchpadScrollFactor", "input.tapToClick",
                        "input.disableWhileTyping",
                        "desktop.settingsWidth", "desktop.settingsHeight",
                        "power", "lock.fingerprint", "lock.securityKey",
                        "clipboard", "updates", "terminal.alacrittyDaemon",
                        "wallpaper.path", "wallpaper.folder",
                        // Keyed by connector, each with the monitor's description (make,
                        // model, serial number).
                        "notch.places", "notch.bars"]

// Whether `settings get` keeps a path to itself: one of those settings, a
// key inside one, or a group that holds one ("weather" holds the place, ""
// is the whole file).
function privateSetting(path) {
    const text = String(path === undefined || path === null ? "" : path).trim()
    if (!text.length) return true
    return PRIVATE_SETTINGS.some(entry => text === entry || text.indexOf(entry + ".") === 0 || entry.indexOf(text + ".") === 0)
}

// The answer for such a path: only whether it holds anything other than its
// default, which is what a test can need ("is a place set?").
function withheldAnswer(value, fallback) {
    return { withheld: true, set: JSON.stringify(value) !== JSON.stringify(fallback) }
}

// ---- notch get -----------------------------------------------------------------------
// The notch's places and bands per connector, without the monitor descriptions they are matched by
// (make, model and serial number): { "DP-1": { edge, offset } }, { "DP-1": {} }.
function withoutDescriptions(map) {
    const result = {}
    if (!map || typeof map !== "object") return result
    for (const key of Object.keys(map)) {
        const entry = map[key]
        const copy = {}
        if (entry && typeof entry === "object")
            for (const field of Object.keys(entry)) if (field !== "description") copy[field] = entry[field]
        result[key] = copy
    }
    return result
}

// ---- audio get ---------------------------------------------------------------------
// A sink's node.name carries a Bluetooth device's address
// (bluez_output.XX_XX_XX_XX_XX_XX.1), a stable name for the user's own
// headphones: `audio get` lists the sinks by their PipeWire id.
function sinkIds(sinks) {
    return Array.prototype.slice.call(sinks || []).filter(sink => sink && sink.id !== undefined).map(sink => sink.id)
}

// ---- popup openAt, controlCenter openPage ---------------------------------------------
// The arguments of `popup openAt NAME X Y WIDTH HEIGHT`: the rect a popup grows out of and the place
// below it, or null for a rect that is none. The client hands "nan" and "inf" on as numbers, and
// `width <= 0` is false for NaN, so they are refused here.
function originArgs(x, y, width, height) {
    const values = [x, y, width, height]
    if (!values.every(value => typeof value === "number" && isFinite(value)) || width <= 0 || height <= 0) return null
    return { anchorX: x + width / 2, anchorTop: y + height,
             originX: x, originY: y, originWidth: width, originHeight: height }
}

// The control center's detail pages (QuickLogic.PAGES, ControlCenter.qml `detailPage`), and "" for
// its overview; any other name is refused.
var CONTROL_CENTER_PAGES = Object.keys(Quick.PAGES)
function controlCenterPage(page) {
    const text = String(page === undefined || page === null ? "" : page)
    return text === "" || CONTROL_CENTER_PAGES.indexOf(text) >= 0
}
