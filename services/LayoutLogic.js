.pragma library
.import "quick/QuickLogic.js" as QuickLogic
.import "dashboard/DashboardLogic.js" as DashboardLogic
.import "lock/LockCatalogue.js" as LockCatalogue
.import "notch/NotchLogic.js" as NotchLogic

// Pure layout operations shared by LayoutService and the unit tests.
var SIZES = ["small", "medium", "large"]
// How much larger a dock item gets per size step.
var SIZE_SCALE = { small: 1, medium: 1.15, large: 1.3 }

function sizeScale(size) {
    return SIZE_SCALE[size] || 1
}
var ZONES = ["left", "center", "right"]
// Pill item looks: full, icon (compact) and expanded (only some widgets draw more; others
// treat it as full).
var DISPLAYS = ["full", "icon", "expanded"]
// A grid cell is at most this many columns and rows, bounded here so a layout file can never
// ask for a tile taller than the screen it is drawn on.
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

// A workspace item takes its mode and style from the settings only: stored per-item copies
// are dropped as they are read.
var SETTING_OWNED_OPTIONS = { workspace: ["mode", "style"] }

function itemOptions(type, options) {
    const result = sanitizeOptions(options)
    for (const key of SETTING_OWNED_OPTIONS[type] || []) delete result[key]
    return result
}

// Widget types the shell no longer has: a placed one drew nothing, so it is dropped as the
// layout is read.
var REMOVED_TYPES = ["command1", "command2", "command3"]
function knownType(item) {
    return REMOVED_TYPES.indexOf(String(item && item.type)) < 0
}


// The layout file: the control center's tiles, the dashboard's cards, the notch's strip, the
// dock and the lock screen, each a stored list. A file without one gets the default, so no
// migration is needed.

// What a first start sets beside the defaults (LayoutService.firstStart): the shipped
// setup's settings that differ from SettingsService's defaults.
var FIRST_START_SETTINGS = {
    "appearance.accent": "#5095e2", // style: the shipped setup's accent, the user's to change
    "dock.enabled": true,
    "dock.visibility": "hidden"
}

// ---- keeping what did not change ----------------------------------------------
// The config is never changed in place: every change is a new object. A QML property given
// the object it holds does not notify, so a part that came out the same is handed back as
// the object it was, and the notch and dock are not re-read on every screen for a pin moved.

// `after`, or `before` when the two say the same.
function keep(before, after) {
    if (before === undefined || before === null || before === after) return after
    return JSON.stringify(before) === JSON.stringify(after) ? before : after
}

// A file written while there were profiles keeps the tiles and cards of the one in use, at
// the top level. Can go once both machines have written their layout once.
function hasProfiles(config) {
    return !!config && typeof config === "object" && !!config.profiles && typeof config.profiles === "object"
}

function foldProfiles(config) {
    if (!hasProfiles(config)) return config
    const active = config.profiles[config.activeProfile] || config.profiles["default"] || {}
    return Object.assign({}, config, { quick: active.quick, dashboard: active.dashboard })
}

// Rebuild a layout from whitelisted primitive fields only.
//
// `previous`, when given, is the config `config` was made from (a result of this function,
// never changed in place): a part still one of previous's own objects is taken over
// unchecked, and every part that comes out the same is the previous object (see keep).
function sanitize(config, previous) {
    const before = previous && typeof previous === "object" ? previous : {}
    const result = { configVersion: 5, quick: defaultQuick(), dashboard: defaultDashboard(),
                     notch: defaultNotch(), dock: defaultDock(), lock: defaultLock() }
    if (!config || typeof config !== "object") return result
    const source = foldProfiles(config)
    // A part shared with `previous` is previous's; any other is checked.
    const part = (key, check) => before[key] !== undefined && source[key] === before[key]
        ? before[key] : keep(before[key], check(source[key]))
    result.quick = part("quick", sanitizeQuick)
    result.dashboard = part("dashboard", sanitizeDashboard)
    result.notch = part("notch", sanitizeNotch)
    result.dock = part("dock", sanitizeDock)
    result.lock = part("lock", sanitizeLock)
    return result
}

// ---- the dock in use ------------------------------------------------------------
// The one change left: the dock replaced (a pin), everything else shared with the config it
// starts from, which sanitize then takes over unchecked.
function withDock(config, dock) {
    return sanitize(Object.assign({}, config, { dock: dock }), config)
}

function uniqueId(prefix, taken) {
    if (taken.indexOf(prefix) < 0) return prefix
    let index = 2
    while (taken.indexOf(prefix + "-" + index) >= 0) index += 1
    return prefix + "-" + index
}

// ---- pills in zones ------------------------------------------------------------
// The shape the dock and the notch's strip use: { left: [pill], center: [pill], right: [pill] },
// pill: { id, items: [{ type, display, size, w, h, options }] }.

function sanitizeBarItem(item) {
    return {
        type: String(item.type),
        display: oneOf(item.display, DISPLAYS, "full"),
        // Each item carries its own size, so one tile can be bigger than its neighbours.
        size: oneOf(item.size, SIZES, "small"),
        // How much of a grid it takes (control center, dashboard, lock screen); a surface
        // laid out along one line ignores both.
        w: clamp(Math.round(num(item.w, 1)), 1, GRID_MAX_W),
        h: clamp(Math.round(num(item.h, 1)), 1, GRID_MAX_H),
        options: itemOptions(String(item.type), item.options)
    }
}

// The zone -> pill -> item model, for any surface that uses it.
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
// The strip that is always on screen, one zone, `collapsed`. What the open notch shows is
// fixed (shell/notch/NotchSimple.qml), so a stored `expanded` is left out as it is read.
// It cannot live in settings.json: SettingsService turns an array into { "0": ... } on the
// first write, and a comma string cannot carry a display.
const NOTCH_ZONES = ["collapsed"]
const NOTCH_COLLAPSED_DEFAULT = ["clock"]

function notchList(types) {
    const used = []
    return types.map((type, index) => {
        const id = uniqueId("notch-" + type + "-" + (index + 1), used)
        used.push(id)
        // The same key order sanitizeBarItem produces, so a default notch and a sanitized
        // one are the same text in the layout file.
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
    // One item per pill: the notch shows a row of things, not of groups. A block the strip
    // does not draw (NotchLogic.stripTakes) is left out.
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
// The control center's tiles, the dashboard's cards and the lock screen's blocks: one zone,
// one tile per pill with its own grid size, on the dock's zone -> pill -> item shape so they
// share sanitizeZones and their ids. What each shows is the stored list, never edited here.
// A `kind` names the zone, the defaults and where a type's start size comes from.
// The shipped tiles: the switches two by two, then the two bars and the player across the
// panel. The battery is the header's (ControlCenter) as well.
const QUICK = {
    zone: "quick",
    defaults: ["wifi", "dnd", "bluetooth", "battery", "audio", "brightness", "media"],
    sizeOf: QuickLogic.size,
    leastOf: QuickLogic.minSize
}
// The shipped cards: the day's events a row shorter than the catalogue's start size.
const DASHBOARD = {
    zone: "dashboard",
    defaults: ["calendar", "notes", "events"],
    sizes: { events: { w: 1, h: 2 } },
    sizeOf: DashboardLogic.size,
    leastOf: DashboardLogic.minSize
}
// The lock screen's own surface: one lock screen, whatever a desktop says about monitors.
// The password is not in here but in the lock's notch (shell/lock/LockNotch.qml).
const LOCK = {
    zone: "lock",
    defaults: ["clock", "date"],
    sizeOf: LockCatalogue.size,
    leastOf: LockCatalogue.minSize,
    // Takes no widgets, so a block it cannot draw is left out.
    known: LockCatalogue.isKnown
}

function tilePill(kind, type, id) {
    // A type the catalogue knows brings its own start size; anything else gets the
    // catalogue's fallback.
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
    // One tile per pill: anything beyond the first is dropped, not shown twice. A surface
    // that accepts widgets cannot drop types its catalogue does not know (the registry is
    // not reachable here). A tile below its catalogue's minimum loads at the minimum: below
    // it, it only clips.
    const tiles = zones[kind.zone].filter(pill => !kind.known || kind.known(pill.items[0].type)).map(pill => ({ id: pill.id, items: [raiseToLeast(pill.items[0], tileMinSize(kind, pill.items[0].type))] }))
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
// Thin wrappers, so a call site reads as what it works on.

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
// The dock (shell/dock/Dock.qml): one apps pill in the middle, whatever zones a layout
// stored, plus its pins. A pin is a desktop entry id or one of the session's defaults,
// resolved when drawn: @files, @terminal, @browser (Default apps) and @settings.
const DOCK_PIN_LIMIT = 12
const DOCK_TOKENS = ["@files", "@terminal", "@browser", "@settings"]

function dockPill(id, type, display) {
    return { id: id, items: [{ type: type, display: display || "full", options: {} }] }
}

const DOCK_DEFAULT_PINS = ["@files", "@terminal", "@browser"]

// Sanitized like a stored one, so a default written and read back is the same text.
function defaultDock() {
    return sanitizeDock({ left: [], center: [dockPill("dock-apps", "apps")], right: [], pins: DOCK_DEFAULT_PINS })
}

// A pin as stored, or "" for none. Entry ids can be untidy (Citrix: spaces and '$'), so only
// what no desktop id holds is refused: nothing, a control character, a slash, an @ name that
// is not a token, or a leading dash (a command line would read it as an option).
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

// The pins are all a stored dock keeps: the zones are always the apps' one.
function sanitizeDock(dock) {
    if (!dock || typeof dock !== "object" || Array.isArray(dock)) return defaultDock()
    return { pins: Array.isArray(dock.pins) ? sanitizeDockPins(dock.pins) : DOCK_DEFAULT_PINS.slice(),
             left: [], center: [dockPill("dock-apps", "apps")], right: [] }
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
