.pragma library

// Keys of features the shell no longer has, dropped from settings.json as it is read: a group by
// its name, a key by its path. Kept while an older settings file may still hold them.
var REMOVED = [
               // Digits as a dot matrix: every reading is drawn in the font.
               "appearance.digits",
               // The icon theme follows KDE's.
               "appearance.iconTheme",
               // The touchpad's gestures are fixed in hypr/hyprland.lua.
               "gestures",
               // The dock's look and lists are fixed.
               "dock.opacity", "dock.position", "dock.shape", "dock.iconSize", "dock.screens",
               "dock.showRunning", "dock.runningOn", "dock.previews",
               // The notch's look and behaviour are fixed.
               "notch.size", "notch.shape", "notch.bodyRadius", "notch.bodyPadding", "notch.hoverMode",
               "notch.openDelay", "notch.closeDelay", "notch.middleAction", "notch.rightAction",
               "notch.accentGlyphs", "notch.visibility", "notch.fullscreen", "notch.screens", "notch.hiddenPages",
               // The workspaces are fixed: one set per monitor.
               "workspaces",
               // Popups held back for games or sharing, and the timer's alarm choice (it always rings).
               "notifications.suppressGames", "notifications.suppressSharing", "timer",
               // The low battery notice for Bluetooth devices.
               "bluetooth",
               // The calendar is always read; updates are checked once a day.
               "calendar.enabled", "updates.checkHours",
               // The lock screen's corner options.
               "lock.showStatus", "lock.showPowerButtons",
               // The dashboard is as wide as its cards (the month alone, a day's pane beside it).
               "desktop.dashboardWidth",
               // Hints beside a clock outside a group, which no surface showed.
               "desktop.clockIndicators"]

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
