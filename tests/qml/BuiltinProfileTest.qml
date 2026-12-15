import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import qs.theme
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L
import "../../services/profile/ProfileLogic.js" as P
import "../../services/arrange/ArrangeLogic.js" as Arrange

// The profiles the repository ships (config/builtin-profiles/<id>). First the
// pure half: always added and only once, never over a profile of the user's
// that carries the same name, not removable, reset to the shipped desktop, and
// the settings it writes being every one a profile keeps. Then
// LayoutService against the runner's sandbox: the real "buchhwin" profile is
// added once the layout has loaded, and entering it the first time backs up,
// installs fastfetch's files and applies the settings, the notch and the lock
// screen, which become its state - all of it inside the sandbox's XDG
// directories. After that it keeps the user's changes; Restore and Reset bring
// the shipped setup back. A run that fails leaves it a profile like the
// user's own, and a cursor theme this machine lacks is not set.
ShellRoot {
    id: root
    property int waits: 0
    property int tries: 0
    property bool appliedSignal: false

    FileView {
        id: shippedFile
        path: Qt.resolvedUrl("../../config/builtin-profiles/buchhwin/profile.json").toString().replace("file://", "")
        blockLoading: true
    }
    FileView {
        id: shippedNothingFile
        path: Qt.resolvedUrl("../../config/builtin-profiles/nothing/profile.json").toString().replace("file://", "")
        blockLoading: true
    }
    FileView {
        id: shippedDefaultFile
        path: Qt.resolvedUrl("../../config/builtin-profiles/default/profile.json").toString().replace("file://", "")
        blockLoading: true
    }

    // The panel's own lines around its cards: the header (as measured, its
    // title row), the padding above and below, the gap under the header and
    // the space the scroll list keeps (DashboardPanel's ScrollList).
    readonly property int dashboardChrome: 41 + Metrics.panelPadding * 2 + Metrics.panelGap + Metrics.spaceLg

    // How tall a profile's dashboard grid is at the width it ships.
    function dashboardGridHeight(mode, storedWidth) {
        const width = (storedWidth > 0 ? storedWidth : Metrics.dashboardWidth) - Metrics.panelPadding * 2
        const columns = Arrange.columnsFor(width, Metrics.dashboardGridCell, Metrics.dashboardGridColumns)
        const cells = ((mode.dashboard || {}).dashboard || []).map(group => ({ id: group.id, w: group.items[0].w, h: group.items[0].h }))
        const rows = Arrange.gridRows(cells, columns)
        return rows > 0 ? rows * Metrics.dashboardGridUnit + (rows - 1) * Metrics.cardGridGap : 0
    }
    // The body the shipped profile's notch should have: Island's, which the
    // profile's notch is.
    FileView {
        id: islandFile
        path: Qt.resolvedUrl("../../config/notch-presets/island.json").toString().replace("file://", "")
        blockLoading: true
    }
    FileView {
        id: fastfetchFile
        path: Paths.configDir + "/fastfetch.jsonc"
        blockLoading: true
        printErrors: false
    }
    FileView {
        id: backupFile
        path: Paths.stateDir + "/backup-" + Qt.formatDate(new Date(), "yyyy-MM-dd") + "/layout.json"
        blockLoading: true
        printErrors: false
    }

    Connections {
        target: LayoutService
        function onBuiltinApplied(id) { root.appliedSignal = id === "buchhwin" }
    }

    function desktop(widgets) {
        return { widgets: widgets, groups: [], screens: ["DP-1"] }
    }
    // A built-in profile as sanitizeBuiltinProfile hands it to the layout:
    // its desktop beside its id and label.
    function shippedWith(id, widgets) {
        return { id: id, label: id === "default" ? "Default" : id, desktop: root.desktop(widgets) }
    }
    // The template (config/profiles/default.json), with a FileView of its
    // own (pitfall 91).
    function template() {
        const view = Qt.createQmlObject('import Quickshell.Io; FileView { blockLoading: true }', root)
        view.path = Qt.resolvedUrl("../../config/profiles/default.json").toString().replace("file://", "")
        const data = JSON.parse(view.text())
        view.destroy()
        return data
    }

    Component.onCompleted: {
        // ---- the shipped file ------------------------------------------------
        const raw = JSON.parse(shippedFile.text())
        const shipped = L.sanitizeBuiltinProfile(raw, "buchhwin")
        T.ok(shipped !== null, "the shipped profile reads")
        T.eq(shipped.id, "buchhwin", "under its id")
        T.eq(P.slug(shipped.id), shipped.id, "and the id is a profile name as ProfileLogic makes them")
        T.ok(raw.modes === undefined && Array.isArray(raw.widgets), "one desktop at the top of the file, no modes")
        // Round 26: the notch is the only top surface - a desktop carries no
        // mode and no bar of pills any more.
        T.eq([raw.desktopMode, raw.bar, shipped.desktop.desktopMode, shipped.desktop.bar], [undefined, undefined, undefined, undefined],
             "no desktop mode and no bar, in the file or read")
        T.eq(shipped.defaultApps, { terminal: "Alacritty.desktop", files: "org.kde.dolphin.desktop" },
             "and the two default apps")
        T.eq([raw.settings.power, raw.settings.lock.fingerprint], [undefined, undefined],
             "nothing of the machine's: no power settings, no fingerprint reader")
        // Round 23: the shipped profiles are the user's own as they were set
        // (exported, the machine's and the removed keys left out), so the
        // values are theirs; what is checked is what a profile may carry.
        T.ok(raw.settings.appearance.accentFromWallpaper === false && /^#[0-9a-f]{6}$/i.test(raw.settings.appearance.accent),
             "the measured accent, not one from a wallpaper another machine does not have")
        T.eq(raw.settings.wallpaper.path, "", "no wallpaper path of the machine it was exported on")

        // ---- every shipped profile --------------------------------------------
        const rawDefault = JSON.parse(shippedDefaultFile.text())
        const rawNothing = JSON.parse(shippedNothingFile.text())
        for (const profile of [raw, rawDefault, rawNothing]) {
            const settings = profile.settings.desktop
            // A stored height is a ceiling the cards scroll under. Shipped
            // below what its cards need, the dashboard opened scrolling, with
            // the Today card cut through its first row; 0 lets the card
            // measure what it carries.
            const tallest = root.dashboardGridHeight(profile, settings.dashboardWidth)
            T.ok(settings.dashboardHeight === 0 || settings.dashboardHeight >= tallest + root.dashboardChrome,
                 profile.id + "'s dashboard fits its cards (stored " + settings.dashboardHeight + ", cards "
                 + tallest + " + " + root.dashboardChrome + ")")
            T.eq(profile.settings.appearance.accentFromWallpaper, false,
                 profile.id + ": the accent as measured, not one from a wallpaper another machine does not have")
            // Widgets are desktop widgets of their own since round 20; a
            // profile may ship some, but only for any screen ("*") - never a
            // screen of the machine it was exported on.
            T.eq([profile.configVersion, profile.groups, profile.screens], [2, [], []], profile.id + " ships flat, without screens")
            T.ok(profile.widgets.every(widget => widget.screen === "*"), profile.id + "'s widgets are for any screen")
            // Round 24: the quick panel and the dashboard ship at their
            // automatic size (0, measured from their cards); the sizes the
            // user dragged stay theirs.
            T.eq([settings.quickWidth, settings.quickHeight, settings.dashboardWidth, settings.dashboardHeight], [0, 0, 0, 0],
                 profile.id + "'s quick panel and dashboard size themselves")
            T.ok(!profile.dock || profile.dock.pins.every(pin => pin.charAt(0) === "@"),
                 profile.id + "'s dock pins only stand-ins, never this machine's apps")
            T.ok(profile.modes === undefined, profile.id + " has no modes")
            T.eq(["autoProfile", "autoModeDesk", "autoModeRoad", "autoModeBattery"].filter(key => settings[key] !== undefined), [],
                 profile.id + " carries none of the automatic mode's settings")
            T.ok(L.sanitizeBuiltinProfile(profile, profile.id) !== null, profile.id + " reads as a built-in profile")
        }
        // Round 26 (stage B3): what the control center, the dashboard and the
        // lock screen show is fixed, and a profile without a list - a new one,
        // a file that lost it - starts from the code's, which is the Default
        // profile's. The arranged launcher's blocks are gone with its style.
        const plainItems = list => list.map(item => [item.type, item.w, item.h])
        T.eq(plainItems(L.quickItems(L.defaultQuick())), plainItems(L.quickItems(L.sanitizeQuick(rawDefault.quick))),
             "a fresh control center is the Default profile's")
        T.eq(plainItems(L.dashboardItems(L.defaultDashboard())), plainItems(L.dashboardItems(L.sanitizeDashboard(rawDefault.dashboard))),
             "a fresh dashboard is the Default profile's")
        T.eq(plainItems(L.lockItems(L.defaultLock())), plainItems(L.lockItems(L.sanitizeLock(rawDefault.lock))),
             "a fresh lock screen is the Default profile's")
        T.eq([raw, rawDefault, rawNothing].filter(profile => profile.launcher !== undefined
                 || ["launcherStyle", "launcherWidth", "launcherHeight"].some(key => profile.settings.desktop[key] !== undefined)
                 || ["modeOrder", "showPinned"].some(key => profile.settings.launcher[key] !== undefined)).map(profile => profile.id), [],
             "no shipped profile carries the arranged launcher's blocks or settings")

        // ---- the Nothing profile (round 19) ----------------------------------
        const nothing = L.sanitizeBuiltinProfile(rawNothing, "nothing")
        T.ok(nothing !== null && nothing.label === "Nothing", "Nothing reads as a built-in profile")
        T.eq(rawNothing.settings.appearance.look, "nothing", "in the Nothing look")
        T.eq([rawNothing.settings.notch.shape, rawNothing.settings.notch.hoverMode], ["notch", "click"], "with the notch the user set, opened by a click")
        T.ok(rawNothing.notch.collapsed.length > 0 && rawNothing.notch.expanded.some(pill => pill.items[0].type === "volumeLevel"),
             "and its strip and overview")
        T.ok(nothing.dock !== undefined && nothing.dock.pins.length > 0, "it ships its dock")
        T.eq([rawNothing.settings.dock.enabled, rawNothing.settings.dock.visibility], [true, "hidden"], "on, hidden until the edge")
        T.eq(rawNothing.settings.dock.screens, undefined, "never the screens it is on")
        T.eq(rawNothing.wallpaper, { generate: "nothing" }, "its wallpaper drawn on this machine, never a file")
        T.eq(rawNothing.settings.wallpaper.path, "", "so it names no file")
        T.eq(rawNothing.settings.appearance.shellRadius, 25, "and the Nothing look's corners, not the mode's old ones")
        // A screen a profile has not met gets the profile's own "*" widgets,
        // not the template's (LayoutLogic.screenTemplate) - none ship now, but
        // a desktop of one's own may still carry them.
        const cards = { widgets: [{ type: "clock", screen: "*" }, { type: "date", screen: "*" }] }
        T.eq(L.screenTemplate(cards, { widgets: [{ type: "weather", screen: "*" }] }).widgets.map(w => w.type),
             ["clock", "date"], "the profile's cards for a new screen")
        T.eq(L.screenTemplate({ widgets: [] }, { widgets: [{ type: "clock" }] }).widgets.map(w => w.type), ["clock"],
             "a profile without them takes the template's")
        const made = L.materialize(L.screenTemplate(cards, null), "DP-8", [], type => true)
        T.ok(made.widgets.length === 2 && made.widgets.every(w => w.screen === "DP-8"), "copied onto the screen by name")

        T.eq([rawDefault.desktopMode, root.template().desktopMode], [undefined, undefined], "nor in Default or the template")
        T.eq(shipped.settings.workspaces.style, "bars", "buchhwin's workspaces are bars by its setting (round 20)")
        T.eq(L.sanitizeBuiltinProfile({ label: "x" }, "x"), null, "a file without its version is nothing to add")
        T.eq(L.sanitizeBuiltinProfile({ label: "x", configVersion: 1 }, "x"), null, "nor is one of version 1")
        T.eq(L.sanitizeBuiltinProfile({ label: "x", modes: { minimal: {} } }, "x"), null,
             "nor is one from before v4, with modes")
        T.eq(L.sanitizeBuiltinProfile(raw, "Not A Slug"), null, "nor is one under an id that is not a profile name")
        // A profile may ship its dock (round 19, the nothing profile): taken
        // through sanitizeDock and into the layout; one without has none and
        // gets the default dock. Since round 23 buchhwin ships its dock too
        // (the user's own, with the stand-in pins only - the apps it pins are
        // this machine's), and since round 24 Default (the user's dock, hidden
        // until the edge).
        T.ok(raw.dock !== undefined && raw.dock.pins.every(pin => pin.charAt(0) === "@"), "buchhwin ships its dock with stand-in pins")
        T.ok(rawDefault.dock !== undefined && rawDefault.dock.pins.every(pin => pin.charAt(0) === "@"), "Default ships its dock with stand-in pins")
        T.eq([rawDefault.settings.dock.enabled, rawDefault.settings.dock.visibility], [true, "hidden"], "on, hidden until the edge")
        const withDock = L.sanitizeBuiltinProfile({ configVersion: 2, dock: { center: [{ id: "dock-apps", items: [{ type: "apps" }] }],
                                                                                 pins: ["@files", "x.desktop"] } }, "z")
        T.eq(withDock.dock.pins, ["@files", "x"], "a shipped dock keeps its pins (as the dock writes them, without .desktop)")
        T.eq(L.applyBuiltinLayout(L.sanitize({}), withDock).dock.pins, ["@files", "x"], "and the layout takes it")
        T.eq(L.applyBuiltinLayout(L.sanitize({}), L.sanitizeBuiltinProfile({ configVersion: 2 }, "z")).dock, L.defaultDock(),
             "a profile without one gets the default dock")
        T.eq(L.sanitizeBuiltinProfile({ configVersion: 2, defaultApps: { terminal: "../evil.desktop", files: "x" } }, "y").defaultApps,
             {}, "a default app is a desktop id or nothing")

        // ---- always there, and only once ---------------------------------------
        const small = root.shippedWith("buchhwin", [])
        const fresh = L.sanitize({})
        const once = L.addBuiltinProfiles(fresh, [small])
        T.eq(once.added, ["buchhwin"], "a missing built-in profile is added under its id")
        T.eq(L.profileNames(once.config), ["default", "buchhwin"], "beside the profile that was there")
        T.eq(L.builtinOf(once.config, "buchhwin"), "buchhwin", "marked as the built-in one")
        T.eq(once.config.activeProfile, "default", "adding it does not switch to it")
        T.eq(L.desktopOf(once.config, "buchhwin").screens, ["DP-1"], "with the desktop it shipped with")
        const twice = L.addBuiltinProfiles(once.config, [small])
        T.eq(twice.added, [], "added once, not twice")
        T.eq(L.profileNames(twice.config), ["default", "buchhwin"], "so the file is left as it was")
        T.eq(L.sanitize(JSON.parse(JSON.stringify(once.config))).profiles.buchhwin.builtin, "buchhwin",
             "the mark survives a write and a read")
        T.eq(L.sanitize({ profiles: { a: { builtin: "Not a slug" } } }).profiles.a.builtin, undefined,
             "a mark that is not a profile id is dropped")
        T.eq(L.sanitize({ profiles: { a: {} } }).profiles.a.builtin, undefined,
             "and a profile of the user's carries none")

        // A profile the user called "buchhwin" before there was a built-in one.
        const mine = L.sanitize({ activeProfile: "buchhwin", profiles: {
            buchhwin: Object.assign({ label: "Mine" }, root.desktop([{ id: "clock-a", type: "clock", screen: "DP-1" }])) } })
        const beside = L.addBuiltinProfiles(mine, [small])
        T.eq(beside.added, ["buchhwin-2"], "a user's profile with the same name keeps it; the built-in one takes the next")
        T.eq(L.profileLabel(beside.config, "buchhwin"), "Mine", "the user's profile is not overwritten")
        T.eq(L.desktopOf(beside.config, "buchhwin").widgets.length, 1, "nor is its desktop")
        T.eq(L.builtinOf(beside.config, "buchhwin"), "", "and it does not become the built-in one")
        T.eq(L.builtinProfileName(beside.config, "buchhwin"), "buchhwin-2", "the built-in one is found by its mark")
        T.eq(L.addBuiltinProfiles(beside.config, [small]).added, [], "and is not added a third time")

        // ---- the Default profile is adopted, not added beside ---------------------
        const shippedDefault = root.shippedWith("default", [{ id: "clock-s", type: "clock", screen: "DP-1" }])
        const existing = L.sanitize({ profiles: { default: Object.assign({ label: "Mine" }, root.desktop([]), {
            state: { settings: { appearance: { accent: "#111111" } } } }) } })
        const adopted = L.addBuiltinProfiles(existing, [shippedDefault, small])
        T.eq(adopted.added, ["default", "buchhwin"], "an unmarked Default is adopted, buchhwin added beside it")
        T.eq(L.profileNames(adopted.config), ["default", "buchhwin"], "no default-2")
        T.eq(L.builtinOf(adopted.config, "default"), "default", "Default is marked as the shipped one")
        T.eq(L.profileLabel(adopted.config, "default"), "Mine", "and keeps its label")
        T.eq([L.desktopOf(adopted.config, "default").screens, L.desktopOf(adopted.config, "default").widgets],
             [["DP-1"], []], "its desktop")
        T.eq(L.stateOf(adopted.config, "default").settings.appearance.accent, "#111111", "and its state")
        T.eq(L.addBuiltinProfiles(adopted.config, [shippedDefault]).added, [], "adopted once")
        T.eq(L.profileNames(L.removeProfile(adopted.config, "default")), ["default", "buchhwin"],
             "and from then on not removable")
        const firstStart = L.addBuiltinProfiles(L.sanitize({}), [shippedDefault], true)
        T.eq(firstStart.added, ["default"], "on a first start it is adopted too")
        T.eq(L.desktopOf(firstStart.config, "default").widgets.map(widget => widget.id), ["clock-s"],
             "and takes the shipped desktop: there is nothing of the user's to keep")
        T.eq(L.profileLabel(firstStart.config, "default"), "Default", "under the label it had")
        const noDefault = L.addBuiltinProfiles(L.sanitize({ activeProfile: "work", profiles: { work: { label: "Work" } } }),
                                               [shippedDefault])
        T.eq(L.profileNames(noDefault.config), ["work", "default"], "without a Default the shipped one is added")
        T.eq(L.desktopOf(noDefault.config, "default").widgets.length, 1, "with its desktop")
        T.eq(L.builtinOf(once.config, "default"), "", "without a shipped Default, Default stays the user's profile")

        // ---- once per start: what the profile in use gets -------------------------
        const later = L.sanitize(Object.assign(JSON.parse(JSON.stringify(adopted.config)), { adopted: ["profileState"] }))
        T.eq(L.settleAction(adopted.config, "default", true, false), "", "a profile with a state keeps it")
        T.eq(L.settleAction(adopted.config, "buchhwin", true, false), "current",
             "the first start of this version over an existing file: a built-in profile in use keeps what is set")
        T.eq(L.settleAction(adopted.config, "buchhwin", true, true), "shipped", "a first start applies its shipped setup")
        T.eq(L.settleAction(later, "buchhwin", true, false), "shipped", "and so does any later start without a state")
        T.eq(L.settleAction(later, "buchhwin", false, false), "current", "unless its file is missing")
        T.eq(L.settleAction(L.withState(later, "default", null), "default", false, true), "current",
             "a profile of the user's takes what is set")

        // ---- not removable; renamed by label only ------------------------------
        T.eq(L.profileNames(L.removeProfile(once.config, "buchhwin")), ["default", "buchhwin"],
             "a built-in profile is not removable")
        T.eq(L.profileNames(L.removeProfile(once.config, "default")), ["buchhwin"],
             "the profile beside it still is")
        const renamed = L.renameProfile(once.config, "buchhwin", "My desk")
        T.eq([L.profileLabel(renamed, "buchhwin"), L.builtinOf(renamed, "buchhwin")], ["My desk", "buchhwin"],
             "renaming changes its label, not its id or its mark")
        const copy = L.duplicateProfile(once.config, "buchhwin", "Copy")
        T.eq(L.builtinOf(copy.config, copy.name), "", "a duplicate is the user's own profile")

        // ---- reset to the shipped state -----------------------------------------
        const edited = L.edit(once.config, "buchhwin", desk => {
            desk.widgets = [{ id: "x", type: "clock", screen: "DP-1" }]
            desk.screens = []
        })
        T.eq(L.desktopOf(edited, "buchhwin").widgets.length, 1, "a built-in profile is the user's to change")
        const back = L.resetProfile(edited, "buchhwin", small.desktop)
        T.eq([L.desktopOf(back, "buchhwin").widgets, L.desktopOf(back, "buchhwin").screens],
             [[], ["DP-1"]], "reset brings back the shipped desktop, as it shipped")
        T.eq(L.builtinOf(back, "buchhwin"), "buchhwin", "it stays the built-in one")
        const userReset = L.desktopOf(L.resetProfile(L.edit(edited, "default", desk => { desk.widgets = [{ id: "y", type: "clock", screen: "DP-1" }] }),
                                                     "default", small.desktop), "default")
        T.eq([userReset.widgets, userReset.screens], [[], []],
             "a profile of the user's ignores a shipped desktop and starts fresh")

        // ---- the settings it writes ---------------------------------------------
        const leaves = P.settingLeaves({
            configVersion: 1,
            appearance: { accent: "#50e2cb", blurStrength: 0.9, gapsIn: 3, theme: "dark" },
            notch: { openDelay: 120 },
            desktop: { dashboardWidth: 900 },
            wallpaper: { path: "~/Pictures/w.webp", folder: "" },
            power: { ac: { lidAction: "nothing" } },
            odd: { list: [1, 2], nothing: null }
        }, "/home/u")
        T.eq(leaves, { "appearance.accent": "#50e2cb", "appearance.blurStrength": 0.9, "appearance.gapsIn": 3,
                       "appearance.theme": "dark", "notch.openDelay": 120,
                       "desktop.dashboardWidth": 900, "wallpaper.path": "/home/u/Pictures/w.webp",
                       "wallpaper.folder": "" },
             "leaf paths, the blur and the gaps among them, without the markers, the machine's power, lists or nulls; home paths expanded")
        T.eq(P.settingLeaves(shipped.settings, "/home/u")["appearance.blurStrength"], 0.5,
             "the shipped settings carry what the modes owned")
        T.eq([P.expandHome("~", "/h"), P.expandHome("~user/x", "/h"), P.expandHome("/abs", "/h")], ["/h", "~user/x", "/abs"],
             "only ~ and ~/ are this home")

        // ---- the global half ----------------------------------------------------
        const withPreset = L.sanitize(Object.assign(JSON.parse(JSON.stringify(once.config)), {
            notchPresets: [{ id: "custom-mine", label: "Mine", layout: L.defaultNotch(), options: {} },
                           { id: "custom-shared", label: "Old", layout: L.defaultNotch(), options: {} }] }))
        const applied = L.applyBuiltinLayout(withPreset, {
            notch: shipped.notch, lock: shipped.lock,
            notchPresets: [{ id: "custom-shared", label: "New", layout: shipped.notch, options: {} }] })
        T.eq(applied.notch, shipped.notch, "the notch is replaced")
        T.eq(applied.lock, shipped.lock, "and the lock screen")
        T.eq(applied.notchPresets.map(preset => preset.id + ":" + preset.label), ["custom-shared:New", "custom-mine:Mine"],
             "a shipped preset replaces one of the same id, the user's own stay")
        T.eq(L.profileNames(applied), L.profileNames(withPreset), "and the profiles are untouched")

        ready.start()
    }

    // ---- LayoutService in the sandbox -------------------------------------------
    // Waits for the layout, the shipped profiles and the state of the profile
    // in use to be settled - and for a shipped Default to have been applied,
    // when there is one (a first start in the sandbox applies it).
    Timer {
        id: ready
        interval: 20
        repeat: true
        onTriggered: {
            root.waits += 1
            const there = LayoutService.loaded && LayoutService.builtinProfiles.buchhwin !== undefined
                && LayoutService.profileNames.indexOf("buchhwin") >= 0
                && LayoutService.stateSettled && !LayoutService.builtinApplying.length
            if (!there && root.waits < 200) return
            stop()
            T.ok(there, "the built-in profile is in the layout once it has loaded (" + Paths.configDir + ")")
            T.eq(LayoutService.profileNames.filter(name => LayoutService.builtinOf(name) === "buchhwin"), ["buchhwin"],
                 "exactly once")
            T.ok(LayoutService.pendingText.indexOf("\"builtin\": \"buchhwin\"") >= 0, "and it is written to the file")
            T.eq(LayoutService.removeProfile("buchhwin"), false, "the service refuses to remove it")
            // The sandbox's first start: Default in use, with its shipped desktop.
            T.eq([LayoutService.activeProfile, SettingsService.value("appearance.panelOpacity")],
                 ["default", 1], "a first start shows Default's opaque panels")
            T.eq(L.desktopOf(LayoutService.config, "default").widgets, [], "without widgets")
            // Round 24: the user's workspace style is the default, in the code
            // and in every shipped profile.
            T.eq([SettingsService.defaultOf("workspaces.style")].concat(["default", "buchhwin", "nothing"].map(
                     name => LayoutService.builtinProfiles[name].settings.workspaces.style)),
                 ["bars", "bars", "bars", "bars"], "workspaces are dots with a glowing capsule by default")
            // Every shipped setting this shell knows is one SettingsService
            // takes: the right type and an allowed value. Otherwise applying
            // the profile logs a "rejected setting" per key and skips it.
            for (const shippedName of ["default", "buchhwin", "nothing"]) {
                const leaves = P.settingLeaves(LayoutService.builtinProfiles[shippedName].settings, Paths.home)
                const refused = Object.keys(leaves).filter(path => {
                    const fallback = SettingsService.defaultOf(path)
                    if (fallback === undefined || typeof fallback === "object") return false
                    const choices = SettingsService.allowed[path]
                    return typeof leaves[path] !== typeof fallback || (choices && choices.indexOf(leaves[path]) < 0)
                })
                T.eq(refused, [], shippedName + ": every shipped setting this shell knows is one it accepts")
            }
            T.eq(LayoutService.applyBuiltin(LayoutService.addProfile("Mine")), false,
                 "a profile that is not built in has nothing to restore")
            T.eq(L.stateOf(LayoutService.config, "buchhwin"), null, "never entered, it keeps no state yet")
            T.eq(LayoutService.setActiveProfile("buchhwin"), true, "switching to it is a switch")
            T.eq(LayoutService.builtinApplying, "buchhwin", "the first time, that applies the whole setup")
            T.eq(LayoutService.applyBuiltin("buchhwin"), false, "and a second request while it runs is refused")
            root.tries = 0
            applied.start()
        }
    }

    Timer {
        id: applied
        interval: 50
        repeat: true
        onTriggered: {
            root.tries += 1
            if (LayoutService.builtinApplying.length && root.tries < 200) return
            stop()
            T.eq(LayoutService.builtinError, "", "applying it went through")
            T.ok(root.appliedSignal, "and said so")
            const shipped = LayoutService.builtinProfiles.buchhwin
            T.eq(SettingsService.value("appearance.accent"), shipped.settings.appearance.accent, "the settings are the shipped ones")
            T.eq(SettingsService.value("notch.openDelay"), shipped.settings.notch.openDelay, "the notch's options too")
            T.eq(LayoutService.notchLayout, shipped.notch, "the notch layout")
            T.eq(LayoutService.lockLayout, shipped.lock, "and the lock screen")
            const state = L.stateOf(LayoutService.config, "buchhwin")
            T.ok(state !== null, "what was applied is its state from now on")
            T.eq(state ? state.settings.appearance.accent : "", shipped.settings.appearance.accent, "the shipped accent in it")
            T.eq(state ? state.notch : null, shipped.notch, "and the shipped notch")
            backupFile.reload()
            T.ok(backupFile.text().indexOf("\"profiles\"") >= 0, "layout.json was backed up first, in the sandbox's state directory")
            fastfetchFile.reload()
            const fastfetch = fastfetchFile.text()
            T.ok(fastfetch.indexOf("\"modules\"") >= 0, "fastfetch.jsonc is in the sandbox's config directory")
            // The export points the logo at ~/.config/buchhwin-shell; a config
            // directory elsewhere gets its own path (home-relative when it is
            // under the home directory).
            const logo = Paths.configDir + "/saturn.txt"
            const expected = logo.indexOf(Paths.home + "/") === 0 ? "~" + logo.slice(Paths.home.length) : logo
            T.ok(fastfetch.indexOf("\"" + expected + "\"") >= 0, "pointing at the logo beside it (" + expected + ")")
            T.eq(LayoutService.undoStack.length, 0, "applying it takes no undo step, and undo starts again")
            // A later edit undone takes the edit back, not a state stored or
            // a marker set after its step.
            const notch = LayoutService.notchLayout
            const before = L.stateOf(LayoutService.config, "default")
            LayoutService.notchResetLayout()
            const marked = JSON.parse(JSON.stringify(L.withState(LayoutService.config, "default",
                { settings: { appearance: { panelColor: "#0a0a0a" } }, notch: null, lock: null })))
            marked.adopted.push("testMarker")
            LayoutService.config = L.sanitize(marked)
            LayoutService.undo()
            T.eq(LayoutService.notchLayout, notch, "undo takes the edit back")
            T.eq(L.stateOf(LayoutService.config, "default").settings.appearance.panelColor, "#0a0a0a",
                 "but not a state stored after its step")
            T.ok(L.hasAdopted(LayoutService.config, "testMarker"), "nor a marker set after it")
            T.eq(L.stateOf(LayoutService.config, "buchhwin").notch, shipped.notch, "the applied state stays")
            const clean = JSON.parse(JSON.stringify(L.withState(LayoutService.config, "default", before)))
            clean.adopted = clean.adopted.filter(name => name !== "testMarker")
            LayoutService.config = L.sanitize(clean)
            kept.start()
        }
    }

    // The user's changes to it stay: out and in again restores them, and
    // nothing is applied a second time.
    Timer {
        id: kept
        interval: 50
        onTriggered: {
            SettingsService.set("appearance.accent", "#123456")
            T.eq(LayoutService.setActiveProfile("default"), true, "back to the user's profile")
            T.eq(LayoutService.builtinApplying, "", "which applies nothing")
            T.ok(SettingsService.value("appearance.accent") !== "#123456", "and puts its own accent back")
            T.eq(L.stateOf(LayoutService.config, "buchhwin").settings.appearance.accent, "#123456",
                 "the built-in profile left keeps the change")
            root.appliedSignal = false
            T.eq(LayoutService.setActiveProfile("buchhwin"), true, "into it again")
            T.eq(LayoutService.builtinApplying, "", "with a state, entering it applies nothing")
            T.eq(SettingsService.value("appearance.accent"), "#123456", "and the change is back")
            T.eq(LayoutService.notchLayout, LayoutService.builtinProfiles.buchhwin.notch, "with its own notch")
            // Restore, in use: the shipped setup again, at once.
            T.eq(LayoutService.applyBuiltin("buchhwin"), true, "Restore in use")
            T.eq(LayoutService.builtinApplying, "buchhwin", "applies the shipped setup")
            T.eq(LayoutService.resetProfile("buchhwin"), false,
                 "and Reset of the profile in use is refused while that runs, like a second Restore")
            root.tries = 0
            restored.start()
        }
    }

    Timer {
        id: restored
        interval: 50
        repeat: true
        onTriggered: {
            root.tries += 1
            if (LayoutService.builtinApplying.length && root.tries < 200) return
            stop()
            const accent = LayoutService.builtinProfiles.buchhwin.settings.appearance.accent
            T.ok(root.appliedSignal, "Restore went through")
            T.eq(SettingsService.value("appearance.accent"), accent, "the shipped accent is back")
            T.eq(L.stateOf(LayoutService.config, "buchhwin").settings.appearance.accent, accent, "and in its state")
            // Restore of a built-in profile not in use forgets its state:
            // nothing that is set now changes, and the next entry is a first.
            T.eq(LayoutService.setActiveProfile("default"), true, "out again")
            const mine = SettingsService.value("appearance.accent")
            T.eq(LayoutService.applyBuiltin("buchhwin"), true, "Restore of the profile not in use")
            T.eq(LayoutService.builtinApplying, "", "runs nothing")
            T.eq(L.stateOf(LayoutService.config, "buchhwin"), null, "and forgets its state")
            T.eq(SettingsService.value("appearance.accent"), mine, "the profile in use keeps its settings")
            leftEarly.start()
        }
    }

    // The profile key pressed twice: into the built-in profile and straight
    // out again before the script has answered. The profile left in keeps
    // its settings, and the built-in one stores none - its setup never
    // arrived, so the next entry applies it.
    Timer {
        id: leftEarly
        interval: 50
        onTriggered: {
            SettingsService.set("appearance.accent", "#010203")
            root.tries = 0
            root.appliedSignal = false
            LayoutService.setActiveProfile("buchhwin")
            T.eq(LayoutService.builtinApplying, "buchhwin", "without a state, into it applies the setup again")
            LayoutService.setActiveProfile("default")
            settled.start()
        }
    }

    Timer {
        id: settled
        interval: 50
        repeat: true
        onTriggered: {
            root.tries += 1
            if (LayoutService.builtinApplying.length && root.tries < 200) return
            stop()
            T.eq(LayoutService.activeProfile, "default", "and out before it answered")
            T.eq(SettingsService.value("appearance.accent"), "#010203", "the profile left in keeps its settings")
            T.ok(!root.appliedSignal, "and nothing was applied")
            T.eq(L.stateOf(LayoutService.config, "buchhwin"), null, "the built-in profile left early stores no state")
            // Reset of a built-in profile not in use: the shipped desktop, and
            // its state forgotten.
            LayoutService.config = L.withState(LayoutService.config, "buchhwin",
                                               L.stateOf(LayoutService.config, "default"))
            const customised = L.stateOf(LayoutService.config, "buchhwin")
            LayoutService.config = L.edit(LayoutService.config, "buchhwin", desk => { desk.widgets = [{ id: "z", type: "clock", screen: "DP-1" }] })
            T.eq(LayoutService.resetProfile("buchhwin"), true, "Reset of the built-in profile not in use")
            T.eq(L.stateOf(LayoutService.config, "buchhwin"), null, "forgets its state, so it comes back shipped")
            T.eq(LayoutService.builtinApplying, "", "and applies nothing while it is not in use")
            T.eq(L.desktopOf(LayoutService.config, "buchhwin").widgets,
                 LayoutService.builtinProfiles.buchhwin.desktop.widgets, "its desktop is the shipped one")
            // The steps hold no states, so the Reset hands the one it forgot
            // to its own: Undo brings it back with the desktop, and the next
            // entry keeps the user's setup rather than applying the shipped one.
            const resetStep = JSON.parse(LayoutService.undoStack[LayoutService.undoStack.length - 1])
            T.eq(Object.keys(resetStep.states || {}), ["buchhwin"], "its step carries that state and no other")
            LayoutService.undo()
            T.eq(L.stateOf(LayoutService.config, "buchhwin"), customised, "undo of the Reset brings the state back")
            T.eq(LayoutService.resetProfile("buchhwin"), true, "and Reset again")
            T.eq(L.stateOf(LayoutService.config, "buchhwin"), null, "forgets it again")
            // The Default profile is the shipped one once its file is there,
            // and the user's own until then.
            if (LayoutService.builtinProfiles["default"] !== undefined)
                T.eq(LayoutService.builtinOf("default"), "default", "with its file shipped, Default is adopted")
            else
                T.eq(LayoutService.builtinOf("default"), "", "without its file, Default stays the user's profile")
            loadTime.start()
        }
    }

    // Once per start, the profile in use without a state: arranged here as a
    // start would find it, then settled again. A later start (the marker in
    // the file) applies the built-in profile's shipped setup.
    Timer {
        id: loadTime
        interval: 50
        onTriggered: {
            const arranged = JSON.parse(JSON.stringify(LayoutService.config))
            arranged.activeProfile = "buchhwin"
            delete arranged.profiles.buchhwin.state
            LayoutService.config = L.sanitize(arranged)
            SettingsService.set("appearance.accent", "#0a0b0c")
            root.appliedSignal = false
            LayoutService.stateSettled = false
            LayoutService.settleActiveState()
            T.eq(LayoutService.builtinApplying, "buchhwin",
                 "a start in the built-in profile without a state applies its shipped setup")
            root.tries = 0
            loadApplied.start()
        }
    }

    Timer {
        id: loadApplied
        interval: 50
        repeat: true
        onTriggered: {
            root.tries += 1
            if (LayoutService.builtinApplying.length && root.tries < 200) return
            stop()
            const accent = LayoutService.builtinProfiles.buchhwin.settings.appearance.accent
            T.ok(root.appliedSignal, "it went through")
            T.eq(SettingsService.value("appearance.accent"), accent, "the shipped accent")
            T.eq(L.stateOf(LayoutService.config, "buchhwin").settings.appearance.accent, accent, "stored as its state")
            // The first start of this version over an existing layout file
            // (no marker; the sandbox's own start was a first one): the
            // built-in profile in use keeps what is set.
            const arranged = JSON.parse(JSON.stringify(LayoutService.config))
            delete arranged.profiles.buchhwin.state
            arranged.adopted = arranged.adopted.filter(name => name !== "profileState")
            LayoutService.config = L.sanitize(arranged)
            SettingsService.set("appearance.accent", "#0d0e0f")
            LayoutService.freshLayout = false
            LayoutService.stateSettled = false
            LayoutService.settleActiveState()
            T.eq(LayoutService.builtinApplying, "", "the first start over an existing file applies nothing")
            T.eq(L.stateOf(LayoutService.config, "buchhwin").settings.appearance.accent, "#0d0e0f",
                 "the built-in profile in use keeps what is set as its state")
            T.ok(L.hasAdopted(LayoutService.config, "profileState"), "and the marker is in the file from then on")
            failed.start()
        }
    }

    // A run that failed (profile-apply.py's answer, handed in as the process
    // would): the built-in profile in use stops waiting for its shipped
    // setup and keeps what is set, like one of the user's, until Restore; the
    // error is that profile's own. Then one that went through, on a machine
    // without the shipped cursor theme and on one with it.
    Timer {
        id: failed
        interval: 50
        onTriggered: {
            const arranged = JSON.parse(JSON.stringify(LayoutService.config))
            delete arranged.profiles.buchhwin.state
            LayoutService.config = L.sanitize(arranged)
            SettingsService.setAll({ "appearance.accent": "#0c0d0e", "appearance.cursorTheme": "breeze_cursors" })
            T.ok(LayoutService.waitingForShipped("buchhwin"), "a built-in profile in use without a state waits for its setup")
            LayoutService.finishBuiltin("buchhwin", "buchhwin", 1, '{"ok": false, "error": "backup failed, nothing changed"}')
            T.eq(LayoutService.builtinErrorOf("buchhwin"), "backup failed, nothing changed", "a failed run says why, for that profile")
            T.eq(LayoutService.builtinErrorOf("default"), "", "and not for every built-in one")
            T.ok(!LayoutService.waitingForShipped("buchhwin"), "it waits no longer")
            T.eq(L.stateOf(LayoutService.config, "buchhwin").settings.appearance.accent, "#0c0d0e",
                 "and keeps what is set as its state")
            T.eq(SettingsService.value("appearance.accent"), "#0c0d0e", "nothing that is set changes")
            LayoutService.notchResetLayout()
            const cursor = LayoutService.builtinProfiles.buchhwin.settings.appearance.cursorTheme
            LayoutService.finishBuiltin("buchhwin", "buchhwin", 0,
                '{"ok": true, "apps": {}, "cursor": {"theme": "' + cursor + '", "installed": false}}')
            T.eq(LayoutService.builtinErrorOf("buchhwin"), "", "one that went through clears its error")
            T.eq(SettingsService.value("appearance.accent"), LayoutService.builtinProfiles.buchhwin.settings.appearance.accent,
                 "and applies the shipped settings")
            T.eq(SettingsService.value("appearance.cursorTheme"), "breeze_cursors",
                 "but not a cursor theme this machine does not have")
            T.eq(LayoutService.undoStack.length, 0, "and the undo steps from before it are gone")
            LayoutService.finishBuiltin("buchhwin", "buchhwin", 0,
                '{"ok": true, "apps": {}, "cursor": {"theme": "' + cursor + '", "installed": true}}')
            T.eq(SettingsService.value("appearance.cursorTheme"), cursor, "one it has is applied")
            T.finish("BuiltinProfileTest")
        }
    }
}
