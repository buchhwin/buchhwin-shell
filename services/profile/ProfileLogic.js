.pragma library

// What a profile is, and which settings belong to one.
//
// A **profile** is one whole desktop and everything set with it: its widgets,
// which surface it shows (the bar, the notch or neither), the bar, the quick
// panel, the dashboard, the launcher, the notch, the dock, the lock screen
// and every setting that is not this machine's (LayoutService, `state`). Until
// round 20 a profile held five **modes** - minimal, work, gaming, laptop and
// docked - each a desktop of its own with its own appearance, and the shell
// switched between two of them by itself. The user found that more than they
// ever used, and a profile is one desktop again (config/migrations/v3_to_v4.js).

// ---- cycling ---------------------------------------------------------------

function names(list) {
    return (Array.isArray(list) ? list : []).filter(name => typeof name === "string" && name.length)
}

function nextIn(current, list) {
    const all = names(list)
    if (!all.length) return ""
    // An unknown current entry starts the cycle at the beginning rather than
    // going nowhere: indexOf gives -1, and -1 + 1 is the first.
    return all[(all.indexOf(String(current || "")) + 1) % all.length]
}

// The profile key (Super+Alt+P) cycles through the user's profiles. Nothing
// switches a profile on its own.
function nextProfile(current, list) {
    return nextIn(current, list)
}

function profileIcon() {
    return "\u{f05d2}" // Icons.profile
}

// ---- naming a profile ------------------------------------------------------
// A profile's id is what the layout file and the IPC use; its label is what the
// user typed. The id is derived from the label so `buchhwin profile set work`
// is guessable, and made unique so two profiles called "Work" can both exist.

function slug(text) {
    const cleaned = String(text || "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "")
    return cleaned.length ? cleaned : "profile"
}

function uniqueName(text, taken) {
    const list = names(taken)
    const base = slug(text)
    if (list.indexOf(base) < 0) return base
    let index = 2
    while (list.indexOf(base + "-" + index) >= 0) index += 1
    return base + "-" + index
}

// ---- which settings belong to a profile --------------------------------------
// A profile keeps everything the user sets (LayoutService, `state`): its
// desktop, the notch, the lock screen and every setting - except the ones below,
// which describe this machine or this person rather than a look, and are one
// value whatever profile is in use. The one place that says it; the export
// (scripts/profile-export.py, DROP) leaves out at least these, and a test
// holds the two together. An entry is a setting or a whole group.
//
// - settings.json's own version and the one-shot markers: they say a
//   migration has run on *this* machine's files, and a marker carried over
//   from another state either repeats a migration or skips one;
// - the onboarding tour, which is seen once per machine;
// - where this machine is: the weather place, its coordinates, and whether
//   the shell may ask ipinfo.io for them - a privacy choice that goes with
//   the place rather than with a look;
// - this person's calendars and the histories (colours picked, folders used);
// - the screens and the keyboard: X11's scale belongs to the monitors, the
//   layout to the keys printed on them;
// - where the Settings window was dragged to: restored by a switch, it would
//   move the very window the switch was made from;
// - the hardware's own answers (the user's decision): what the lid does,
//   when the screen goes off and the machine sleeps, the battery's warning
//   level and whether the lock screen asks the fingerprint reader. They
//   follow the battery and the reader this machine has, and a profile that
//   carried them set a desktop's lid action on a laptop. A state stored
//   before this still names them; the sanitizer drops them on the next read;
// - the pointer devices, like the keyboard's layout: the same touchpad acts
//   the same whatever the profile (how fast the keys repeat stays a taste
//   and the profile's);
// - the clipboard's history, a privacy choice like asking ipinfo.io: one who
//   turned it off because they copy passwords must not have a profile switch
//   turn the recorders on again;
// - what the login starts (autostart: this machine's apps, its XDG entries),
//   how the machine looks for updates and what drives and a full disk say;
// - whether new Alacritty windows come from one running Alacritty: a way of
//   running the terminal, not a look of it.
// Which screens show the dock and the notch is a profile's since round 21
// (the user: a profile switch kept the notch where the last one had it), as
// the bar's screens always were. The notch's size step too since round 22
// (the user: every profile has its own notch - height, corners, air - so the
// step over them belongs to it as well). The colour filter too (round 22,
// the user): a profile for reading in grey keeps its grey; the displays'
// X11 sizes and DDC stay the machine's.
var GLOBAL_SETTINGS = ["configVersion", "onboarding",
                       "weather.locationName", "weather.lat", "weather.lon", "weather.autoLocate",
                       "calendar.hiddenCalendars", "calendar.newEventCalendar",
                       "colorPicker.history", "wallpaper.recentFolders",
                       "display.xwaylandSharp", "display.x11Scale", "display.ddc", "display.directScanout", "input.kbLayout", "input.kbVariant",
                       "input.sensitivity", "input.accelProfile", "input.mouseNaturalScroll",
                       "input.touchpadNaturalScroll", "input.touchpadScrollFactor", "input.tapToClick",
                       "input.disableWhileTyping",
                       "desktop.settingsWidth", "desktop.settingsHeight",
                       "power", "lock.fingerprint", "lock.securityKey",
                       "clipboard", "autostart", "updates", "drives", "terminal.alacrittyDaemon",
                       "notifications.keepHistory", "desktop.worldClocks"]

function isGlobalSetting(path) {
    const text = String(path || "")
    return GLOBAL_SETTINGS.some(entry => text === entry || text.indexOf(entry + ".") === 0)
}

// What a profile keeps and a switch restores: every setting that is not the
// machine's. The appearance the modes used to own (blur, opacity, motion,
// corners, gaps) is an ordinary profile setting since round 20.
function isProfileSetting(path) {
    return String(path || "").length > 0 && !isGlobalSetting(path)
}

// ---- a profile's settings, and a built-in profile's ---------------------------
// A profile's stored state and a profile the repository ships
// (config/builtin-profiles/<id>/profile.json) both carry settings.json's
// groups as a tree. Applying one writes them as leaf paths - every one
// SettingsService knows - and only the ones `isProfileSetting` lets through.

// "~/..." back to a path under this home. The export writes paths under the
// home directory that way so the repository holds no user name, and the
// stored form before the export was the absolute one - which is also the form
// the login theme's installer reads with jq, unexpanded.
function expandHome(value, home) {
    if (typeof value !== "string" || !home) return value
    if (value === "~") return String(home)
    return value.indexOf("~/") === 0 ? String(home) + value.slice(1) : value
}

// { "appearance.accent": "#50e2cb", ... } from the nested groups. Primitive
// leaves only: settings.json cannot hold a list (see LayoutLogic), so an array
// in the tree is something this version would reject anyway.
function settingLeaves(tree, home) {
    const result = {}
    const walk = (node, prefix) => {
        for (const key of Object.keys(node)) {
            const path = prefix + key
            const value = node[key]
            if (value !== null && typeof value === "object") {
                if (!Array.isArray(value)) walk(value, path + ".")
                continue
            }
            if (typeof value !== "string" && typeof value !== "number" && typeof value !== "boolean") continue
            if (!isProfileSetting(path)) continue
            result[path] = expandHome(value, home)
        }
    }
    if (tree && typeof tree === "object" && !Array.isArray(tree)) walk(tree, "")
    return result
}

// What a profile is entered with: every setting a profile owns, the ones its
// state (or a shipped profile) names as named and every other one at its
// default (`defaults`: settingLeaves of SettingsService.defaults). A state
// stored before a setting existed - every state from before the dock - used
// to leave that setting as it was in the profile left, so the dock switched
// on in one profile came along into the other and was stored there on the
// next switch (17.10.). A profile's settings are its own now: what it does
// not name is the default, never the other profile's.
function completeLeaves(leaves, defaults) {
    return Object.assign({}, defaults || {}, leaves || {})
}

// The same leaves as a tree again, the form a profile's state keeps them in:
// settings.json's own shape, so the file stays readable next to it.
function profileSettings(tree, home) {
    const leaves = settingLeaves(tree, home)
    const result = {}
    for (const path of Object.keys(leaves)) {
        const parts = path.split(".")
        let node = result
        for (let i = 0; i < parts.length - 1; ++i) {
            if (!node[parts[i]] || typeof node[parts[i]] !== "object") node[parts[i]] = {}
            node = node[parts[i]]
        }
        node[parts[parts.length - 1]] = leaves[path]
    }
    return result
}
