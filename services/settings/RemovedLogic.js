.pragma library

// Settings of features the shell no longer has (round 26 on: the arranged
// launcher, the arranged notch and its swipe, stage D's rows, the looks, the
// taskbar's options) are dropped from settings.json as it is read
// (SettingsService.load); SettingsService drops an unknown key on its next
// write anyway. A whole group goes by its name, a key inside a kept group by
// its path. The document read is left as it was: a copy is made along the
// way to a dropped key, and nothing else is touched. (Keys removed before
// round 26 went from this list in round 28: every file has been written
// without them since.)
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
               // Notification sounds and the history kept across restarts.
               "notifications.sounds", "notifications.keepHistory",
               // The external monitors' brightness over DDC/CI.
               "display.ddc",
               // The battery's charge limit and its "charge to 100% once".
               "power.chargeOnce",
               // Night Light.
               "nightLight",
               // The theme's automatic switching by the clock or the sun.
               "appearance.autoTheme",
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
               // event hint 15 minutes before, no toasts, a clipboard kept as
               // it was, the dock without magnification,
               // badges or the wheel's volume and its start-menu button,
               // flat pointer acceleration, natural swipes, the
               // built-in search engines alone, captive portals always
               // announced, Citrix's full screen always let through, the
               // weather finding its place, the status colours, no automatic
               // shell update, the wallpaper strip, in order, over the folder.
               "appearance.blurWindowsBehind", "display.directScanout", "display.x11Scale",
               "calendar.hintMinutes", "toasts", "clipboard.forgetAtLogout", "clipboard.maxAgeHours",
               "dock.magnification", "dock.badges", "dock.wheelVolume", "dock.startOpens",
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
               // that minimizes, the notch leaving out what it showed, and
               // the launcher's pins (the start menu's grid).
               "dock.span", "dock.margin", "dock.activeClick", "notch.dockDuplicates", "launcher.pinned",
               // Cut later: the welcome tour, the world clock card, VS Code's
               // folders in the launcher, the shell's own autostart list and
               // the removable drives with the low disk space warning.
               "onboarding", "desktop.worldClocks", "launcher.codeFolders", "autostart", "drives"]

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
