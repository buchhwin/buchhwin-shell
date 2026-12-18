.pragma library
.import "../arrange/FitLogic.js" as Fit

// The tiles the control center can show and how big they start. The tiles live in
// shell/controlcenter/pages/OverviewPage.qml, which names them itself; which it shows is the stored
// list. A tile with nothing to show hides itself (no reader).

var catalogue = [
    { type: "wifi", w: 1, h: 2 },
    { type: "bluetooth", w: 1, h: 2 },
    { type: "vpn", w: 1, h: 2 },
    { type: "dnd", w: 1, h: 2 },
    { type: "brightness", w: 2, h: 2, minH: 2 },
    { type: "battery", w: 1, h: 2 },
    { type: "media", w: 2, h: 2, minH: 2 },
    { type: "audio", w: 2, h: 2, minH: 2 }
]

function entry(type) {
    return catalogue.find(tile => tile.type === String(type || "")) || null
}

// How big a tile starts: `w` columns wide and `h` rows tall in the panel's
// grid. A stored list carries its own sizes, so this is only where a tile
// begins (LayoutLogic.defaultQuick).
function size(type) {
    const found = entry(type)
    // Anything not in the table is a desktop widget the panel accepts: one
    // column, two of its 30 px rows, which is a glyph and a line of text.
    return found ? { w: found.w, h: found.h } : { w: 1, h: 2 }
}

// The smallest cell this tile is drawn in. Most go down to a single step; a slider, a player and a
// list below their minimum are nothing.
function minSize(type) {
    return Fit.minSize(entry(type))
}

// What the audio tile draws in a cell of `shape` (FitLogic.fitClass) that is
// `rows` steps tall. The volume row always; the output device above it from
// three rows, where it fits; the System / Apps tabs only in a tall or large
// cell, which has room for what is under them as well.
function audioParts(shape, rows) {
    return { tabs: shape === "tall" || shape === "large", device: Fit.step(rows, 1) >= 3 }
}

// The control center's detail pages, the one list of them: the header's title on each, and the
// Settings page that belongs to it for the header's gear (Power opens Settings > Power; "" leaves
// Settings where it was). IpcLogic takes its page names from here; ControlCenter.qml keeps only the
// component of each.
var PAGES = {
    network: { title: "Network", settings: "network" },
    bluetooth: { title: "Bluetooth", settings: "bluetooth" },
    audio: { title: "Audio", settings: "audio" },
    dnd: { title: "Do Not Disturb", settings: "notifications" },
    power: { title: "Power", settings: "power" },
    tray: { title: "Background apps", settings: "" }
}
function page(name) {
    const key = String(name || "")
    return Object.prototype.hasOwnProperty.call(PAGES, key) ? PAGES[key] : null
}
// The header's title: the page's, or the panel's own on the overview and on a name it does not know.
function pageTitle(name) {
    const found = page(name)
    return found ? found.title : "Control center"
}
function settingsPage(name) {
    const found = page(name)
    return found ? found.settings : ""
}

// Where Escape leaves the control center: a detail page goes back to the
// overview (""), and on the overview it is not the page's to take (null), so
// the panel closes.
function pageAfterEscape(page) {
    return String(page || "").length ? "" : null
}

// Escape in the control center, as its escapeHandler takes it: the shown page's own
// step first (an app's menu open on the background apps page, `stepBack`), which
// keeps the page; else pageAfterEscape, or the close when the panel was opened over
// another one (`handsBack`: the notification centre's Do Not Disturb), which then shows
// again. The page to show, or null for the close.
function escapeStep(page, shownPage, handsBack) {
    if (shownPage && typeof shownPage.stepBack === "function" && shownPage.stepBack() === true) return String(page || "")
    return handsBack === true ? null : pageAfterEscape(page)
}
