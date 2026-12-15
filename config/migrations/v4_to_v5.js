.pragma library

// v4: { configVersion: 4, activeProfile,
//       profiles: { <profile>: { label, builtin?, state?, widgets, groups, screens,
//                                desktopMode, bar, quick, dashboard, launcher } },
//       notch, notchPresets, dock, lock, adopted }
// v5: { configVersion: 5, activeProfile,
//       profiles: { <profile>: { label, builtin?, state?, quick, dashboard } },
//       notch, dock, lock, adopted }
//
// The desktop modes are gone (round 26): the notch is the one surface at the
// top of every screen, and SUPER+R grows it into a bar when one is wanted. A
// profile no longer says which surface it shows (`desktopMode`: the bar, the
// notch or none) and keeps no bar of its own (`bar`, its pills and options).
// A profile that showed the bar or nothing shows the notch from now on: its
// dock and its notch stay.
//
// The arrangement editors are gone as well (stage B3): what the control
// center, the dashboard and the lock screen show is the stored list, read and
// no longer edited, so `quick`, `dashboard` and `lock` stay. The launcher is
// its simple search line and list alone, and its arranged blocks
// (`launcher`) are read by nothing any more. The layout editor went with them
// (stage B3b): the widgets on the wallpaper (`widgets`, `groups` and the
// `screens` they had been made for) are no more, and neither are the notch's
// presets (`notchPresets`) - the notch shows its stored strip and the one
// open look. The open notch's arranged list (the notch's `expanded`) is read
// by nothing either and is left out as the layout is read (LayoutLogic.
// sanitizeNotch), as a v5 file written before loses all of these on its next
// write.
//
// One migration for the whole of the clean-up (round 26, stage B): what else
// leaves a profile or the file goes into the two lists below, not into a
// v5_to_v6 of its own. The file as it was is kept beside the new one
// (layout.v4.backup.json, LayoutService.load) before the first write.

// Fields that leave every profile.
var DROPPED_PROFILE_KEYS = ["desktopMode", "bar", "launcher", "widgets", "groups", "screens"]
// Fields that leave the file's top level.
var DROPPED_TOP_KEYS = ["notchPresets"]

function plain(value) {
    return value && typeof value === "object" && !Array.isArray(value)
}

function copy(value) {
    return value === undefined ? undefined : JSON.parse(JSON.stringify(value))
}

function migrateProfile(profile) {
    const source = plain(profile) ? profile : {}
    const result = {}
    for (const key of Object.keys(source))
        if (DROPPED_PROFILE_KEYS.indexOf(key) < 0) result[key] = copy(source[key])
    return result
}

function migrate(v4) {
    const source = plain(v4) ? v4 : {}
    const profiles = plain(source.profiles) ? source.profiles : {}
    const result = {}
    for (const key of Object.keys(source))
        if (key !== "profiles" && DROPPED_TOP_KEYS.indexOf(key) < 0) result[key] = copy(source[key])
    result.configVersion = 5
    result.profiles = {}
    for (const name of Object.keys(profiles)) result.profiles[name] = migrateProfile(profiles[name])
    return result
}
