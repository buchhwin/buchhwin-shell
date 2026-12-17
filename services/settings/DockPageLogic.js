.pragma library

// Settings > Dock: the dock's pins as the rows of its list.

// The defaults a pin can stand for (Settings > Default apps), and what a row says about one.
var DEFAULTS = {
    "@files": { name: "Files", role: "Default file manager" },
    "@terminal": { name: "Terminal", role: "Default terminal" },
    "@browser": { name: "Browser", role: "Default browser" }
}

// `entry` is null for an uninstalled app or an unset default: such a pin still holds a dock place
// but draws nothing, so the row says so. Until `defaultsKnown` a default is only not looked up yet.
function pinRow(pin, entry, defaultsKnown) {
    const id = String(pin || "")
    if (id === "@settings")
        return { pin: id, name: "Settings", subtitle: "This shell's settings", icon: "", settings: true, missing: false }
    const fallback = DEFAULTS[id]
    if (fallback) {
        const missing = !entry && defaultsKnown === true
        return { pin: id, name: entry && entry.name ? entry.name : fallback.name,
                 subtitle: missing ? fallback.role + " - none found" : fallback.role,
                 icon: entry && entry.icon ? entry.icon : "", settings: false, missing: missing }
    }
    if (!entry) return { pin: id, name: id, subtitle: "Not installed", icon: "", settings: false, missing: true }
    return { pin: id, name: entry.name || id, subtitle: "", icon: entry.icon || "", settings: false, missing: false }
}

// -1 when the pin is at that end already.
function stepTarget(index, delta, count) {
    const next = index + (delta < 0 ? -1 : 1)
    return index < 0 || index >= count || next < 0 || next >= count ? -1 : next
}
