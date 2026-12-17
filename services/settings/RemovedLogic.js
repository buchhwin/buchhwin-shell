.pragma library

// Settings of features the shell no longer has are dropped from
// settings.json as it is read (SettingsService.load); SettingsService drops
// an unknown key on its next write anyway, and value() never reads one. A
// whole group goes by its name, a key inside a kept group by its path. The
// document read is left as it was: a copy is made along the way to a dropped
// key, and nothing else is touched. A key stays here while a settings file
// written before its removal may still hold it.
var REMOVED = [
               // Digits as a dot matrix: every reading is drawn in the font.
               "appearance.digits",
               // The shell's own icon theme: it follows KDE's.
               "appearance.iconTheme",
               // The touchpad's gestures are fixed in hypr/hyprland.lua.
               "gestures",
               // The dock's look and lists are fixed: floating at the
               // bottom of every screen, 48 px icons, 0.6 opaque, every
               // screen's running apps, previews on.
               "dock.opacity", "dock.position", "dock.shape", "dock.iconSize", "dock.screens",
               "dock.showRunning", "dock.runningOn", "dock.previews",
               // The notch's look and behaviour are fixed: attached at the
               // top of every screen, 32 px, opened by a click, hidden under
               // fullscreen, every page and its glyphs in the accent.
               "notch.size", "notch.shape", "notch.bodyRadius", "notch.bodyPadding", "notch.hoverMode",
               "notch.openDelay", "notch.closeDelay", "notch.middleAction", "notch.rightAction",
               "notch.accentGlyphs", "notch.visibility", "notch.fullscreen", "notch.screens", "notch.hiddenPages",
               // The workspaces are fixed: each monitor its own, the open
               // ones as bars; an empty one goes once it is left.
               "workspaces",
               // Popups held back while a game is in front or the screen is
               // shared, and the timer's alarm as a choice (it always rings).
               "notifications.suppressGames", "notifications.suppressSharing", "timer",
               // The low battery notice for Bluetooth devices.
               "bluetooth",
               // The calendar is always read, and updates are looked for
               // once a day.
               "calendar.enabled", "updates.checkHours",
               // The lock screen's corner options: the power buttons always,
               // the battery and keyboard layout never.
               "lock.showStatus", "lock.showPowerButtons"]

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
