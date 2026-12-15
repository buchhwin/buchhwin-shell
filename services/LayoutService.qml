pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "LayoutLogic.js" as Logic
import "settings/ScopeLogic.js" as Scope
import "../config/migrations/Migrations.js" as Migrations

// The layout (layout.json, schema v5). A **profile** holds its control
// center's tiles and its dashboard's cards, and the rest of what is set with
// it in its state. Until round 20 it held five modes of a desktop
// (config/migrations/v3_to_v4.js), until round 26 widgets on the wallpaper
// too; ProfileLogic says which settings a profile keeps. The notch is the
// one surface at the top of every desktop since round 26 (v4_to_v5.js), and
// nothing in the layout is arranged in the shell any more: each surface
// shows the stored list.
//
// Migrations and read-only protection as before.
Singleton {
    id: root

    // A new object with every change, never changed in place.
    property var config: Migrations.emptyConfig()
    property bool loaded: false
    property bool readOnly: false
    property string readOnlyReason: ""
    // Why layout.json is there but could not be read (its mode, a file root
    // owns, a directory in its place), "" otherwise. That is no fresh layout:
    // read-only like a file from a newer version, so the next change is not
    // written over it; the watch reading it later ends it (SettingsService
    // does the same for settings.json).
    property string unreadableReason: ""
    // A write that fails says so once a start.
    property bool saveFailedWarned: false
    // Settings > Dock's Undo of a preset (applyDockPreset), the one undo
    // there is since the layout editor went (round 26): the dock's steps,
    // JSON strings, newest last.
    property var undoStack: []
    // The profiles, the user's list.
    readonly property var profileNames: Logic.profileNames(config)
    readonly property string activeProfile: config.activeProfile || Logic.DEFAULT_PROFILE
    readonly property string activeProfileLabel: Logic.profileLabel(config, activeProfile)
    readonly property string layoutPath: Paths.configDir + "/layout.json"

    // The desktop of the active profile: the profile itself, every desktop
    // field in it (LayoutLogic.desktopOf).
    function activeDesktop() {
        return Logic.desktopOf(config, activeProfile)
    }

    // Collapsed notch per screen ({ x, y, width, height }, screen-relative),
    // reported by the notch: panels open centred below it.
    property var notchRects: ({})

    // ---- the dock's zones and pins -------------------------------------------
    // The dock (shell/dock/Dock.qml) is laid out as the pill bar was - zones
    // of pills of widgets - and lives outside the desktop like the notch: one dock in
    // use, kept in a profile's state. Its options are settings (dock.*). The
    // zones are a preset's (Settings > Dock); the pins are the user's. (The
    // layout editor arranged the zones until round 26.)
    readonly property var dockLayout: config.dock || Logic.defaultDock()
    // False, with no undo step and no write, when the operation changed
    // nothing: a pin refused (the limit, an id no entry can have), a drag
    // dropped where it started. Every such call used to leave an empty step
    // behind and rewrite layout.json.
    function changeDockLayout(operation) {
        if (readOnly) return false
        const args = Array.prototype.slice.call(arguments, 1)
        const before = Logic.copyDock(dockLayout)
        const after = Logic.copyDock(operation.apply(null, [Logic.copyDock(dockLayout)].concat(args)))
        if (JSON.stringify(after) === JSON.stringify(before)) return false
        beginChange()
        setDock(after)
        save()
        return true
    }
    function setDock(dock) {
        if (readOnly) return false
        config = Logic.withDock(config, dock)
        return true
    }
    function dockPin(pin, index) { return changeDockLayout(Logic.dockPinAt, pin, index) }
    function dockUnpin(pin) { return changeDockLayout(Logic.dockUnpin, pin) }
    // Whether the dock would take this id as a pin at all (LayoutLogic.
    // dockPinName): a menu offers "Pin to dock" switched off for one it would
    // refuse, rather than a row that does nothing.
    function dockPinnable(pin) { return Logic.dockPinName(pin).length > 0 }
    readonly property bool dockHasStart: Logic.dockHasType(dockLayout, "start")
    readonly property int dockPinLimit: Logic.DOCK_PIN_LIMIT
    readonly property bool dockPinsFull: (dockLayout.pins || []).length >= Logic.DOCK_PIN_LIMIT

    // ---- dock presets -----------------------------------------------------
    // A whole dock at once: its layout and the options that shape it
    // (LayoutLogic.DOCK_PRESET_OPTIONS). The user's own pins stay; a preset's
    // pins only replace the defaults (LayoutLogic.dockFromPreset). Files in
    // config/dock-presets/, in the picker's order: the taskbar first, then
    // the dock as it was before there were presets.
    //
    // Applying one is a single undo step, the layout and the settings
    // together: the dock options it changes go into the step as they were
    // (beginChange's `settings`). `enable` switches the dock on in the same
    // step (Settings > Dock's cards: choosing a dock is asking for one), and
    // dock.enabled is in the step either way, so undoing a preset that was
    // switched on beside it switches it off.
    readonly property var builtinDockPresetNames: ["taskbar", "dock"]
    property var builtinDockPresets: []
    function dockPreset(id) {
        for (const preset of builtinDockPresets) if (preset.id === id) return preset
        return null
    }
    function applyDockPreset(id, enable) {
        const preset = dockPreset(id)
        if (!preset || readOnly) return false
        const before = { "dock.enabled": SettingsService.value("dock.enabled") }
        for (const key of Logic.DOCK_PRESET_OPTIONS) before["dock." + key] = SettingsService.value("dock." + key)
        beginChange(before)
        setDock(Logic.dockFromPreset(dockLayout, preset.layout))
        const values = {}
        for (const key of Object.keys(preset.options)) values["dock." + key] = preset.options[key]
        if (enable === true) values["dock.enabled"] = true
        if (Object.keys(values).length) SettingsService.setAll(values)
        save()
        return true
    }

    // ---- the notch ----------------------------------------------------------
    // The notch's strip: what the closed notch shows, in its order. Outside
    // the desktop, because there is one notch in use - the rest of its
    // options are in settings.json, which cannot hold a list at all (see the
    // note in LayoutLogic). Each profile keeps its own in its state and puts
    // it back here when it is entered (enterProfile). Fixed since round 26:
    // the notch editor, its presets and the arranged open notch are gone.
    readonly property var notchLayout: config.notch || Logic.defaultNotch()

    // The lock screen's grid. Outside the desktop like the notch (and kept in a
    // profile's state like it): there is one lock screen whatever the desktop
    // says about monitors. The lock screen itself is another process and only
    // ever reads this file. What it shows is the stored list, fixed since
    // round 26 (stage B3): the arrangement in Settings is gone.
    readonly property var lockLayout: config.lock || Logic.defaultLock()
    readonly property var lockTypes: Logic.lockTypes(lockLayout)
    readonly property var lockItems: Logic.lockItems(lockLayout)

    // The control center's tiles and the dashboard's cards: the active
    // profile's stored lists, read only since round 26 (stage B3) - the
    // panels' arrange modes, pickers and grips are gone. The panels' sizes
    // stay what settings.json says (desktop.quickWidth/Height,
    // desktop.dashboardWidth/Height).
    readonly property var quick: activeDesktop().quick || Logic.defaultQuick()
    readonly property var quickTypes: Logic.quickTypes(quick)
    readonly property var quickItems: Logic.quickItems(quick)

    readonly property var dashboard: activeDesktop().dashboard || Logic.defaultDashboard()
    readonly property var dashboardTypes: Logic.dashboardTypes(dashboard)
    readonly property var dashboardItems: Logic.dashboardItems(dashboard)

    // Where a widget sits on the dock, by screen: every item on it reports
    // (Pill.reportRects), so the start menu and a panel opened by a key can
    // come out of the item a click would have used. A pill takes back only
    // what it reported itself, so two items of one type no longer wipe each
    // other's report; the last report wins.
    property var dockItemRects: ({})
    function reportDockItemRect(screenName, type, rect) {
        const key = screenName + "/" + type
        if (JSON.stringify(dockItemRects[key] || null) === JSON.stringify(rect)) return
        const next = Object.assign({}, dockItemRects)
        if (rect === null) delete next[key]
        else next[key] = rect
        dockItemRects = next
    }
    function dockItemRect(screenName, type) {
        return dockItemRects[screenName + "/" + type] || null
    }

    function reportNotchRect(screenName, rect) {
        const current = notchRects[screenName] || null
        if (JSON.stringify(current) === JSON.stringify(rect)) return
        const next = Object.assign({}, notchRects)
        next[screenName] = rect
        notchRects = next
    }

    function notchRect(screenName) {
        return notchRects[screenName] || null
    }

    // How far the notch reaches into a screen from its own edge, or -1.
    // `notchEdge` says which edge that is: the top unless it was dragged to
    // a side.
    function notchInset(screenName) {
        const rect = notchRect(screenName)
        // On a side (round 25) it reaches in from that edge: the tab's depth.
        if (rect && NotchService.sideOn(screenName)) return rect.width
        return rect ? rect.y + rect.height : -1
    }

    function notchEdge(screenName) {
        return notchRect(screenName) ? NotchService.edgeOn(screenName) : "top"
    }

    // ---- persistence -------------------------------------------------------

    function load() {
        const text = layoutFile.text()
        // The watch reads back every write of our own, and that text is what
        // `config` already holds (the write timer keeps it as fileText).
        // Parsed, migrated and sanitized again, it bought a new config that
        // re-ran every binding on the layout, after every edit. Nothing waits
        // for that read: the one-shots, the built-in profiles and the settling
        // all ran on the config it was written from, and a file this shell
        // wrote is never one to migrate.
        if (loaded && text === fileText) { ownWrites = []; return }
        // An older write of ours read back late (see ownWrites): the newer
        // one is on its way.
        if (loaded && ownWrites.indexOf(text) >= 0) return
        // A reload can catch the file while it is being replaced (empty, missing
        // or half written): keep the current layout rather than resetting to an
        // empty one that the next change would save over the user's pills and
        // widgets. Read-only too: an editor that empties the file before it
        // writes it ended the read-only state on nothing, and the one-shots
        // then saved over the user's fix.
        if (loaded && !text.trim().length) return
        const result = Migrations.migrate(text)
        if (loaded && !readOnly && !result.ok) {
            console.warn("buchhwin-shell: layout file unreadable, keeping current layout:", result.error)
            return
        }
        fileText = text
        ownWrites = []
        readOnly = result.readOnly || unreadableReason.length > 0
        readOnlyReason = unreadableReason.length ? unreadableReason : result.error || ""
        if (readOnly)
            console.warn("buchhwin-shell: layout is read-only:", readOnlyReason)
        // Every migration keeps the file it read, named after the version it
        // was. It used to be v1 only, which was right while v1 was the only
        // migration there had ever been; a migration that turns out to be
        // wrong is exactly the moment the old file is worth having, and that
        // is not something the first one has a monopoly on.
        const migrated = result.ok && result.changed && result.from >= 1
        backupVersion = migrated ? result.from : 0
        config = Logic.sanitize(result.config)
        if (!loaded) layoutWasEmpty = result.ok && result.blank === true && !unreadableReason.length
        loaded = true
        decideFresh()
        adoptOnce()
        ensureBuiltinProfiles()
        if (migrated) {
            pendingBackup = text
            backupTimer.restart()
            if (result.from < 4) backupBeforeV4(text)
            save()
        }
        settleActiveState()
    }

    // Every one-shot in one pass, with one write of each file at the end: two
    // writes of the same file in the same turn of the event loop drop the
    // first one, which Quickshell says in the log and the smoke test fails on.
    function adoptOnce() {
        if (readOnly || !loaded || !SettingsService.trusted || !freshDecided) return
        let touched = false
        if (dropAgendaCards()) touched = true
        if (seedNotchSize()) touched = true
        if (seedScreens()) touched = true
        if (seedColorFilter()) touched = true
        if (growLockClock()) touched = true
        if (touched) save()
    }

    // dock.screens and notch.screens are a profile's since round 21: each
    // stored profile gets the screens the session uses now, once (round 22),
    // rather than "" - every screen - on its next entry.
    function seedScreens() {
        if (Logic.hasAdopted(config, "screensPerProfile")) return false
        config = Logic.sanitize(Logic.seedProfileKeys(config, { "dock.screens": SettingsService.value("dock.screens"),
                                                                "notch.screens": SettingsService.value("notch.screens") },
                                                      "screensPerProfile"))
        return true
    }

    // The colour filter is a profile's since round 22: each stored profile
    // gets the one set now, once, rather than the default on its next entry.
    function seedColorFilter() {
        if (Logic.hasAdopted(config, "colorFilterPerProfile")) return false
        config = Logic.sanitize(Logic.seedProfileKeys(config, { "display.colorFilter": SettingsService.value("display.colorFilter"),
                                                                "display.colorFilterOn": SettingsService.value("display.colorFilterOn") },
                                                      "colorFilterPerProfile"))
        return true
    }

    // The lock clock at its old start size takes the new one, once
    // (LayoutLogic.growLockClock).
    function growLockClock() {
        if (Logic.hasAdopted(config, "lockClockCell")) return false
        config = Logic.sanitize(Logic.growLockClock(config))
        return true
    }

    // notch.size is a profile's since round 22: each stored profile gets the
    // step shown now, once, rather than the default on its next entry.
    function seedNotchSize() {
        if (Logic.hasAdopted(config, "notchSizePerProfile")) return false
        config = Logic.sanitize(Logic.seedNotchSize(config, SettingsService.value("notch.size")))
        return true
    }

    // The dashboard's "Week and day" card is gone - the dashboard always shows
    // the month now, so the card could only ever draw nothing and leave a hole
    // in the grid. A card the catalogue no longer knows is not removed on load
    // in general (the dashboard also accepts widgets, and `sanitize`
    // cannot ask the registry), so this one is taken out by name, once.
    function dropAgendaCards() {
        if (Logic.hasAdopted(config, "dashboardAgenda")) return false
        const next = JSON.parse(JSON.stringify(config))
        for (const profileName of Object.keys(next.profiles)) {
            const surface = next.profiles[profileName].dashboard
            if (!surface || !Array.isArray(surface.dashboard)) continue
            surface.dashboard = surface.dashboard.filter(
                pill => !(pill.items && pill.items[0] && pill.items[0].type === "agenda"))
        }
        next.adopted = Logic.withAdopted(next, "dashboardAgenda")
        config = Logic.sanitize(next)
        return true
    }

    Connections {
        target: SettingsService
        // Trusted: read, writable and not the defaults of a file that did
        // not parse (SettingsService.trusted) - nothing is stored from those.
        function onTrustedChanged() {
            if (!SettingsService.trusted) return
            root.noteSettings()
            root.ensureBuiltinProfiles()
            root.adoptOnce()
            root.settleActiveState()
        }
    }
    // A shell whose settings were in before this service was made.
    Component.onCompleted: if (SettingsService.trusted) noteSettings()

    // One write per turn of the event loop, and never from inside the load
    // that is finishing. `load()` and `adoptOnce()` run from the file's own
    // `loaded` handler, and a `setText` from there wrote the file inside the
    // callback of the read being finished - the FileView drops that read and
    // Quickshell logs "got operation finished from dropped operation", which
    // the smoke test fails on (docs/testing.md > Pitfalls; SettingsService
    // writes the same way). The text is taken when the write is asked for,
    // not when it runs, so a reload that lands in between cannot put an
    // older layout back on disk.
    // `config` is a sanitize result whenever it is set here (load, every
    // edit, every profile operation), so it is written as it is: checking it
    // a second time was a third of every edit's cost.
    property string pendingText: ""
    function save() {
        if (readOnly || !loaded) return false
        pendingText = JSON.stringify(config, null, 2) + "\n"
        writeTimer.restart()
        return true
    }
    // The file as last read or written, for the backup before a profile
    // switch (backupToday); see SettingsService.fileText.
    property string fileText: ""
    // Our writes the watch has not read back yet, the last few
    // (SettingsService.ownWrites says why).
    property var ownWrites: []
    Timer {
        id: writeTimer
        interval: 0
        onTriggered: {
            layoutFile.setText(root.pendingText)
            root.fileText = root.pendingText
            root.ownWrites = root.ownWrites.concat([root.pendingText]).slice(-4)
        }
    }
    // The copy a migration keeps of the file it read, written the same way
    // and for the same reason: it is asked for from `load()`.
    property string pendingBackup: ""
    Timer { id: backupTimer; interval: 0; onTriggered: backupFile.setText(root.pendingBackup) }

    // ---- undo: the dock's steps -----------------------------------------
    // A step before a change to the dock (a preset, a pin): the dock as it
    // is now, and `settings` this step's change alone takes along, by path,
    // as they were before it (applyDockPreset). The one Undo is Settings >
    // Dock's, offered while the preset's step is still the newest. Until
    // round 26 every edit of the layout editor took a step - widgets, the
    // notch and its options, the panels, the profiles - and Ctrl+Z in the
    // editor took them back.
    function beginChange(settings) {
        if (readOnly) return
        const step = { dock: config.dock }
        if (settings && Object.keys(settings).length) step.settings = settings
        const next = undoStack.slice()
        next.push(JSON.stringify(step))
        if (next.length > 30) next.shift()
        undoStack = next
    }

    function undo() {
        if (!undoStack.length || readOnly) return
        const next = undoStack.slice()
        const step = JSON.parse(next.pop())
        setDock(step.dock || Logic.defaultDock())
        const restored = Logic.undoSettings(step)
        if (Object.keys(restored).length) SettingsService.setAll(restored)
        undoStack = next
        save()
    }

    // ---- profiles ------------------------------------------------------------

    // Where a setting path is kept, as a settings row or section says it
    // (SettingRow, SettingsSection): the same in every profile, or the
    // profile's own.
    function scopeNote(path) {
        return Scope.note(path)
    }

    // ---- the profile: the level above --------------------------------------
    // A profile keeps everything the user sets: its control center and
    // dashboard in its own fields, and the rest in `state` (LayoutLogic.sanitizeProfileState) - every setting
    // that is a profile's (ProfileLogic.isProfileSetting), the notch and the
    // lock screen. The settings and the global notch and lock layouts are
    // what is live; a profile's state is a copy of them, taken when the
    // profile is left and put back when it is entered.

    // The state as it is right now, in the form a profile keeps it.
    function currentState() {
        return Logic.sanitizeProfileState({ settings: SettingsService.sanitized(), notch: config.notch, dock: config.dock,
                                            lock: config.lock, wallpaperScreens: WallpaperService.state.screens })
    }

    // A state's or a shipped profile's settings, every one a profile owns:
    // what it names, and the default for what it does not
    // (ProfileLogic.completeLeaves) - the dock of the profile left must not
    // come along. Through the migrations settings.json goes through first, so
    // a state stored before one keeps the user's choice (LayoutLogic.
    // migrateSettings), and with the defaults' home paths as they are
    // (LayoutLogic.profileLeaves).
    function profileLeaves(tree) {
        return Logic.profileLeaves(Logic.migrateSettings(tree), SettingsService.defaults, Paths.home)
    }

    // The settings of a state (or of a shipped profile) this shell knows, as
    // it would take them - a value it refuses (the wrong type, one `allowed`
    // does not list) is the default rather than the setting of the profile
    // left - and that differ from what is set. A key from a newer shell is
    // left out here rather than warned about one by one in SettingsService.
    // `leaves` come complete (profileLeaves): a key the state does not name
    // is there at its default.
    function knownValues(leaves) {
        return Logic.knownSettings(leaves, path => SettingsService.defaultOf(path), SettingsService.allowed,
                                   path => SettingsService.value(path))
    }

    // A built-in profile without a state has not had its shipped one yet:
    // entered for the first time, its setup is being applied (one that could
    // not be takes what is set, finishBuiltin). Left now, it must not store
    // what happens to be set - that is the profile it came from - or the
    // shipped setup would never arrive.
    function waitingForShipped(name) {
        const id = Logic.builtinOf(config, name)
        return id.length > 0 && builtinProfiles[id] !== undefined && !Logic.stateOf(config, name)
    }

    function setActiveProfile(name) {
        if (profileNames.indexOf(name) < 0 || readOnly) return false
        // Naming the profile one is already in changes nothing - it is not a
        // request to put its stored state back over what is set; Restore is.
        if (name === activeProfile) return true
        // A state taken before settings.json has been read would be the
        // defaults, stored over the profile being left - and so would one
        // taken while it cannot be read or did not parse.
        if (!loaded || !SettingsService.trusted) return false
        // A copy of the top two levels: enterProfile changes nothing deeper.
        const next = Object.assign({}, config, { profiles: Object.assign({}, config.profiles) })
        if (!waitingForShipped(activeProfile))
            next.profiles[activeProfile] = Object.assign({}, config.profiles[activeProfile], { state: currentState() })
        enterProfile(next, name)
        return true
    }

    // The switch itself, on a copy of the config the caller has already
    // changed: the state of the profile left stored (setActiveProfile), or
    // the profile left removed (removeProfile).
    //
    // Into a profile with a state: its settings - all a profile owns, the
    // default for one the state does not name (profileLeaves) -, notch, dock
    // and lock screen are put back. Into one without: a profile of the user's keeps what is set
    // and takes it as its state (a new profile starts from the session it was
    // made in, not from defaults); a built-in one gets its shipped setup
    // (startBuiltin), which becomes its state once it is in.
    //
    // One save of layout.json, and one write of settings.json: the state's
    // settings go in one `setAll` (pitfall 3), which also re-runs every
    // binding on a setting once rather than once per setting.
    //
    // `next` is the caller's own copy of the top level and of `profiles`;
    // the profiles in it may still be the config's own objects, so nothing
    // below them is changed here.
    function enterProfile(next, name) {
        const stored = next.profiles[name] ? next.profiles[name].state || null : null
        const id = Logic.builtinOf(next, name)
        const shipped = !stored && id.length > 0 && builtinProfiles[id] !== undefined
        // First, while nothing has changed yet - unless a shipped setup is
        // about to be applied: profile-apply.py backs the files up itself,
        // and the two started in the same turn raced for the same
        // backup-<day>. Its copy is of the files this switch has written,
        // which loses nothing: the profile left is in it, with its state.
        if (!shipped) backupToday()
        // An undo step from the profile left would put its dock back under
        // the settings of this one, and the next switch would store that mix
        // as its state. Undo starts again in every profile.
        undoStack = []
        next.activeProfile = name
        if (!stored && !shipped) {
            next.profiles = Object.assign({}, next.profiles)
            next.profiles[name] = Object.assign({}, next.profiles[name], { state: currentState() })
        }
        // Every profile and state the switch does not touch stays the object
        // it was (LayoutLogic.sanitize with the config it came from).
        config = stored ? Logic.restoreStateLayout(next, stored, config) : Logic.sanitize(next, config)
        const values = stored ? knownValues(profileLeaves(stored.settings)) : {}
        if (Object.keys(values).length) SettingsService.setAll(values)
        // The monitors' own wallpapers are the profile's (round 22): none for
        // a state stored before they were. A shipped setup names none either,
        // so the profile left does not lend it its pictures while it is
        // applied (finishBuiltin clears them again for a reset).
        if (stored) WallpaperService.setScreens(stored.wallpaperScreens || {})
        else if (shipped) WallpaperService.setScreens({})
        save()
        if (shipped) startBuiltin(id, name)
    }

    // ---- once per start: the profile in use and its state ------------------
    // When the layout, the settings and every shipped profile are in (read or
    // missing), the profile in use gets a state if it has none, so the one
    // in use before the first switch - Default with its notch - holds what it
    // is now rather than nothing.
    //
    // A built-in one without a state gets its shipped setup instead (with the
    // backup first, as on entering it): on a first start that makes Default
    // the shipped Default. Not on the first start of this version over an
    // existing layout file, though (LayoutLogic.settleAction): an update must
    // not put a shipped setup back over what the user has.
    property bool stateSettled: false
    // id -> true once its profile.json has been read or found missing.
    property var builtinRead: ({})
    // A first start: layout.json and settings.json were both missing or
    // empty on their first read. The layout alone is not enough - a layout
    // file lost beside the user's settings is not a new user, and the
    // shipped Default's desktop and setup would replace a desktop the settings
    // still describe. Decided once both have been read, in whichever order
    // they arrive (`decideFresh`); the adoptions, the built-in profiles and
    // the settling below wait for that, and the settling ends it - a layout
    // read again later in the session is not a first start.
    property bool freshLayout: false
    property bool freshDecided: false
    // What the two first reads found. The settings are taken the moment they
    // load, before anything has written them, so their text is still the
    // file's (SettingsService.fileText follows every write after that).
    property bool layoutWasEmpty: false
    property bool settingsSeen: false
    property bool settingsWereEmpty: false

    function noteSettings() {
        if (settingsSeen) return
        settingsSeen = true
        settingsWereEmpty = !SettingsService.fileText.trim().length
        decideFresh()
    }

    function decideFresh() {
        if (freshDecided || !loaded || !settingsSeen) return
        freshDecided = true
        freshLayout = layoutWasEmpty && settingsWereEmpty
    }

    function settleActiveState() {
        if (stateSettled || !loaded || readOnly || !SettingsService.trusted || !freshDecided) return
        if (!builtinProfileNames.every(id => builtinRead[id] === true)) return
        stateSettled = true
        const name = activeProfile
        const id = Logic.builtinOf(config, name)
        const action = Logic.settleAction(config, name, builtinProfiles[id] !== undefined, freshLayout)
        // Everything that asks has asked by now: the built-in profiles were
        // added as each file was read, and the one-shots ran with the second
        // of the two files.
        freshLayout = false
        if (!action.length && Logic.hasAdopted(config, "profileState")) return
        const next = JSON.parse(JSON.stringify(config))
        next.adopted = Logic.withAdopted(next, "profileState")
        if (action === "current") next.profiles[name].state = currentState()
        config = Logic.sanitize(next)
        save()
        if (action === "shipped") startBuiltin(id, name)
    }

    function markBuiltinRead(id) {
        const next = Object.assign({}, builtinRead)
        next[id] = true
        builtinRead = next
        settleActiveState()
    }

    // ---- a backup before the first switch of a day ---------------------------
    // A switch rewrites settings.json from the profile entered. Nothing is
    // lost by that - the profile left keeps it as its state - but a mistake
    // in that would be, so the first switch of each day keeps both files in
    // the state directory first, as backup-<YYYY-MM-DD> (profile-apply.py
    // --backup-stdin; an existing backup of the day is never written into).
    //
    // The texts are taken now and handed over on stdin, not copied from disk
    // by the helper: its start is slower than the write timers below, and a
    // copy made after them would be of the files the switch just wrote.
    property string backupDay: ""

    function backupToday() {
        const day = Qt.formatDate(new Date(), "yyyy-MM-dd")
        if (backupDay === day || backupProc.running || !loaded) return
        backupDay = day
        backupProc.request = JSON.stringify({ "settings.json": SettingsService.fileText,
                                              "layout.json": fileText })
        backupProc.command = ["python3", Paths.script("profile-apply.py"), "--backup-stdin",
                              "--backup-dir", Paths.stateDir]
        backupProc.running = true
    }

    Process {
        id: backupProc
        property string request: "{}"
        stdinEnabled: true
        stderr: ErrorLog { label: "LayoutService.backupProc" }
        stdout: StdioCollector {}
        onStarted: {
            write(request + "\n")
            stdinEnabled = false
        }
        // Opened again for the next run; a backup that failed is tried again
        // on the next switch rather than counted as the day's.
        onExited: code => {
            stdinEnabled = true
            if (code !== 0) {
                console.warn("buchhwin-shell: the backup before a profile switch failed:", code)
                root.backupDay = ""
            }
        }
    }

    // The layout as it was before its modes went (v3 to v4, round 20) is kept
    // once more, in the backup directory beside the day's backups of a
    // profile switch: backup-<day>/layout.before-r20.json. The copy
    // layout.v3.backup.json beside layout.json is written over by the next
    // migration from the same version (a v3 file put back by hand); this one
    // is never written over (profile-apply.py --backup-stdin). The text is
    // the file as it was read, handed over before the first write.
    function backupBeforeV4(text) {
        if (backupProc.running || !text.trim().length) return
        backupProc.request = JSON.stringify({ "layout.before-r20.json": text })
        backupProc.command = ["python3", Paths.script("profile-apply.py"), "--backup-stdin",
                              "--backup-dir", Paths.stateDir]
        backupProc.running = true
    }

    // A profile's own name, for a list that is not the active one.
    function profileLabelOf(name) {
        return Logic.profileLabel(config, name)
    }

    // A profile only ever adds, duplicates, renames, removes or resets.
    //
    // A new profile has no state: entered the first time, it keeps the
    // settings, notch and lock screen in use then (enterProfile).
    function addProfile(label) {
        if (readOnly) return ""
        const step = Logic.addProfile(config, label)
        config = step.config
        save()
        return step.name
    }

    // A copy with the source's state: the profile in use is copied as it is
    // set now, any other with the state it was left with.
    function duplicateProfile(name, label) {
        if (readOnly) return ""
        // A built-in profile without a state of its own (never entered, or
        // forgotten by Restore) is copied with its shipped setup (round 22),
        // as entering it would have set it up; the one in use as it is now.
        const shipped = waitingForShipped(name) ? Logic.shippedState(builtinProfiles[Logic.builtinOf(config, name)]) : null
        const state = shipped ? shipped : name === activeProfile && SettingsService.trusted ? currentState() : null
        const step = Logic.duplicateProfile(config, name, label, state)
        config = step.config
        save()
        return step.name
    }

    function renameProfile(name, label) {
        if (readOnly) return false
        config = Logic.renameProfile(config, name, label)
        save()
        return true
    }

    // Removing the profile in use is a switch to the one that takes its place
    // (the first left), with that one's state put back - and without storing
    // the state of the one removed, which goes with it.
    function removeProfile(name) {
        if (readOnly || profileNames.length < 2 || isBuiltinProfile(name)) return false
        if (name === activeProfile) {
            if (!loaded || !SettingsService.trusted) return false
            const next = Logic.removeProfile(config, name)
            enterProfile(JSON.parse(JSON.stringify(next)), next.activeProfile)
            return true
        }
        // Its state leaves with it.
        config = Logic.removeProfile(config, name)
        save()
        return true
    }

    // Back to the factory state: the default control center and dashboard.
    // Asked for explicitly, because Default itself gets changed and there was
    // no way back from that. A built-in profile goes back to the ones it
    // shipped with, and not before those have been read: the defaults in
    // their place would be a reset to the wrong state.
    //
    // A built-in profile also brings back its shipped state: at once when it
    // is the profile in use (startBuiltin, with its backup), otherwise by
    // forgetting the stored one, so entering it applies the shipped setup as
    // the first time did. A profile of the user's keeps its state (see
    // LayoutLogic.resetProfile).
    function resetProfile(name) {
        if (readOnly || profileNames.indexOf(name) < 0) return false
        const id = Logic.builtinOf(config, name)
        const shipped = id.length && builtinProfiles[id] ? builtinProfiles[id].desktop : null
        if (id.length && !shipped) return false
        // Not while a shipped setup is being applied, like Restore: the run
        // in flight is refused a second start (startBuiltin), and the reset
        // would bring back the desktop without the rest.
        if (id.length && name === activeProfile && (applyProc.running || builtinApplying.length)) return false
        // A built-in one not in use forgets its state below: the day's
        // backup first, as Restore takes one for the same forgetting
        // (applyBuiltin).
        if (id.length && name !== activeProfile && Logic.stateOf(config, name)) backupToday()
        config = Logic.resetProfile(config, name, shipped)
        if (id.length && name !== activeProfile) config = Logic.withState(config, name, null)
        save()
        if (id.length && name === activeProfile) startBuiltin(id, name)
        return true
    }

    // ---- built-in profiles ---------------------------------------------------
    // Profiles the repository ships, read from config/builtin-profiles/<id>/
    // the way the dock presets are read from config/dock-presets/. Each one
    // is always in the layout file (added once it has loaded), cannot be
    // removed, and resets to what it shipped with. "default" is the Default
    // profile every layout has (adopted, see LayoutLogic.addBuiltinProfiles),
    // "buchhwin" the user's own setup; both are written by
    // scripts/profile-export.py. A missing file is a profile that is not built
    // in yet, and everything about it stays as it was.
    readonly property var builtinProfileNames: ["default", "buchhwin", "nothing"]
    // id -> the shipped profile, sanitized (LayoutLogic.sanitizeBuiltinProfile).
    property var builtinProfiles: ({})
    // The id being applied right now, "" when none is; and why the last
    // attempt applied nothing, for the Profiles page.
    property string builtinApplying: ""
    property string builtinError: ""
    // The same per built-in id, so a card can show its own: id -> why its
    // last attempt applied nothing, gone once one goes through.
    property var builtinErrors: ({})
    signal builtinApplied(string id)

    function builtinErrorOf(id) {
        return builtinErrors[String(id)] || ""
    }
    function setBuiltinError(id, error) {
        const next = Object.assign({}, builtinErrors)
        if (error.length) next[id] = error
        else delete next[id]
        builtinErrors = next
    }

    function builtinOf(name) {
        return Logic.builtinOf(config, name)
    }
    function isBuiltinProfile(name) { return builtinOf(name).length > 0 }

    // Every shipped profile the file does not carry yet. One save, through the
    // write timer like every other (pitfall 3), and none when nothing was
    // missing - this runs on every load of the file and as each shipped one
    // and the settings arrive.
    //
    // On a first start the adopted Default takes the shipped desktop. Whether
    // it is one is known once the settings have been read too, so nothing is
    // added before that (decideFresh).
    function ensureBuiltinProfiles() {
        if (!loaded || readOnly || !freshDecided) return
        const shipped = builtinProfileNames.map(id => builtinProfiles[id]).filter(data => !!data)
        if (!shipped.length) return
        const step = Logic.addBuiltinProfiles(config, shipped, freshLayout)
        if (!step.added.length) return
        config = step.config
        save()
    }

    // A built-in profile's shipped setup again: the Restore button and
    // `buchhwin profile restore <name>`. Takes a built-in id or the name of
    // the profile that carries one.
    //
    // For the profile in use it is applied now, after a backup (startBuiltin).
    // Any other one forgets its stored state, so entering it brings the
    // shipped setup back exactly as the first time did; nothing that is set
    // now changes, because it is not that profile's.
    function applyBuiltin(name) {
        const id = builtinProfileNames.indexOf(name) >= 0 ? name : Logic.builtinOf(config, name)
        if (!id.length || !builtinProfiles[id] || readOnly) return false
        const holder = Logic.builtinProfileName(config, id)
        if (!holder.length) return false
        if (holder === activeProfile) return startBuiltin(id, holder)
        backupToday()
        config = Logic.withState(config, holder, null)
        save()
        return true
    }

    // The whole setup of a built-in profile, for the profile `forProfile`
    // that carries it and is in use: entered without a state, restored, or
    // reset.
    //
    // Nothing is overwritten before the copy of what is there now has been
    // made: profile-apply.py backs up settings.json, layout.json and the
    // session's default-app lists into the state directory first, then puts
    // fastfetch's files in place (with a copy of a different fastfetch.jsonc
    // kept beside it), and answers which of the shipped default apps are
    // installed here, and whether its cursor theme is. Only once it has
    // answered does the rest happen, in `finishBuiltin`. A switch away
    // before then (the profile key pressed twice) means the setup is no
    // longer wanted, and the profile that is active by then keeps its
    // settings.
    function startBuiltin(id, forProfile) {
        if (!id.length || !builtinProfiles[id] || readOnly || applyProc.running) return false
        builtinError = ""
        setBuiltinError(id, "")
        builtinApplying = id
        applyProc.builtinId = id
        applyProc.forProfile = forProfile
        applyProc.command = ["python3", Paths.script("profile-apply.py"),
                             "--from", Quickshell.shellPath("config/builtin-profiles/" + id),
                             "--config-dir", Paths.configDir, "--backup-dir", Paths.stateDir]
        applyProc.running = true
        return true
    }

    // What profile-apply.py answered for the run started for `forProfile`.
    function finishBuiltin(id, forProfile, exitCode, text) {
        builtinApplying = ""
        let result = null
        try {
            const lines = String(text || "").trim().split("\n")
            result = JSON.parse(lines[lines.length - 1])
        } catch (error) {
            result = null
        }
        const data = builtinProfiles[id]
        if (exitCode !== 0 || !result || result.ok !== true) {
            builtinError = result && result.error ? String(result.error) : "The built-in profile could not be applied"
            setBuiltinError(id, builtinError)
            // Nothing of the shipped setup arrived, and it is not tried again
            // on its own: the profile keeps what is set, as one of the user's
            // would, until Restore. Left waiting for it, every switch away
            // stored nothing and every start applied it again.
            if (!readOnly && SettingsService.trusted && activeProfile === forProfile && waitingForShipped(forProfile)) {
                config = Logic.withState(config, forProfile, currentState())
                save()
            }
            return
        }
        builtinError = ""
        setBuiltinError(id, "")
        if (!data || readOnly) return
        if (activeProfile !== forProfile) return
        // The dock's undo steps go: entering a profile is not an edit
        // (setActiveProfile starts undo again too), and a step from before
        // the apply would put the old dock back under the shipped settings.
        undoStack = []
        // The settings this shell knows, in one write.
        const values = knownValues(profileLeaves(data.settings))
        // The cursor theme only where it is installed (profile-apply.py
        // looks where Xcursor does): a name nothing answers to leaves
        // Hyprland and every toolkit to a fallback cursor of its own.
        const cursor = result.cursor && typeof result.cursor === "object" ? result.cursor : {}
        if (cursor.installed !== true || cursor.theme !== values["appearance.cursorTheme"])
            delete values["appearance.cursorTheme"]
        // A wallpaper the profile has drawn (profile-apply.py, once, into the
        // state directory): its own, where the shipped file names none.
        if (typeof result.wallpaper === "string" && result.wallpaper.length && !String(values["wallpaper.path"] || "").length)
            values["wallpaper.path"] = result.wallpaper
        if (Object.keys(values).length) SettingsService.setAll(values)
        config = Logic.applyBuiltinLayout(config, data)
        // A shipped profile names no wallpaper of a monitor's own, and one
        // left set (by the profile left, or before a Restore of this one)
        // would cover the shipped one (WallpaperLogic.pathFor asks the
        // screen first) and be stored as this profile's below.
        WallpaperService.setScreens({})
        // What was applied is the profile's state from now on: it keeps the
        // user's changes to it, and the next entry restores those rather than
        // the shipped setup.
        config = Logic.withState(config, activeProfile, currentState())
        save()
        // Only what the script found installed: default-apps.py refuses an id
        // that is not, and that refusal would be the page's error line.
        const apps = result.apps && typeof result.apps === "object" ? result.apps : {}
        for (const category of ["terminal", "files"])
            if (typeof apps[category] === "string" && apps[category] === data.defaultApps[category])
                DefaultAppsService.setDefault(category, apps[category])
        builtinApplied(id)
    }

    // The profile in use is a built-in one still waiting for its shipped
    // setup, entered while another one's was being applied (startBuiltin
    // refuses a second run): its turn comes once that one is done. Only after
    // a run for a profile that is no longer in use, so a run that failed is
    // not simply started again and again.
    function resumeShipped() {
        if (applyProc.running || !waitingForShipped(activeProfile)) return
        startBuiltin(Logic.builtinOf(config, activeProfile), activeProfile)
    }

    Process {
        id: applyProc
        stderr: ErrorLog { label: "LayoutService.applyProc" }
        property string builtinId: ""
        property string forProfile: ""
        // The output may arrive before or after the exit; judge once both are in.
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        function done() {
            if (!outputDone || exitCode < 0) return
            const left = forProfile !== root.activeProfile
            root.finishBuiltin(builtinId, forProfile, exitCode, output)
            if (left) Qt.callLater(root.resumeShipped)
        }
        stdout: StdioCollector { onStreamFinished: { applyProc.output = text; applyProc.outputDone = true; applyProc.done() } }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        onExited: code => { exitCode = code; done() }
    }

    // layout.json is the user's alone (0600), as settings.json is (see
    // SettingsService.keepPrivate): it names their apps, their profiles and
    // what their desktops hold. Once at the first read and once after the
    // first write of a start; the atomic write keeps the mode after that.
    property bool privateRead: false
    property bool privateWritten: false
    function keepPrivate(written) {
        if (written ? privateWritten : privateRead) return
        if (written) privateWritten = true
        else privateRead = true
        Quickshell.execDetached(["chmod", "600", "--", layoutPath])
    }

    FileView {
        id: layoutFile
        path: root.layoutPath
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onLoaded: { root.unreadableReason = ""; root.load(); root.adoptOnce(); root.keepPrivate(false) }
        // Missing at startup means a fresh layout; later it is a replacement in
        // progress. Any other failure is a file that is there (unreadableReason).
        onLoadFailed: error => {
            if (root.loaded) return
            if (error !== FileViewError.FileNotFound)
                root.unreadableReason = "layout.json cannot be read (" + FileViewError.toString(error) + ")"
            root.load()
        }
        onFileChanged: reload()
        onSaved: root.keepPrivate(true)
        onSaveFailed: error => {
            if (root.saveFailedWarned) return
            root.saveFailedWarned = true
            console.warn("buchhwin-shell: layout.json could not be written (" + FileViewError.toString(error)
                         + "): changes are lost when the shell restarts")
        }
    }

    // The version the backup below is of. 0 while nothing has been migrated,
    // so the FileView has a path but writes nothing.
    property int backupVersion: 0

    FileView {
        id: backupFile
        path: Paths.configDir + "/layout.v" + Math.max(1, root.backupVersion) + ".backup.json"
        printErrors: false
        // As private as the file it is a copy of.
        onSaved: Quickshell.execDetached(["chmod", "600", "--", path])
    }

    // The dock's presets (config/dock-presets/), read like the profiles.
    Instantiator {
        model: root.builtinDockPresetNames
        delegate: FileView {
            required property string modelData
            path: Quickshell.shellPath("config/dock-presets/" + modelData + ".json")
            printErrors: false
            onLoaded: {
                try {
                    const preset = Logic.sanitizeDockPreset(JSON.parse(text()))
                    if (!preset) return
                    preset.id = modelData
                    const order = root.builtinDockPresetNames
                    root.builtinDockPresets = root.builtinDockPresets.filter(item => item.id !== modelData)
                        .concat([preset]).sort((a, b) => order.indexOf(a.id) - order.indexOf(b.id))
                } catch (error) {
                    console.warn("buchhwin-shell: dock preset unreadable:", modelData, error)
                }
            }
        }
    }

    // The shipped profiles, read once like the dock presets above. Added to
    // the layout as soon as both this and the layout file are in, whichever
    // comes last. A missing one (a profile not exported yet) is read too, as
    // nothing: the state of the profile in use is settled only once every
    // one has answered, so it is never settled before its shipped setup is
    // known.
    Instantiator {
        model: root.builtinProfileNames
        delegate: FileView {
            required property string modelData
            path: Quickshell.shellPath("config/builtin-profiles/" + modelData + "/profile.json")
            printErrors: false
            onLoaded: {
                try {
                    const data = Logic.sanitizeBuiltinProfile(JSON.parse(text()), modelData)
                    if (data) {
                        const next = Object.assign({}, root.builtinProfiles)
                        next[modelData] = data
                        root.builtinProfiles = next
                        root.ensureBuiltinProfiles()
                    }
                } catch (error) {
                    console.warn("buchhwin-shell: built-in profile unreadable:", modelData, error)
                }
                root.markBuiltinRead(modelData)
            }
            onLoadFailed: root.markBuiltinRead(modelData)
        }
    }
}
