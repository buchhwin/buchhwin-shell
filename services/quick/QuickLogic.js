.pragma library
.import "../arrange/FitLogic.js" as Fit

// The tiles the control center can show, for the picker and for the labels in
// its edit mode. The tiles themselves live in
// shell/controlcenter/pages/OverviewPage.qml; this is only what they are
// called, what they look like in a list, and how wide they sit.
//
// A tile that has nothing to show hides itself (no reader, no phone, no
// removable drive). That is not the same as being removed here, which is the
// user saying they never want to see it.

var catalogue = [
    { type: "wifi", label: "Wi-Fi", icon: "󰤨", w: 1, h: 2 },
    { type: "bluetooth", label: "Bluetooth", icon: "󰂯", w: 1, h: 2 },
    { type: "vpn", label: "VPN", icon: "󰖂", w: 1, h: 2 },
    { type: "dnd", label: "Do Not Disturb", icon: "󰂚", w: 1, h: 2 },
    // Offered in the picker, in nobody's layout until added.
    { type: "stayAwake", label: "Stay awake", icon: "󰅶", w: 1, h: 2 },
    { type: "microphone", label: "Microphone", icon: "󰍬", w: 1, h: 2 },
    { type: "fingerprint", label: "Fingerprint", icon: "󰈷", w: 1, h: 2 },
    { type: "brightness", label: "Brightness", icon: "󰃟", w: 2, h: 2, minH: 2 },
    { type: "battery", label: "Battery", icon: "\u{f240}", w: 1, h: 2 }, // Icons.battery
    { type: "media", label: "Media", icon: "󰎆", w: 2, h: 2, minH: 2 },
    { type: "audio", label: "Audio", icon: "󰕾", w: 2, h: 2, minH: 2 },
    { type: "drives", label: "Drives", icon: "󰋊", w: 2, h: 2, minW: 2 },
    { type: "phone", label: "Phone", icon: "󰄜", w: 2, h: 2, minW: 2 },
    { type: "shortcuts", label: "Shortcuts", icon: "󰥻", w: 2, h: 2, minW: 2 },
    // The screen zoom and the color filter (ScreenEffectsService): offered
    // in the picker, on no panel until someone adds them.
    { type: "zoom", label: "Zoom", icon: "󰍋", w: 1, h: 2 },
    { type: "colorFilter", label: "Color filter", icon: "󰌁", w: 1, h: 2 }
]

function entry(type) {
    return catalogue.find(tile => tile.type === String(type || "")) || null
}

function label(type) {
    const found = entry(type)
    return found ? found.label : String(type || "")
}

function icon(type) {
    const found = entry(type)
    return found ? found.icon : ""
}

// How big a tile starts: `w` columns wide and `h` rows tall in the panel's
// grid. Both are the user's from then on - a corner is dragged - so this is
// only where a tile begins, and it begins where it used to sit.
function size(type) {
    const found = entry(type)
    // Anything not in the table is a desktop widget the panel accepts: one
    // column, two of its 30 px rows, which is a glyph and a line of text.
    return found ? { w: found.w, h: found.h } : { w: 1, h: 2 }
}

// The smallest cell this tile may be pulled to. Most tiles have none and go
// down to a single step; a slider, a player and a list do not - below their
// minimum they are not a smaller version of themselves, they are nothing.
function minSize(type) {
    return Fit.minSize(entry(type))
}

function isKnown(type) {
    return entry(type) !== null
}

// What the picker offers: everything that is not on the panel already.
function missing(types) {
    const shown = types || []
    return catalogue.filter(tile => shown.indexOf(tile.type) < 0)
}

// What the shown overview asks of the services for its tiles: the phone tile
// has KDE Connect polled (a script every 10 s), the fingerprint tile has the
// reader's state read (fprintd-list, which starts the root daemon). Only
// while the overview is shown (`live`) and only for a tile that is on it
// (`types`, LayoutService.quickTypes): both used to run on every open,
// whatever tiles the panel had.
function watches(types, live) {
    const list = types || []
    return {
        phone: live === true && list.indexOf("phone") >= 0,
        fingerprint: live === true && list.indexOf("fingerprint") >= 0
    }
}

// What the audio tile draws in a cell of `shape` (FitLogic.fitClass) that is
// `rows` steps tall. The volume row always; the output device above it from
// three rows, where it fits; the System / Apps tabs only in a tall or large
// cell, which has room for what is under them as well.
function audioParts(shape, rows) {
    return { tabs: shape === "tall" || shape === "large", device: Fit.step(rows, 1) >= 3 }
}

// The Settings page that belongs to a control-center page, for the header's
// gear: on the Power page it opens Settings > Power, as the page's own button
// does, rather than whatever Settings showed last. "" for the overview and
// anything unknown, which leaves Settings where it was.
var SETTINGS_PAGES = {
    network: "network", bluetooth: "bluetooth", audio: "audio", power: "power",
    dnd: "notifications", drives: "desktop", tray: "autostart"
}
// And the section there, for a page that holds more than the detail page's
// subject (round 21: Drives sit at the bottom of Desktop extras).
var SETTINGS_SECTIONS = { drives: "Drives" }
function settingsSection(page) {
    const key = String(page || "")
    return Object.prototype.hasOwnProperty.call(SETTINGS_SECTIONS, key) ? SETTINGS_SECTIONS[key] : ""
}
function settingsPage(page) {
    const key = String(page || "")
    return Object.prototype.hasOwnProperty.call(SETTINGS_PAGES, key) ? SETTINGS_PAGES[key] : ""
}

// Where Escape leaves the control center: a detail page goes back to the
// overview (""), and on the overview it is not the page's to take (null), so
// the panel closes.
function pageAfterEscape(page) {
    return String(page || "").length ? "" : null
}
