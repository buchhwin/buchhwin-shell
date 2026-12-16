.pragma library

// The icon theme the shell runs with, and the one its panels want now.
//
// scripts/start-shell.sh picks QS_ICON_THEME once, before quickshell starts:
// kdeglobals' [Icons] Theme when the user has one, else by what the panels
// are (theme/Colors.qml's surfaceDark) - the dark theme's light symbolic
// icons on dark panels, the light theme's dark ones on light panels. Qt
// reads the theme at the start and has no way to change it in a running
// process, so when the panels change brightness under a running shell (the
// theme switched, a panel colour chosen, another profile) its symbolic icons
// stay as they were until the shell starts again.

var DARK_PANELS = "breeze-dark"
var LIGHT_PANELS = "breeze"

// The theme start-shell.sh picks for panels of this brightness.
function wanted(surfaceDark) {
    return surfaceDark ? DARK_PANELS : LIGHT_PANELS
}

// The icon theme kdeglobals names ([Icons] Theme), as start-shell.sh reads it:
// "" when the file or the key is not there.
function kdeTheme(text) {
    const lines = String(text === undefined || text === null ? "" : text).split("\n")
    let inIcons = false
    for (const raw of lines) {
        const line = raw.trim()
        if (line.startsWith("[")) { inIcons = line === "[Icons]"; continue }
        if (inIcons && line.startsWith("Theme=")) return line.slice(6).trim()
    }
    return ""
}

// The theme start-shell.sh would pick now: the shell's own setting, else
// KDE's, else by the panels.
function picked(setting, kde, surfaceDark) {
    const own = String(setting === undefined || setting === null ? "" : setting)
    if (own.length) return own
    const theirs = String(kde === undefined || kde === null ? "" : kde)
    return theirs.length ? theirs : wanted(Boolean(surfaceDark))
}

// Whether the shell should start again for its icons (round 20): only after
// the shell's own setting changed since it started (`atStart`), and only
// when that gives another theme than the running one - so nothing done in
// KDE restarts the shell, and a theme start-shell.sh cannot honour never
// restarts it in a loop.
function restartWanted(running, setting, atStart, kde, surfaceDark) {
    if (String(setting) === String(atStart)) return false
    return picked(setting, kde, surfaceDark) !== String(running === undefined || running === null ? "" : running)
}
