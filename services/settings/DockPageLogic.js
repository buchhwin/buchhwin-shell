.pragma library

// Settings > Dock (shell/settings/pages/DockPage.qml): the dock's pins as
// the rows of its list.

// The defaults a pin can stand for (Settings > Default apps), and what a row
// says about one.
var DEFAULTS = {
    "@files": { name: "Files", role: "Default file manager" },
    "@terminal": { name: "Terminal", role: "Default terminal" },
    "@browser": { name: "Browser", role: "Default browser" }
}

// One row of the pin list. `entry` is the desktop entry the pin resolves to
// now ({ name, icon }, null when there is none: an app uninstalled, a
// default not set). Such a pin still holds one of the dock's places and
// draws nothing on the dock, so the row says so, and the row is where it can
// be taken off. `defaultsKnown`: Settings > Default apps' list has been read
// (until then a default is not missing, only not looked up yet).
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

// Where the pin at `index` goes one step earlier (-1) or later (+1); -1
// when it is at that end already.
function stepTarget(index, delta, count) {
    const next = index + (delta < 0 ? -1 : 1)
    return index < 0 || index >= count || next < 0 || next >= count ? -1 : next
}
