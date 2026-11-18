.pragma library

// v3: { configVersion: 3, activeProfile, activeMode,
//       profiles: { <profile>: { label, builtin?, state?,
//                                modes: { <mode>: { widgets, groups, screens, desktopMode,
//                                                   bar, quick, dashboard, launcher,
//                                                   appearance, dnd } } } },
//       notch, notchPresets, dock, lock, adopted }
// v4: { configVersion: 4, activeProfile,
//       profiles: { <profile>: { label, builtin?, state?, widgets, groups, screens,
//                                desktopMode, bar, quick, dashboard, launcher } },
//       notch, notchPresets, dock, lock, adopted }
//
// The five modes are gone (round 20): the user found five desktops per
// profile, an automatic switch between two of them and a gaming mode more
// than they ever used. A profile is one desktop again.
//
// Each profile keeps the mode it was in - `activeMode`, the same for every
// profile, since a profile switch kept the mode - or else its `minimal`, the
// mode a profile started in. A profile with neither had never been entered in
// that mode and gets the template (config/profiles/default.json: the notch,
// no widgets), which the sanitizer and the first entry fill in as before.
//
// What a mode carried beside its desktop:
// - `appearance`, the settings it owned (blur, opacity, animations, corners,
//   gaps): ordinary settings of the profile now, so they go into the
//   profile's stored state. The profile in use has them in settings.json
//   already - the mode applied them when it was entered - and its state
//   gets them too, so the two say the same. A profile that has no state yet
//   has nothing to put them in; entering it keeps what is set then, as it
//   always did;
// - `dnd`, whether entering it turned Do Not Disturb on: nothing enters a
//   profile's desktop now, so it has nothing left to say.
//
// Widgets are desktop widgets of their own now, shown whatever the bar or
// the notch does. Until v4 a mode showed them only as its desktop mode
// "widgets", and a mode with the bar or the notch kept the ones it had
// hidden (a template's clock, waiting for Super+Alt+D). Those stay, switched
// off (`visible: false`), so the desktop looks as it did and the editor can
// still bring each one back. "widgets" itself becomes "none": no bar, no
// notch, the widgets alone.
//
// **Nothing the user sees changes.** The active profile looks as it did, and
// every other profile looks as it did in that mode. The file as it was is
// kept beside the new one (LayoutService.load) before the first write.

var TEMPLATE_DESKTOP = { desktopMode: "notch" }
var DESKTOP_KEYS = ["widgets", "groups", "screens", "desktopMode", "bar", "quick", "dashboard", "launcher"]
var FALLBACK_MODE = "minimal"

function plain(value) {
    return value && typeof value === "object" && !Array.isArray(value)
}

function copy(value) {
    return value === undefined ? undefined : JSON.parse(JSON.stringify(value))
}

// The mode's desktop as a profile's fields. `desktopMode` was `mode` before
// v3 and missing on a v1/v2 layout that only ever had widgets.
function desktopOf(mode) {
    const result = {}
    for (const key of DESKTOP_KEYS)
        if (mode[key] !== undefined) result[key] = copy(mode[key])
    const shown = mode.desktopMode !== undefined ? mode.desktopMode : mode.mode
    const name = shown === undefined || shown === "widgets" ? "none" : shown
    result.desktopMode = name === "both" ? "pills" : name
    // Hidden behind the bar or the notch until now, and hidden still.
    if (shown !== undefined && shown !== "widgets") {
        if (Array.isArray(result.widgets))
            result.widgets = result.widgets.map(widget => plain(widget) ? Object.assign(widget, { visible: false }) : widget)
        if (Array.isArray(result.groups))
            result.groups = result.groups.map(group => plain(group) ? Object.assign(group, { visible: false }) : group)
    }
    return result
}

// The mode's appearance laid into a state's settings: the mode's values win,
// as they did when the mode was entered.
function stateWith(state, appearance) {
    if (!plain(state) || !plain(appearance) || !Object.keys(appearance).length) return state
    const next = copy(state)
    const settings = plain(next.settings) ? next.settings : {}
    settings.appearance = Object.assign({}, plain(settings.appearance) ? settings.appearance : {}, appearance)
    next.settings = settings
    return next
}

function migrateProfile(profile, activeMode) {
    const source = plain(profile) ? profile : {}
    const modes = plain(source.modes) ? source.modes : {}
    const kept = plain(modes[activeMode]) ? modes[activeMode] : plain(modes[FALLBACK_MODE]) ? modes[FALLBACK_MODE] : null
    const result = {}
    for (const key of Object.keys(source))
        if (key !== "modes" && DESKTOP_KEYS.indexOf(key) < 0) result[key] = copy(source[key])
    Object.assign(result, kept ? desktopOf(kept) : copy(TEMPLATE_DESKTOP))
    if (kept && result.state !== undefined) result.state = stateWith(result.state, kept.appearance)
    return result
}

function migrate(v3) {
    const source = plain(v3) ? v3 : {}
    const activeMode = typeof source.activeMode === "string" && source.activeMode.length ? source.activeMode : FALLBACK_MODE
    const profiles = plain(source.profiles) ? source.profiles : {}
    const result = {}
    for (const key of Object.keys(source))
        if (key !== "activeMode" && key !== "profiles") result[key] = copy(source[key])
    result.configVersion = 4
    result.profiles = {}
    for (const name of Object.keys(profiles)) result.profiles[name] = migrateProfile(profiles[name], activeMode)
    // The marker of the one-shot that gave every mode its appearance: there
    // are no modes to give one to.
    if (Array.isArray(result.adopted)) result.adopted = result.adopted.filter(name => name !== "modeAppearance")
    return result
}
