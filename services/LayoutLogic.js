.pragma library
.import "quick/QuickLogic.js" as QuickLogic
.import "dashboard/DashboardLogic.js" as DashboardLogic
.import "lock/LockCatalogue.js" as LockCatalogue
.import "profile/ProfileLogic.js" as Profile
.import "notch/NotchLogic.js" as NotchLogic
.import "power/PowerSourceLogic.js" as PowerSourceLogic
.import "settings/RemovedLogic.js" as Removed

// Pure layout operations shared by LayoutService and the unit tests.
var SIZES = ["small", "medium", "large"]
// How much larger a dock item gets per size step.
var SIZE_SCALE = { small: 1, medium: 1.15, large: 1.3 }

function sizeScale(size) {
    return SIZE_SCALE[size] || 1
}
var ZONES = ["left", "center", "right"]
// Pill item looks: full, icon (compact) and expanded (only some widgets
// draw more, e.g. media with artist and controls; others treat it as full).
var DISPLAYS = ["full", "icon", "expanded"]
// A grid cell is at most this many columns and rows. The bounds are here and
// not at the surface so a layout file can never ask for a tile taller than the
// screen it is drawn on.
//
// Every surface stops at six rows: the dock, the notch, the control center,
// the dashboard and the lock screen. (The arranged launcher's grid had eight
// until round 26 and passed its own ceiling down; it is gone.)
var GRID_MAX_W = 4
var GRID_MAX_H = 6

function clamp(value, low, high) {
    return Math.max(low, Math.min(high, value))
}

function num(value, fallback) {
    const result = Number(value)
    return isFinite(result) ? result : fallback
}

function oneOf(value, choices, fallback) {
    return choices.indexOf(value) >= 0 ? value : fallback
}

function sanitizeOptions(options) {
    const result = {}
    if (!options || typeof options !== "object") return result
    for (const key of Object.keys(options)) {
        const value = options[key]
        if (typeof value === "string" || typeof value === "number" || typeof value === "boolean")
            result[String(key)] = value
    }
    return result
}

// A workspace item takes its mode and style from the settings only (round 20):
// the per-item copies a preset or profile carried overrode the Settings rows
// without a word. Dropped as they are read, so old layouts heal too.
var SETTING_OWNED_OPTIONS = { workspace: ["mode", "style"] }

function itemOptions(type, options) {
    const result = sanitizeOptions(options)
    for (const key of SETTING_OWNED_OPTIONS[type] || []) delete result[key]
    return result
}

// Widget types the shell no longer has (round 20: the command widgets). A
// placed one drew nothing and stayed in layout.json for good; it is dropped
// as the layout is read - from the dock and the notch (and from the desktop
// and the bar, while there were such).
var REMOVED_TYPES = ["command1", "command2", "command3"]
function knownType(item) {
    return REMOVED_TYPES.indexOf(String(item && item.type)) < 0
}

// ---- profiles ---------------------------------------------------------------
// A **profile** holds the control center's tiles and the dashboard's cards -
// its desktop, at the top of the profile beside its label - and everything
// else set with it in its `state`. Until round 20 it held five modes of a
// desktop (config/migrations/v3_to_v4.js), until round 26 it said which
// surface it showed, kept a bar, an arranged launcher and the widgets on the
// wallpaper (v4_to_v5.js); `ProfileLogic` says which settings a profile
// keeps.
var DEFAULT_PROFILE = "default"
var DEFAULT_PROFILE_LABEL = "Default"
// The fields of a profile that are its desktop: what a Reset brings back.
var DESKTOP_KEYS = ["quick", "dashboard"]

// A desktop nobody has touched.
function emptyDesktop() {
    return { quick: defaultQuick(), dashboard: defaultDashboard() }
}

function sanitizeDesktop(desktop) {
    const source = desktop && typeof desktop === "object" ? desktop : {}
    return {
        quick: sanitizeQuick(source.quick),
        dashboard: sanitizeDashboard(source.dashboard)
    }
}

// The desktop part of a profile, on its own.
function desktopPart(profile) {
    const result = {}
    for (const key of DESKTOP_KEYS) if (profile && profile[key] !== undefined) result[key] = profile[key]
    return result
}

// `previous` is this profile in the config the caller started from, already
// sanitized (see sanitize): a desktop or a state still shared with it is
// taken over unchecked, and one that comes out the same is that one.
function sanitizeProfile(profile, previous) {
    const source = profile && typeof profile === "object" ? profile : {}
    const old = previous && typeof previous === "object" ? previous : null
    const result = { label: typeof source.label === "string" && source.label.length ? source.label : "" }
    const shared = old && DESKTOP_KEYS.every(key => source[key] === old[key])
    const desktop = shared ? old : sanitizeDesktop(source)
    for (const key of DESKTOP_KEYS) result[key] = shared ? old[key] : keep(old ? old[key] : undefined, desktop[key])
    // Which shipped profile this is (config/builtin-profiles/<id>), so it can
    // be told from a profile of the user's that happens to carry the same
    // name. Only written when set: the user's own profiles stay as they were.
    if (typeof source.builtin === "string" && source.builtin.length && Profile.slug(source.builtin) === source.builtin)
        result.builtin = source.builtin
    // Everything else the profile keeps (see sanitizeProfileState). Only
    // written once it has one: a profile that has never been left since
    // states existed simply has none yet.
    const state = old && old.state && source.state === old.state
        ? old.state : keep(old ? old.state : undefined, sanitizeProfileState(source.state))
    if (state) result.state = state
    return old && sameMembers(result, old) ? old : result
}

// ---- keeping what did not change ----------------------------------------------
// The config is never changed in place: every change is a new object, handed
// to LayoutService.config. A QML property given the very object it holds does
// not notify, so a part that came out the same as before is handed back as
// the object it was - and the notch, the dock and every profile's bar are not
// re-read on every screen for an edit somewhere else.

// `after`, or `before` when the two say the same.
function keep(before, after) {
    if (before === undefined || before === null || before === after) return after
    return JSON.stringify(before) === JSON.stringify(after) ? before : after
}

// Whether two objects hold the very same members under the same keys.
function sameMembers(a, b) {
    const keys = Object.keys(a)
    if (keys.length !== Object.keys(b).length) return false
    return keys.every(key => Object.prototype.hasOwnProperty.call(b, key) && a[key] === b[key])
}

// ---- a profile's own state ---------------------------------------------------
// What a profile keeps beside its desktop: every setting that is a
// profile's (ProfileLogic.isProfileSetting - not the machine's),
// the notch and the lock screen. LayoutService stores it when a profile is
// left and puts it back when the profile is entered again, so switching
// brings back the panel colour and the notch as well as the layouts.
//
// The shell wrote it, so it is checked loosely: the settings are kept as the
// primitive leaves of a profile's settings (whether this version knows them
// is SettingsService's question when they are restored, so a state written by
// a newer shell keeps its keys), the notch and the lock screen go through
// their own sanitizers. A part that is missing is null: restoring keeps the
// notch or the lock screen in use for it and gives the default dock
// (restoreStateLayout), the way a setting the state does not name gets its
// default (ProfileLogic.completeLeaves).
function sanitizeProfileState(state) {
    if (!state || typeof state !== "object" || Array.isArray(state)) return null
    return {
        // Without the settings the shell no longer has (RemovedLogic): a
        // state kept them for good otherwise, written back as it was read.
        // The notch's own step first: it reads bodyHeight before it goes.
        settings: Profile.profileSettings(Removed.migrate(NotchLogic.migrate(state.settings)), ""),
        notch: state.notch && typeof state.notch === "object" ? sanitizeNotch(state.notch) : null,
        dock: state.dock && typeof state.dock === "object" ? sanitizeDock(state.dock) : null,
        lock: state.lock && typeof state.lock === "object" ? sanitizeLock(state.lock) : null,
        wallpaperScreens: sanitizeWallpaperScreens(state.wallpaperScreens)
    }
}

// A built-in profile's shipped setup as a state (round 22), for a copy of one
// that was never entered (or was forgotten by Restore) and so has no state of
// its own: the copy is a plain profile, which keeps what is set on its first
// entry, and it came out with the settings, notch, dock and lock screen of
// whatever profile was in use - not "a copy of this profile, settings
// included". What only the apply script does (a drawn wallpaper, default
// apps) is not in it. `data` is LayoutService.builtinProfiles[id].
function shippedState(data) {
    if (!data || typeof data !== "object") return null
    const settings = data.settings && typeof data.settings === "object" ? JSON.parse(JSON.stringify(data.settings)) : {}
    return sanitizeProfileState({ settings: migrateSettings(settings), notch: data.notch || defaultNotch(),
                                  dock: data.dock && typeof data.dock === "object" ? data.dock : defaultDock(),
                                  lock: data.lock || defaultLock() })
}

// A wallpaper of a single monitor (wallpapers.json `screens`) is a profile's
// since round 22: the profile's wallpaper is, and a monitor's own picture
// kept across a switch covered the new profile's on that monitor. Connector
// name -> absolute image path, as WallpaperLogic.parseState keeps them; null
// for a state stored before, which restores as none.
function sanitizeWallpaperScreens(screens) {
    if (!screens || typeof screens !== "object" || Array.isArray(screens)) return null
    const out = {}
    for (const name of Object.keys(screens)) {
        const path = screens[name]
        if (/^[A-Za-z0-9_.-]+$/.test(name) && typeof path === "string" && path.indexOf("/") === 0
                && /\.(png|jpe?g|webp)$/i.test(path))
            out[name] = path
    }
    return out
}

// A profile's stored state, or null.
function stateOf(config, name) {
    const profile = config && config.profiles ? config.profiles[String(name)] : null
    return profile && profile.state ? profile.state : null
}

// The config with a profile's state replaced; null takes it away, so the next
// time the profile is entered it keeps what is set then - or, for a built-in
// one, gets its shipped state again.
function withState(config, name, state) {
    const next = copyConfig(config)
    const profile = next.profiles[String(name)]
    if (!profile) return sanitize(next)
    if (state) profile.state = JSON.parse(JSON.stringify(state))
    else delete profile.state
    return sanitize(next)
}

// ---- a state's settings, applied --------------------------------------------

// The settings migrations settings.json goes through when it is read
// (SettingsService.load), for a settings tree kept anywhere else: a profile's
// stored state and a shipped profile. A state is a copy of settings.json taken
// at a switch, and one taken before a migration still has the old form; read
// without it, the old key was dropped, the new one got its default and the
// user's choice was gone. Every step passes a tree it has nothing to do with
// through unchanged.
function migrateSettings(tree) {
    return NotchLogic.migrate(PowerSourceLogic.migrate(Removed.migrate(tree)))
}

// A state's or a shipped profile's settings as the leaves a switch writes:
// every setting a profile owns - what `tree` names, the default (`defaults`,
// SettingsService.defaults) for what it does not (ProfileLogic.completeLeaves).
// A home path `tree` names is expanded (the export writes "~/"), but the
// defaults are left as they are: expanded, a "~/" default became the
// absolute path at the first switch and the folder was never at its default
// again. A path the tree names that *is* the default once expanded - every
// state stored since then, both shipped profiles - is that default.
function profileLeaves(tree, defaults, home) {
    const fallback = Profile.settingLeaves(defaults, "")
    const leaves = Profile.settingLeaves(tree, home)
    for (const path of Object.keys(leaves)) {
        const value = fallback[path]
        if (typeof value === "string" && value !== leaves[path] && Profile.expandHome(value, home) === leaves[path])
            leaves[path] = value
    }
    return Profile.completeLeaves(leaves, fallback)
}

// Of those leaves, the ones to write: each one SettingsService knows (a
// default that is not a group: `defaultOf`), as the value to set - the leaf,
// or the default where this version refuses the leaf (the wrong type, a value
// `allowed` does not list) - and only where that differs from what is set
// (`valueOf`). A refused value used to be skipped, which kept the setting of
// the profile just left, and the next switch stored that into this profile.
function knownSettings(leaves, defaultOf, allowed, valueOf) {
    const values = {}
    const lists = allowed && typeof allowed === "object" ? allowed : {}
    for (const path of Object.keys(leaves || {})) {
        const fallback = defaultOf(path)
        if (fallback === undefined || fallback === null || typeof fallback === "object") continue
        const choices = lists[path]
        const accepted = typeof leaves[path] === typeof fallback && (!choices || choices.indexOf(leaves[path]) >= 0)
        const value = accepted ? leaves[path] : fallback
        if (valueOf(path) !== value) values[path] = value
    }
    return values
}

// ---- undo ----------------------------------------------------------------
// The settings a dock step puts back (LayoutService.undo): the ones the
// step's own change took along (`step.settings`) - a dock preset's dock.*
// options and whether the dock was on.
function undoSettings(step) {
    const restored = {}
    const own = step && step.settings && typeof step.settings === "object" ? step.settings : {}
    for (const key of Object.keys(own))
        if (own[key] !== undefined && own[key] !== null) restored[key] = own[key]
    return restored
}

// What the profile in use gets once per start (LayoutService.settleActiveState):
// "" when it has a state already; "shipped" for a built-in one whose shipped
// setup (`hasShipped`: the file was read) is to be applied; "current" when it
// takes what is set now. The first start of this version over an existing
// layout file (no `profileState` marker, not `fresh`) never applies a shipped
// setup: the built-in profile in use was entered by a version that applied it
// on every entry, and what the user changed since stays.
function settleAction(config, name, hasShipped, fresh) {
    if (stateOf(config, name)) return ""
    const first = !hasAdopted(config, "profileState")
    if (builtinOf(config, name).length && hasShipped === true && (!first || fresh === true)) return "shipped"
    return "current"
}

// A state put back: the notch and the lock screen it names replace the
// global ones. Its settings are SettingsService's to write, not this file's.
// `previous` as for sanitize: the config `config` shares its parts with.
function restoreStateLayout(config, state, previous) {
    const next = previous ? Object.assign({}, config) : copyConfig(config)
    if (state && state.notch) next.notch = copyNotch(state.notch)
    // The dock is the profile's like its settings (ProfileLogic.completeLeaves):
    // a state from before the dock gets the default one, not the dock of the
    // profile left.
    next.dock = state && state.dock ? copyDock(state.dock) : defaultDock()
    if (state && state.lock) next.lock = sanitizeLock(JSON.parse(JSON.stringify(state.lock)))
    return sanitize(next, previous)
}

// Rebuild a layout from whitelisted primitive fields only.
//
// `previous`, when given, is the config `config` was made from: a result of
// this function, never changed in place since. A part of `config` that is
// still one of previous's own objects - a profile, a desktop or a state an
// edit did not touch - is taken over as it is rather than checked again, and
// every part that comes out the same as before is the previous object (see
// keep). The result is the one a whole check would give; an edit of one
// pill used to copy and check every profile's state and every desktop.
//
// What the file holds and the shell no longer reads is left out here, so a
// v5 file written before it went loses it on its next write: the notch's
// presets (`notchPresets`, until round 26) at the top, and in a profile its
// widgets, groups and screens (sanitizeProfile takes DESKTOP_KEYS only).
function sanitize(config, previous) {
    const before = previous && typeof previous === "object" ? previous : {}
    // The notch, the dock and the lock screen at the top level are the ones
    // of the profile in use - each profile keeps its own copies in its state
    // (restoreStateLayout puts them back) - and the adoption markers are
    // global.
    // A file without one of them simply gets the default, the way a profile
    // without a `quick` does, so no version bump and no migration step is needed.
    const result = { configVersion: 5, activeProfile: DEFAULT_PROFILE,
                     profiles: {}, notch: defaultNotch(), dock: defaultDock(), lock: defaultLock(), adopted: [] }
    if (!config || typeof config !== "object") return result
    // A part shared with `previous` is previous's; any other is checked.
    const part = (key, check) => before[key] !== undefined && config[key] === before[key]
        ? before[key] : keep(before[key], check(config[key]))
    result.adopted = part("adopted", list => Array.isArray(list)
        ? list.filter(name => typeof name === "string" && name.length).map(String) : [])
    result.notch = part("notch", notch => notch ? sanitizeNotch(notch) : defaultNotch())
    // The dock's zones and pins; a file without them gets the default dock.
    result.dock = part("dock", dock => dock ? sanitizeDock(dock) : defaultDock())
    result.lock = part("lock", lock => lock ? sanitizeLock(lock) : defaultLock())
    if (typeof config.activeProfile === "string" && config.activeProfile.length)
        result.activeProfile = config.activeProfile
    const profiles = config.profiles && typeof config.profiles === "object" ? config.profiles : {}
    const oldProfiles = before.profiles && typeof before.profiles === "object" ? before.profiles : {}
    for (const name of Object.keys(profiles)) {
        if (removedBuiltin(profiles[name])) continue
        const old = oldProfiles[String(name)]
        result.profiles[String(name)] = old !== undefined && profiles[name] === old ? old : sanitizeProfile(profiles[name], old)
    }
    // A file with no profile at all still has one to be in, and the active
    // profile always names a profile that exists - otherwise every read falls
    // through to `emptyDesktop` and the user's panels are simply gone. One
    // that went (a removed built-in) hands over to the Default profile.
    if (!Object.keys(result.profiles).length)
        result.profiles[DEFAULT_PROFILE] = sanitizeProfile({ label: DEFAULT_PROFILE_LABEL })
    if (!result.profiles[result.activeProfile])
        result.activeProfile = result.profiles[DEFAULT_PROFILE] ? DEFAULT_PROFILE : Object.keys(result.profiles)[0]
    if (before.profiles && sameMembers(result.profiles, oldProfiles)) result.profiles = oldProfiles
    return result
}

// ---- reading profiles ---------------------------------------------------------

function profileNames(config) {
    return Object.keys(config && config.profiles ? config.profiles : {})
}

function profileLabel(config, name) {
    const profile = config && config.profiles ? config.profiles[String(name)] : null
    return profile && profile.label ? profile.label : String(name || "")
}

// The desktop of one profile: the profile itself, which carries every
// desktop field once sanitized. A profile that is not in the file reads as
// an empty desktop rather than as nothing at all.
function desktopOf(config, profileName) {
    const profile = config && config.profiles ? config.profiles[String(profileName)] : null
    return profile && profile.quick ? profile : emptyDesktop()
}

// ---- changing the profile level --------------------------------------------
// All of these return a new config and never mutate the input. None of them
// touches the notch, the dock or the lock screen in use or the adoption
// markers: the first three are the profile in use's (LayoutService copies
// them into its state and back), the markers are global.

function copyConfig(config) {
    return JSON.parse(JSON.stringify(config))
}

// ---- the dock in use ------------------------------------------------------------
// The one change left beside the profile level (a pin, a dock preset, its
// undo): the dock replaced, everything else shared with the config it starts
// from (a sanitize result), which sanitize then takes over unchecked. Until
// round 26 an edit could change the desktop in use and every global surface
// (the layout editor's `edit`).
function withDock(config, dock) {
    return sanitize(Object.assign({}, config, { dock: dock }), config)
}

// A new profile starts from the defaults, not from the profile in use: that
// is what "copies from the factory state, not from Default" means.
function addProfile(config, label) {
    const next = copyConfig(config)
    const name = Profile.uniqueName(label, Object.keys(next.profiles))
    next.profiles[name] = { label: String(label || "").trim() || name }
    return { config: sanitize(next), name: name }
}

// The other case: this profile as it stands, copied whole - its desktop and
// its state. `state` is the one to copy: the caller passes the settings as
// they are now when the source is the profile in use, whose stored state is
// only as new as the last time it was left. Without one the source's own is
// copied, if it has one.
function duplicateProfile(config, source, label, state) {
    const next = copyConfig(config)
    const from = next.profiles[String(source)]
    if (!from) return { config: sanitize(next), name: "" }
    const name = Profile.uniqueName(label, Object.keys(next.profiles))
    next.profiles[name] = Object.assign({ label: String(label || "").trim() || name },
                                        JSON.parse(JSON.stringify(desktopPart(from))))
    const kept = state || from.state
    if (kept) next.profiles[name].state = JSON.parse(JSON.stringify(kept))
    return { config: sanitize(next), name: name }
}

function renameProfile(config, name, label) {
    const next = copyConfig(config)
    const profile = next.profiles[String(name)]
    if (!profile) return sanitize(next)
    profile.label = String(label || "").trim() || String(name)
    return sanitize(next)
}

// The last profile is not removable: there has to be one to be in. Nor is a
// built-in one: it would only come back on the next start.
function removeProfile(config, name) {
    const next = copyConfig(config)
    const key = String(name)
    if (!next.profiles[key] || next.profiles[key].builtin || Object.keys(next.profiles).length < 2) return sanitize(next)
    delete next.profiles[key]
    if (next.activeProfile === key) next.activeProfile = Object.keys(next.profiles)[0]
    return sanitize(next)
}

// Back to the factory state: the default control center and dashboard.
//
// A built-in profile has a state of its own to go back to - the desktop it
// shipped with - and `shipped` is that.
//
// The profile's stored state (settings, notch, lock screen) is not touched
// here. A profile of the user's has no factory settings to go back to - the
// factory state of a setting is its default, and resetting the layouts is not
// a request to reset the accent - so it keeps its state. A built-in profile's
// shipped state comes back through LayoutService.resetProfile.
function resetProfile(config, name, shipped) {
    const next = copyConfig(config)
    const profile = next.profiles[String(name)]
    if (!profile) return sanitize(next)
    for (const key of DESKTOP_KEYS) delete profile[key]
    if (profile.builtin && shipped && typeof shipped === "object")
        Object.assign(profile, JSON.parse(JSON.stringify(desktopPart(shipped))))
    return sanitize(next)
}

// ---- built-in profiles -------------------------------------------------------
// A profile the repository ships: config/builtin-profiles/<id>/profile.json,
// written by scripts/profile-export.py. It is always in the layout file, marked
// with `builtin: "<id>"`; its desktop and its state are the user's to change
// like any other profile's, and "Reset" brings back the shipped ones. The rest
// of the file - the notch, the dock, the lock screen, the settings, the
// default apps and fastfetch - is applied the first time the profile is
// entered (LayoutService.startBuiltin) and becomes its state; after that the
// profile keeps whatever the user makes of it.

// The shipped file, whitelisted like everything else that is read: null when
// it is not the flat profile.json the export writes (`configVersion`, the
// file's own shape: scripts/profile-export.py PROFILE_VERSION). A file from
// before v4 (version 1, its desktops in `modes`) is nothing to add: the
// repository ships the flat form only. Until round 26 its `desktopMode` was
// the mark; the flat file has none since.
var BUILTIN_PROFILE_VERSION = 2

// Built-in profiles the repository no longer ships: the Nothing profile went
// with its look (16.12.). A profile that carries one is dropped as the file is
// sanitized (sanitize), so it is not left waiting for a shipped setup that
// will never come; a profile of the user's that only shares the name stays.
var REMOVED_BUILTINS = ["nothing"]
function removedBuiltin(profile) {
    return !!profile && typeof profile === "object" && REMOVED_BUILTINS.indexOf(profile.builtin) >= 0
}
function sanitizeBuiltinProfile(data, id) {
    if (!data || typeof data !== "object") return null
    const key = String(id || "")
    if (!key.length || Profile.slug(key) !== key) return null
    if (typeof data.configVersion !== "number" || data.configVersion < BUILTIN_PROFILE_VERSION) return null
    const label = typeof data.label === "string" && data.label.trim().length ? data.label.trim().slice(0, 40) : key
    const apps = {}
    const sourceApps = data.defaultApps && typeof data.defaultApps === "object" ? data.defaultApps : {}
    for (const category of ["terminal", "files"]) {
        const value = sourceApps[category]
        if (typeof value === "string" && /^[A-Za-z0-9._-]+\.desktop$/.test(value)) apps[category] = value
    }
    const profile = {
        id: key,
        label: label,
        desktop: sanitizeDesktop(data),
        notch: sanitizeNotch(data.notch),
        lock: sanitizeLock(data.lock),
        settings: data.settings && typeof data.settings === "object" && !Array.isArray(data.settings) ? data.settings : {},
        defaultApps: apps
    }
    // A profile that ships its dock (the dock on, its zones and pins):
    // applyBuiltinLayout takes it; one without keeps the default dock.
    if (data.dock && typeof data.dock === "object" && !Array.isArray(data.dock)) profile.dock = sanitizeDock(data.dock)
    return profile
}

// Which built-in profile a profile is, or "".
function builtinOf(config, name) {
    const profile = config && config.profiles ? config.profiles[String(name)] : null
    return profile && typeof profile.builtin === "string" ? profile.builtin : ""
}

// The profile that carries a built-in id, or "".
function builtinProfileName(config, id) {
    for (const name of profileNames(config))
        if (builtinOf(config, name) === String(id)) return name
    return ""
}

// Every built-in profile the file does not carry yet, added under its own id.
// A profile of the user's may already have that name (one they called
// "buchhwin" before there was a built-in one): it stays exactly as it is, and
// the built-in one takes the next free name instead - recognised by its
// `builtin` field from then on, never by its name. `added` is empty when
// nothing changed, so the caller writes only then.
//
// The one exception is the Default profile. Every layout file has one (the
// sanitizer makes it), and the shipped "default" is that profile rather than
// a second one beside it: an unmarked "default" is adopted - marked, with its
// label, its desktop and its state kept. Only a file that is new (`fresh`:
// the layout file was missing or empty, a first start) takes the shipped
// desktop as well, because there is nothing of the user's in it to keep yet.
function addBuiltinProfiles(config, builtins, fresh) {
    const next = copyConfig(config)
    const added = []
    for (const data of Array.isArray(builtins) ? builtins : []) {
        if (!data || typeof data.id !== "string" || !data.id.length) continue
        if (builtinProfileName(next, data.id).length) continue
        const own = next.profiles[data.id]
        const desktop = JSON.parse(JSON.stringify(desktopPart(data.desktop || {})))
        if (data.id === DEFAULT_PROFILE && own && !own.builtin) {
            own.builtin = data.id
            if (fresh === true) {
                for (const key of DESKTOP_KEYS) delete own[key]
                Object.assign(own, desktop)
            }
            added.push(data.id)
            continue
        }
        const name = Profile.uniqueName(data.id, Object.keys(next.profiles))
        next.profiles[name] = Object.assign({ label: data.label || data.id }, desktop, { builtin: data.id })
        added.push(name)
    }
    return { config: added.length ? sanitize(next) : config, added: added }
}

// The global half of a built-in profile: its notch, its dock and its lock
// screen replace the ones in the file.
function applyBuiltinLayout(config, data) {
    const next = copyConfig(config)
    if (!data || typeof data !== "object") return sanitize(next)
    next.notch = copyNotch(data.notch || defaultNotch())
    next.lock = sanitizeLock(JSON.parse(JSON.stringify(data.lock || defaultLock())))
    // A shipped profile without a dock of its own (Default, buchhwin) has the
    // default one - and its settings the dock off (completeLeaves).
    next.dock = data.dock && typeof data.dock === "object" ? sanitizeDock(data.dock) : defaultDock()
    return sanitize(next)
}

// One-shot migrations that have already run on this file. The marker belongs
// in the same file as the data it guards: the quick tiles' one lived in
// settings.json while the sizes lived here, so restoring one file without the
// other silently reset every size the user had set by hand.
function hasAdopted(config, name) {
    return !!(config && Array.isArray(config.adopted) && config.adopted.indexOf(name) >= 0)
}

function withAdopted(config, name) {
    const list = config && Array.isArray(config.adopted) ? config.adopted.slice() : []
    if (list.indexOf(name) < 0) list.push(name)
    return list
}

// The notch's size step was the machine's until round 22, so no stored
// profile carries one, and entering a profile fills a missing setting with
// its default. Once, each stored profile gets the step the session shows
// now - what every profile looked like until then - and keeps its own from
// there. A profile that already has one is left alone; one without a stored
// state keeps what is set when it is entered, as before.
// The lock clock is as big as its cell since the password went into the
// notch (LockLogic.clockSize), and its start cell is five rows where it was
// three. Once, a clock still at the old start size - nobody dragged it - gets
// the new one, in the lock screen in use and in every stored profile's.
function growLockClock(config) {
    const next = JSON.parse(JSON.stringify(config || {}))
    const grow = surface => {
        const tiles = surface && Array.isArray(surface.lock) ? surface.lock : []
        for (const tile of tiles)
            for (const item of (tile && Array.isArray(tile.items) ? tile.items : []))
                if (item && item.type === "clock" && item.w === 2 && item.h === 3) item.h = LockCatalogue.size("clock").h
    }
    grow(next.lock)
    const profiles = next.profiles && typeof next.profiles === "object" ? next.profiles : {}
    for (const name of Object.keys(profiles)) grow(profiles[name] && profiles[name].state ? profiles[name].state.lock : null)
    next.adopted = withAdopted(next, "lockClockCell")
    return next
}

function seedNotchSize(config, size) {
    return seedProfileKeys(config, { "notch.size": size }, "notchSizePerProfile")
}

// The same for any setting that moves from the machine to the profiles
// (round 22): `values` by path, as the session has them now, written into
// every stored state that lacks them, once (`marker`). dock.screens and
// notch.screens became a profile's in round 21 (89a7fe7) without it, and the
// first entry into a profile stored before filled them with "" - every
// screen - over the user's one-display limit.
function seedProfileKeys(config, values, marker) {
    const next = JSON.parse(JSON.stringify(config || {}))
    const profiles = next.profiles && typeof next.profiles === "object" ? next.profiles : {}
    const paths = Object.keys(values || {})
    for (const name of Object.keys(profiles)) {
        const state = profiles[name] && profiles[name].state
        if (!state || !state.settings || typeof state.settings !== "object") continue
        for (const path of paths) {
            if (values[path] === undefined) continue
            const parts = path.split(".")
            let node = state.settings
            for (let i = 0; i < parts.length - 1; ++i) {
                if (!node[parts[i]] || typeof node[parts[i]] !== "object") node[parts[i]] = {}
                node = node[parts[i]]
            }
            if (node[parts[parts.length - 1]] === undefined) node[parts[parts.length - 1]] = values[path]
        }
    }
    next.adopted = withAdopted(next, marker)
    return next
}

function uniqueId(prefix, taken) {
    if (taken.indexOf(prefix) < 0) return prefix
    let index = 2
    while (taken.indexOf(prefix + "-" + index) >= 0) index += 1
    return prefix + "-" + index
}

// ---- pills in zones ------------------------------------------------------------
// The shape the pill bar had and the dock has: { left: [pill], center: [pill],
// right: [pill] }, pill: { id, items: [{ type, display, size, w, h, options }] }.
// The bar itself went in round 26 (the notch is the one top surface), and
// with the layout editor the operations that arranged the pills.

function sanitizeBarItem(item) {
    return {
        type: String(item.type),
        display: oneOf(item.display, DISPLAYS, "full"),
        // Each item carries its own size, so one tile can be bigger than its
        // neighbours instead of the whole bar having to grow.
        size: oneOf(item.size, SIZES, "small"),
        // How much of a grid it takes, in columns and rows: the control
        // center's, the dashboard's and the lock screen's. A surface laid out
        // along one line, like the dock or the notch's strip, ignores both.
        w: clamp(Math.round(num(item.w, 1)), 1, GRID_MAX_W),
        h: clamp(Math.round(num(item.h, 1)), 1, GRID_MAX_H),
        options: itemOptions(String(item.type), item.options)
    }
}

// The zone -> pill -> item model, for any surface that uses it. The bar is the
// first; the notch, the quick panel and the dashboard are meant to follow, and
// keeping the shape in one function is what makes that possible.
function sanitizeZones(config, zoneNames) {
    const zones = Array.isArray(zoneNames) && zoneNames.length ? zoneNames : ZONES
    const result = {}
    const taken = []
    for (const zone of zones) {
        result[zone] = (Array.isArray(config && config[zone]) ? config[zone] : [])
            .filter(pill => pill && Array.isArray(pill.items))
            .map(pill => {
                const items = pill.items.filter(item => item && typeof item.type === "string" && item.type.length && knownType(item))
                    .map(item => sanitizeBarItem(item))
                let id = typeof pill.id === "string" && pill.id.length ? pill.id : "pill"
                if (taken.indexOf(id) >= 0) id = uniqueId("pill", taken)
                taken.push(id)
                return { id: id, items: items }
            })
            .filter(pill => pill.items.length > 0)
    }
    return result
}

// ---- the notch --------------------------------------------------------
// The strip that is always on screen, on the same zone -> pill -> item shape
// as the dock: one zone, `collapsed`. It lives at the top level of the layout
// file rather than inside a profile's desktop, because there is one notch in
// use; each profile keeps its own copy in its state, put back when the
// profile is entered (restoreStateLayout). What it shows is fixed since
// round 26: the notch editor, its presets and the arranged open notch (the
// zone `expanded`, a grid the user filled) are gone, and the open notch is
// one look (shell/notch/NotchSimple.qml). A stored `expanded` is left out as
// the layout is read.
//
// It cannot live in settings.json, where the rest of the notch's options
// are: SettingsService rebuilds every stored object with Object.keys, which
// turns an array into { "0": ..., "1": ... } on the first write of any
// setting. The two existing list-shaped settings are comma-strings for that
// reason, and a comma-string cannot carry a display.
const NOTCH_ZONES = ["collapsed"]
const NOTCH_COLLAPSED_DEFAULT = ["clock"]

function notchList(types) {
    const used = []
    return types.map((type, index) => {
        const id = uniqueId("notch-" + type + "-" + (index + 1), used)
        used.push(id)
        // The same key order sanitizeBarItem produces, so a default notch and
        // a sanitized one are the same text in the layout file.
        return {
            id: id,
            items: [{ type: type, display: "full", size: "small", w: 1, h: 1, options: {} }]
        }
    })
}

function defaultNotch() {
    return { collapsed: notchList(NOTCH_COLLAPSED_DEFAULT) }
}

function sanitizeNotch(notch) {
    if (!notch || typeof notch !== "object") return defaultNotch()
    const zones = sanitizeZones(notch, NOTCH_ZONES)
    // One item per pill here too: the notch shows a row of things, not a row
    // of groups of things. A block the strip does not draw (NotchLogic.
    // stripTakes: the media, the events, the status - stored there by hand
    // or before the editor refused it) drew nothing and is left out.
    const collapsed = zones.collapsed.map(pill => ({ id: pill.id, items: [pill.items[0]] }))
        .filter(pill => NotchLogic.stripTakes(pill.items[0].type))
    // An empty strip is a notch that is not there, which is no choice.
    return { collapsed: collapsed.length ? collapsed : notchList(NOTCH_COLLAPSED_DEFAULT) }
}

// The strip's items: the stored id beside the type, its display and options.
function notchItems(notch, zone) {
    const list = notch && Array.isArray(notch[zone]) ? notch[zone] : []
    return list.map(pill => ({ id: pill.id, type: pill.items[0].type,
                               display: pill.items[0].display, options: pill.items[0].options || {} }))
}

function copyNotch(notch) {
    return sanitizeNotch(JSON.parse(JSON.stringify(notch)))
}

// ---- a surface of tiles in one zone ---------------------------------------
// The control center's tiles, the dashboard's cards and the lock screen's
// blocks are the same thing with a different catalogue: one zone, one tile
// per pill, each carrying its own grid size, on the same zone -> pill -> item
// shape as the dock. A flat list would have been shorter, but the shape is
// what lets the surfaces share sanitizeZones and their ids.
//
// What each shows is fixed since round 26 (stage B3): the list the active
// profile stores, read and never edited - the panels lost their arrange
// modes, the lock screen its preview in Settings. A tile that is not in the
// list is simply not shown.
//
// Everything below takes a `kind`, which names the zone, what the surface
// starts with and where a type's starting size comes from.
// The built-in Default profile's tiles (config/builtin-profiles/default), in
// its order: the switches two by two, then the two bars and the player across
// the panel (round 24, after the user's reference - one height for every
// tile, no half row left empty). The battery is the header's (ControlCenter)
// as well. A new profile and a file without the list start from these.
const QUICK = {
    zone: "quick",
    defaults: ["wifi", "dnd", "bluetooth", "battery", "audio", "brightness", "media"],
    sizeOf: QuickLogic.size,
    leastOf: QuickLogic.minSize
}
// The built-in Default profile's cards, at its sizes: the day's events there
// are a row shorter than the catalogue's start size (`sizes`).
const DASHBOARD = {
    zone: "dashboard",
    defaults: ["calendar", "notes", "events"],
    sizes: { events: { w: 1, h: 2 } },
    sizeOf: DashboardLogic.size,
    leastOf: DashboardLogic.minSize
}
// The lock screen's own surface. It sits outside the desktop for the same
// reason the notch does: there is one lock screen, whatever a desktop says
// about monitors; each profile keeps its own copy in its state, like the
// notch. The password is not in here: it is the lock's notch
// (shell/lock/LockNotch.qml).
const LOCK = {
    zone: "lock",
    defaults: ["clock", "date"],
    sizeOf: LockCatalogue.size,
    leastOf: LockCatalogue.minSize
}

function tilePill(kind, type, id) {
    // A type the catalogue knows brings its own start size; anything else is a
    // widget the surface accepts, and the catalogue's fallback is what that
    // surface thinks a one-line readout is worth.
    const size = (kind.sizes && kind.sizes[type]) || kind.sizeOf(type)
    return { id: id, items: [{ type: type, display: "full", size: "small",
                               w: size.w, h: size.h, options: {} }] }
}

function defaultTiles(kind) {
    return { [kind.zone]: kind.defaults.map((type, index) => tilePill(kind, type, kind.zone + "-" + (index + 1))) }
}

function raiseToLeast(item, least) {
    item.w = Math.max(item.w, least.w)
    item.h = Math.max(item.h, least.h)
    return item
}

function sanitizeTiles(kind, surface) {
    if (!surface || typeof surface !== "object") return defaultTiles(kind)
    const zones = sanitizeZones(surface, [kind.zone])
    // One tile per pill: anything the file smuggled in beyond the first is
    // dropped rather than silently shown twice. A surface that accepts
    // widgets cannot drop what its catalogue does not know - the
    // registry is not reachable from here, and dropping them would take every
    // widget off the panel on the first load.
    // A tile written below its catalogue's minimum loads at the minimum: below
    // it a tile is not a smaller version of itself, it only clips.
    const tiles = zones[kind.zone].map(pill => ({ id: pill.id, items: [raiseToLeast(pill.items[0], tileMinSize(kind, pill.items[0].type))] }))
    if (!tiles.length) return defaultTiles(kind)
    return { [kind.zone]: tiles }
}

function tileList(kind, surface) {
    return surface && Array.isArray(surface[kind.zone]) ? surface[kind.zone] : []
}

// The tiles as the surface places them: the stored id, type and grid size.
function tileItems(kind, surface) {
    return tileList(kind, surface).map(pill => ({
        id: pill.id, type: pill.items[0].type, w: pill.items[0].w, h: pill.items[0].h
    }))
}

function tileTypes(kind, surface) {
    return tileList(kind, surface).map(pill => pill.items[0].type)
}

function tileMinSize(kind, type) {
    return kind.leastOf ? kind.leastOf(type) : { w: 1, h: 1 }
}

// ---- the three surfaces, by name --------------------------------------------
// Thin wrappers so a call site reads as what it is working on rather than as
// a descriptor plus a generic verb.

function defaultQuick() { return defaultTiles(QUICK) }
function sanitizeQuick(quick) { return sanitizeTiles(QUICK, quick) }
function quickItems(quick) { return tileItems(QUICK, quick) }
function quickTypes(quick) { return tileTypes(QUICK, quick) }

function defaultDashboard() { return defaultTiles(DASHBOARD) }
function sanitizeDashboard(dashboard) { return sanitizeTiles(DASHBOARD, dashboard) }
function dashboardItems(dashboard) { return tileItems(DASHBOARD, dashboard) }
function dashboardTypes(dashboard) { return tileTypes(DASHBOARD, dashboard) }

function defaultLock() { return defaultTiles(LOCK) }
function sanitizeLock(lock) { return sanitizeTiles(LOCK, lock) }
function lockItems(lock) { return tileItems(LOCK, lock) }
function lockTypes(lock) { return tileTypes(LOCK, lock) }

// ---- the dock ---------------------------------------------------------------
// The dock's zones (shell/dock/Dock.qml): the bar's zone -> pill -> item
// shape, plus the dock's own pinned apps. Outside the desktop like the notch
// - one dock in use - and kept in a profile's state. The zones are a
// preset's (config/dock-presets/): the layout editor that arranged them went
// in round 26. Its pill ids start with "dock-" (the editor found the bar's
// pills and the dock's in one table, and "pill-1" was both).
//
// Two item types are the dock's own: "apps" (the pinned and running apps)
// and "start" (a button for the launcher); a preset sets the widgets beside
// them.
//
// A pin is a desktop entry id, or one of the session's defaults, which the
// dock resolves when it draws: @files, @terminal, @browser (Settings >
// Default apps), and @settings, the shell's own Settings.
const DOCK_PIN_LIMIT = 12
const DOCK_TOKENS = ["@files", "@terminal", "@browser", "@settings"]

function dockPill(id, type, display) {
    return { id: id, items: [{ type: type, display: display || "full", options: {} }] }
}

const DOCK_DEFAULT_PINS = ["@files", "@terminal", "@settings", "@browser"]

// Sanitized like a stored one, so a default written and read back is the
// same text.
function defaultDock() {
    return sanitizeDock({ left: [], center: [dockPill("dock-apps", "apps")], right: [], pins: DOCK_DEFAULT_PINS })
}

// A pin as stored, or "" for none. An id is whatever the entry's file is
// called, and that is not always a tidy name: Citrix calls its subscribed
// apps "Citrix_subscribed_XenApp 7.x.RDS-Name $S101-255", spaces and '$'
// included (launch-app.sh escapes a unit name itself). So only what no
// desktop id holds is refused: nothing, a control character, a slash, an @
// name that is not one of the tokens - and a leading dash, which a command
// line would read as an option.
const DOCK_PIN_MAX_LENGTH = 255
function dockPinName(entry) {
    const pin = typeof entry === "string" ? entry.trim().replace(/\.desktop$/, "") : ""
    if (DOCK_TOKENS.indexOf(pin) >= 0) return pin
    if (!pin.length || pin.length > DOCK_PIN_MAX_LENGTH || /^[@-]/.test(pin) || /[\u0000-\u001f\u007f/]/.test(pin)) return ""
    return pin
}

function sanitizeDockPins(list) {
    const result = []
    for (const entry of Array.isArray(list) ? list : []) {
        const pin = dockPinName(entry)
        if (pin.length && result.indexOf(pin) < 0) result.push(pin)
        if (result.length >= DOCK_PIN_LIMIT) break
    }
    return result
}

// In two passes: every pill whose id starts with "dock-" keeps it, and only
// the rest - a pill named in the bar's own way ("pill-3", as the editor's
// operations made them until round 26) - is named around them. In one pass,
// in zone order, a new pill in an earlier zone could take the id of an
// untouched one further on, which was renamed instead.
function sanitizeDock(dock) {
    if (!dock || typeof dock !== "object" || Array.isArray(dock)) return defaultDock()
    const zones = sanitizeZones(dock, ZONES)
    const taken = []
    const kept = {}
    for (const zone of ZONES)
        zones[zone].forEach((pill, index) => {
            if (pill.id.indexOf("dock-") !== 0 || taken.indexOf(pill.id) >= 0) return
            taken.push(pill.id)
            kept[zone + "/" + index] = pill.id
        })
    const result = { pins: Array.isArray(dock.pins) ? sanitizeDockPins(dock.pins) : DOCK_DEFAULT_PINS.slice() }
    for (const zone of ZONES) {
        result[zone] = zones[zone].map((pill, index) => {
            let id = kept[zone + "/" + index]
            if (!id) {
                const wanted = pill.id.indexOf("dock-") === 0 ? "dock-pill" : "dock-" + pill.id
                id = taken.indexOf(wanted) < 0 ? wanted : uniqueId("dock-pill", taken)
                taken.push(id)
            }
            return { id: id, items: pill.items }
        })
    }
    return result
}

function copyDock(dock) {
    return sanitizeDock(JSON.parse(JSON.stringify(dock || defaultDock())))
}

// The pins: added at the end or at a place, moved, taken out. Never more than
// DOCK_PIN_LIMIT; a pin that is there already is moved rather than doubled.
function dockPinAt(dock, pin, index) {
    const next = copyDock(dock)
    const name = dockPinName(pin)
    if (!name) return next
    const list = next.pins.filter(item => item !== name)
    if (list.length >= DOCK_PIN_LIMIT) return next
    const at = index === undefined || index === null ? list.length : Math.max(0, Math.min(list.length, Math.round(Number(index) || 0)))
    list.splice(at, 0, name)
    next.pins = list
    return next
}
function dockUnpin(dock, pin) {
    const next = copyDock(dock)
    const name = String(pin || "").replace(/\.desktop$/, "")
    next.pins = next.pins.filter(item => item !== name)
    return next
}
// Whether any pill on the dock holds a widget of this type (the start button:
// the start menu is built only for a dock that has one).
function dockHasType(dock, type) {
    if (!dock || typeof dock !== "object") return false
    return ["left", "center", "right"].some(zone => Array.isArray(dock[zone]) && dock[zone].some(pill =>
        pill && Array.isArray(pill.items) && pill.items.some(item => item && item.type === type)))
}

// Dock presets (config/dock-presets/*.json): its options in settings.json
// (dock.*) and its layout here, applied together as one step.
// The shape (floating or attached) too: a preset is how the dock looks.
const DOCK_PRESET_OPTIONS = ["visibility", "position", "span", "shape", "iconSize", "margin", "showRunning", "activeClick"]

// How long a preset's description may be. The picker wraps it under the
// name, so this only keeps a hand-edited file from filling the card.
var PRESET_DESCRIPTION_MAX = 280

// The dock a preset makes of the one there is: the preset's zones, and its
// pins only where the pins are still the defaults or none at all. Apps the
// user pinned (or put in an order of their own) are theirs; a preset is how
// the dock looks, and both shipped ones say "your apps".
function dockFromPreset(current, layout) {
    const next = copyDock(layout)
    const pins = copyDock(current).pins
    const own = pins.length > 0 && JSON.stringify(pins) !== JSON.stringify(DOCK_DEFAULT_PINS)
    if (own) next.pins = pins
    return next
}
function sanitizeDockPreset(preset) {
    if (!preset || typeof preset !== "object") return null
    const label = typeof preset.label === "string" ? preset.label.trim().slice(0, 40) : ""
    if (!label.length) return null
    const options = {}
    const source = preset.options && typeof preset.options === "object" ? preset.options : {}
    for (const key of DOCK_PRESET_OPTIONS)
        if (source[key] !== undefined && source[key] !== null && typeof source[key] !== "object") options[key] = source[key]
    return { id: typeof preset.id === "string" && preset.id.length ? preset.id : Profile.slug(label), label: label,
             description: typeof preset.description === "string" ? preset.description.slice(0, PRESET_DESCRIPTION_MAX) : "",
             icon: typeof preset.icon === "string" ? preset.icon.slice(0, 8) : "",
             layout: sanitizeDock(preset.layout), options: options }
}
