.pragma library

// Window classes whose app's desktop entry does not claim them (no StartupWMClass, and a class that is
// neither the entry's id nor its name), so Quickshell's lookup finds nothing. Citrix Workspace's window
// says "selfservice"; its entry is citrix-workspace.desktop. Lower-case class -> entry id. Unit tested.
var ALIASES = {
    "selfservice": "citrix-workspace"
}

function aliasFor(cls) {
    const key = String(cls || "").trim().toLowerCase()
    return Object.prototype.hasOwnProperty.call(ALIASES, key) ? ALIASES[key] : ""
}

// The desktop entry ids a process's systemd unit names, the likelier first. Launchers that follow the
// XDG naming (Plasma, GNOME, Flatpak, scripts/launch-app.sh) run an app in a unit named after its entry:
// app[-<launcher>]-<id>-<random>.scope or app[-<launcher>]-<id>[@<random>].service, '-' inside the id
// escaped as \x2d (as xdg-desktop-portal reads it). It names the app of a window whose class names
// nothing (a Flatpak's wrapper, a game started from it). `cgroup` is /proc/<pid>/cgroup's text; [] for
// a process outside such a unit.
function unitEntryIds(cgroup) {
    const line = String(cgroup || "").split("\n").map(text => text.trim()).find(text => text.indexOf("0::") === 0) || ""
    const unit = line.slice(3).split("/").pop() || ""
    let parts = []
    let match = /^app-(.+)\.scope$/.exec(unit)
    if (match) {
        parts = match[1].split("-")
        // The random part; a scope without one is no app's.
        if (parts.length < 2) return []
        parts.pop()
    } else if ((match = /^app-(.+)\.service$/.exec(unit))) {
        parts = match[1].split("@")[0].split("-")
    } else {
        return []
    }
    const unescape = text => text.replace(/\\x([0-9a-fA-F]{2})/g, (all, hex) => String.fromCharCode(parseInt(hex, 16)))
    // With a launcher in front the id follows it; a launcher that leaves its
    // dashes unescaped is read both ways.
    const ids = parts.length > 1 ? [parts.slice(1).join("-"), parts.join("-")] : [parts[0]]
    return ids.map(unescape).filter((id, index, list) => id.length > 0 && list.indexOf(id) === index)
}

// Whether an entry found by the unit may stand for a window: not a terminal,
// whose unit runs every program started from its shell.
function unitEntryUsable(categories) {
    return !Array.prototype.slice.call(categories || []).some(category => String(category) === "TerminalEmulator")
}
