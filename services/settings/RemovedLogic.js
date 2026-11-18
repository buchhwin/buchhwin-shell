.pragma library

// Settings of features the shell no longer has - the assistant, the share
// picker, screen recording, the session apps and the terminal page's
// generated prompt and kitty look (round 19), the automatic mode switching
// (round 20) - are dropped from settings.json
// and from a profile's stored state as they are read
// (LayoutLogic.migrateSettings). SettingsService drops an unknown key on its
// next write anyway; a state in layout.json is written back as it was and
// would carry them for good, and a switch into it would be refused one key
// at a time. A whole group goes by its name, a key inside a kept group by
// its path. The document read is left as it was: a copy is made along the
// way to a dropped key, and nothing else is touched.
var REMOVED = ["assistant", "sharePicker", "recording", "autostart.workAtLogin", "autostart.reopen",
               "terminal.fontFamily", "terminal.fontSize", "terminal.padding",
               "terminal.cursorShape", "terminal.cursorBlink", "terminal.cursorBlinkStyle", "terminal.cursorTrail",
               "terminal.promptColor", "terminal.errorColor", "terminal.symbol", "terminal.errorSymbol",
               "terminal.gitSymbol", "terminal.username", "terminal.hostname", "terminal.directory", "terminal.git",
               "terminal.gitStatus", "terminal.python", "terminal.nodejs", "terminal.docker",
               "terminal.commandDuration", "terminal.jobs", "terminal.time", "terminal.twoLine", "terminal.newline",
               "terminal.directoryDepth", "terminal.durationMin", "terminal.timeFormat", "terminal.fastfetchOnStart",
               "terminal.imageSize", "terminal.previewGit", "terminal.personalShell",
               "desktop.autoProfile", "desktop.autoModeDesk", "desktop.autoModeRoad", "desktop.autoModeBattery",
               // Round 20: one transparency for every panel (appearance.panelOpacity).
               "panelOpacity", "notch.osdStyle",
               // Round 20: the command widgets are gone.
               "commandWidgets",
               // Round 21: Hyprland moves the Settings window.
               "desktop.settingsMoveX", "desktop.settingsMoveY"]

function without(tree, parts) {
    if (!tree || typeof tree !== "object" || !(parts[0] in tree)) return tree
    const next = Object.assign({}, tree)
    if (parts.length === 1) {
        delete next[parts[0]]
        return next
    }
    const child = without(tree[parts[0]], parts.slice(1))
    if (child === tree[parts[0]]) return tree
    next[parts[0]] = child
    return next
}

function migrate(document) {
    if (!document || typeof document !== "object") return document
    let result = document
    for (const path of REMOVED) result = without(result, path.split("."))
    return result
}
