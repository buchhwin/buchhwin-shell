.pragma library

// Settings of features the shell no longer has are dropped from
// settings.json as it is read (SettingsService.load); SettingsService drops
// an unknown key on its next write anyway, and value() never reads one. A
// whole group goes by its name, a key inside a kept group by its path. The
// document read is left as it was: a copy is made along the way to a dropped
// key, and nothing else is touched. A key stays here while a settings file
// written before its removal may still hold it.
var REMOVED = [
               // Popups held back while a game is in front or the screen is
               // shared, and the timer's alarm as a choice (it always rings).
               "notifications.suppressGames", "notifications.suppressSharing", "timer",
               // The low battery notice for Bluetooth devices.
               "bluetooth",
               // The charger's own idle and lid values: one set now, the
               // battery's.
               "power.ac.screenOffMinutes", "power.ac.lockMinutes", "power.ac.lockedScreenOffMinutes",
               "power.ac.suspendMinutes", "power.ac.dimBeforeScreenOff", "power.ac.lidAction",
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
