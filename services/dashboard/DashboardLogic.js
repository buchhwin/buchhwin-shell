.pragma library
.import "../arrange/FitLogic.js" as Fit

// The cards the dashboard can show: what they are called and how big they start. The cards live in
// shell/dashboard/DashboardPanel.qml; which it shows is the stored list. A card with nothing to show
// hides itself. Its own table rather than the control center's: `clock` here is a large time over a
// long date, not a pill. They share the model, not the list.

// A row is `Metrics.dashboardGridUnit` and a layout file clamps every cell to six of them, so nothing
// here may start above six.
var catalogue = [
    { type: "clock", label: "Time", icon: "󰥔", w: 1, h: 2 },
    { type: "weather", label: "Weather", icon: "󰖐", w: 1, h: 4, minH: 2 },
    // Five rows, because the month is six weeks: header, weekday names and six rows of days need 346 px;
    // four rows hid the sixth week. DashboardCardTest measures the grid against this.
    { type: "calendar", label: "Month", icon: "󰃭", w: 1, h: 5, minH: 5 },
    // Their start heights are *not* the control center's: a row there is 30 px and here 64. A player at
    // one row is not a player, and meters with nothing to read them by are no readout - hence the minimums.
    { type: "media", label: "Playing", icon: "󰎆", w: 1, h: 3, minH: 2 },
    { type: "system", label: "System", icon: "󰻠", w: 1, h: 3, minH: 2 },
    // Not on a dashboard by default: one plain text file of notes (NotesCard.qml). A note below two rows
    // has no room to type.
    { type: "notes", label: "Notes", icon: "\u{f082e}", w: 1, h: 3, minH: 2 }
]

function entry(type) {
    return catalogue.find(card => card.type === String(type || "")) || null
}

function label(type) {
    const found = entry(type)
    return found ? found.label : String(type || "")
}

function icon(type) {
    const found = entry(type)
    return found ? found.icon : ""
}

// How big a card starts: `w` columns wide and `h` rows tall in the dashboard's
// grid. A stored list carries its own sizes, so this is only where a card
// begins (LayoutLogic.defaultDashboard).
function size(type) {
    const found = entry(type)
    // Anything not in the table is a widget the dashboard accepts: one 64 px row, a line, not a card.
    return found ? { w: found.w, h: found.h } : { w: 1, h: 1 }
}

// The smallest cell this card is drawn in. A month grid below five rows loses its last week, and a
// forecast below two is a heading; the clock is happy at a single step, so it says nothing here.
function minSize(type) {
    return Fit.minSize(entry(type))
}

// The cell a stored card is drawn in: its own size, never below the card's minimum. A layout from
// before a minimum was raised is drawn at the new one, and nothing is written.
function shownSize(type, w, h) {
    const least = minSize(type)
    return { w: Math.max(least.w, Number(w) || 1), h: Math.max(least.h, Number(h) || 1) }
}

function isKnown(type) {
    return entry(type) !== null
}

// ---- the day pane -----------------------------------------------------------------
// What an open asks of the dashboard (PanelService args): a day ("YYYY-MM-DD") and its pane
// with the list ("day"), a new event ("new") or an event ("event"). A day that is no date
// asks for nothing, and no pane without a day.
var PANE_MODES = ["day", "new", "event"]
function paneArgs(args) {
    const parts = String(args && args.day || "").split("-").map(Number)
    const valid = parts.length === 3 && parts.every(part => Number.isInteger(part) && part > 0)
    const day = valid ? new Date(parts[0], parts[1] - 1, parts[2]) : null
    const pane = day && PANE_MODES.indexOf(args.pane) >= 0 ? args.pane : ""
    return { day: day, pane: pane, event: pane === "event" ? args.event || null : null }
}

// A day clicked in the month: the open pane's own day closes it, any other opens it there.
function clickCloses(paneOpen, shownDay, clicked) {
    return paneOpen === true && !!shownDay && !!clicked && shownDay.toDateString() === clicked.toDateString()
}
