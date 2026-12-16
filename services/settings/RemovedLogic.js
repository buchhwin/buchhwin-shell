.pragma library

// Settings of features the shell no longer has - the assistant, the share
// picker, screen recording, the session apps and the terminal page's
// generated prompt and kitty look (round 19), the automatic mode switching
// (round 20), the rows Settings lost in round 23, the arranged launcher
// the collapsed notch's swipe and stage D's rows (round 26), the looks, the
// taskbar's options - are dropped from
// settings.json and from a profile's stored state as they are read
// (LayoutLogic.migrateSettings; a stored state also as layout.json is
// sanitized, LayoutLogic.sanitizeProfileState, so it is written back without
// them). SettingsService drops an unknown key on its
// next write anyway; a state in layout.json is written back as it was and
// would carry them for good, and a switch into it would be refused one key
// at a time. A whole group goes by its name, a key inside a kept group by
// its path. The document read is left as it was: a copy is made along the
// way to a dropped key, and nothing else is touched.
var REMOVED = ["lock.showAvatar", "notch.clickAction", "notch.displayOsd", "notch.displayNotifications", "notch.displayMedia", "assistant", "sharePicker", "recording", "autostart.workAtLogin", "autostart.reopen",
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
               "desktop.settingsMoveX", "desktop.settingsMoveY",
               // Round 23, Settings thinned. Features nobody used, gone with
               // their code: apps following the theme, the media popup's
               // visualizer, a wallpaper for each theme, the summary after Do
               // Not Disturb, a new workspace past the last one, the lighter
               // effects on battery.
               "appearance.appsFollowTheme", "appearance.appsAccent", "appearance.appsRestoreOnLogout",
               "desktop.mediaVisualizer", "wallpaper.themePair", "wallpaper.lightPath", "wallpaper.darkPath",
               "notifications.missedSummary", "gestures.createNew", "power.battery.effects", "power.ac.effects",
               // One switch for the hint beside the clock (desktop.clockIndicators).
               "calendar.eventHint",
               // Rows out, their default for good: Alacritty's transparency
               // (0.8), the date's order and numbers (the language's), the
               // event colour (the accent), the login screen's date (the
               // theme's own).
               "terminal.opacity", "appearance.dateOrder", "appearance.shortDateNumbers", "calendar.eventColor",
               "login.dateFormat",
               // Keys without a row, at their default everywhere.
               "launcher.categories", "appearance.animationSpeed", "notch.eventCount",
               "notifications.dndTomorrowHour", "notifications.fullscreenElsewhere", "updates.coreCheck",
               "updates.whatsNew", "weather.refreshMinutes", "clipboard.maxItems", "audio", "input.browserScroll",
               "windows",
               // Round 26: the arranged launcher is gone - its style, its
               // dragged size, the order of its mode switch and the switch
               // for its row of pinned apps with it.
               "desktop.launcherStyle", "desktop.launcherWidth", "desktop.launcherHeight", "launcher.modeOrder",
               "launcher.showPinned",
               // Round 26: the notch is no longer arranged or dragged to a
               // size - the open notch is the simple one, as wide as it is.
               "notch.overviewStyle", "notch.collapsedWidth", "notch.expandedWidth", "notch.expandedHeight",
               // Round 26: the collapsed notch's swipe pages are gone - the
               // open notch is paged instead, one way of paging.
               "notch.swipe",
               // Round 26, stage D: whole areas out - the phone (KDE
               // Connect), the PIM accounts, the login screen's section and
               // the colour filter.
               "login", "display.colorFilter", "display.colorFilterOn",
               // Round 26, stage D: rows out, one way for good - blur behind
               // windows on, direct scanout on, the X11 scale automatic, the
               // session's own services always started, the event hint 15
               // minutes before, no toasts, a clipboard kept as it was, no
               // drive opened on its own, the dock without magnification,
               // badges or the wheel's volume and its start button on the
               // start menu, flat pointer acceleration, natural swipes, the
               // built-in search engines alone, captive portals always
               // announced, Citrix's full screen always let through, the
               // weather finding its place, the status colours, no automatic
               // shell update, the wallpaper strip, in order, over the folder.
               "appearance.blurWindowsBehind", "display.directScanout", "display.x11Scale", "autostart.system",
               "calendar.hintMinutes", "toasts", "clipboard.forgetAtLogout", "clipboard.maxAgeHours",
               "drives.autoOpen", "dock.magnification", "dock.badges", "dock.wheelVolume", "dock.startOpens",
               "input.accelProfile", "gestures.naturalSwipe", "launcher.searchUrl", "network",
               "notifications.fullscreenExceptions", "weather.autoLocate", "appearance.statusColors",
               "updates.shellAuto", "wallpaper.pickerStyle", "wallpaper.order", "wallpaper.slideshowSource",
               "wallpaper.slideshowFolder",
               // The panels' heights follow their content since round 26.
               "desktop.quickHeight", "desktop.dashboardHeight",
               // The Nothing look is gone (16.12.): one palette, and the
               // small caps always in the interface font.
               "appearance.look", "appearance.labelFont",
               // The taskbar went (16.12.), and with it what only it used:
               // the dock along the whole edge and flush on it, the click
               // that minimizes, the notch leaving out what the taskbar
               // showed, and the launcher's pins (the start menu's grid).
               "dock.span", "dock.margin", "dock.activeClick", "notch.dockDuplicates", "launcher.pinned"]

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
