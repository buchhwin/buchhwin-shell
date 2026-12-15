.pragma library
.import "../arrange/FitLogic.js" as Fit

// The cards the dashboard can show: what they are called and how big they
// start. The cards themselves live in shell/dashboard/DashboardPanel.qml, and
// which of them a profile shows is its stored list (fixed since round 26; the
// picker and the edit mode went then).
//
// A card that has nothing to show hides itself.
//
// Deliberately its own table rather than the control center's: `clock` here is
// a large time over a long date, not a pill, and the two surfaces have
// different ids for different things. They share the model, not the list.

// A row is `Metrics.dashboardGridUnit` and a layout file clamps every cell to
// six of them, so nothing here may start above six - a start size that cannot
// be stored is not a start size, it is whatever the clamp leaves.
var catalogue = [
    { type: "clock", label: "Time", icon: "󰥔", w: 1, h: 2 },
    { type: "weather", label: "Weather", icon: "󰖐", w: 1, h: 4, minH: 2 },
    // Five rows, because the month is six weeks: the header, the weekday
    // names and six rows of days are 346 px on a card, and four rows (292 px
    // with the 12 px gaps) hid the sixth week - 30 November 2026 and every
    // month like it. DashboardCardTest measures the grid against this.
    { type: "calendar", label: "Month", icon: "󰃭", w: 1, h: 5, minH: 5 },
    { type: "events", label: "The day's events", icon: "󰸗", w: 1, h: 3, minH: 2 },
    // The two readouts the dashboard was planned with and never got. Their
    // start heights are *not* the control center's: a row there is 30 px and
    // here it is 64, so the same step count is more than twice the room.
    // `media` at the quick panel's h:5 would open as a 320 px player.
    //
    // A player at one row is not a smaller player, it is not a player, and
    // three meters with nothing to read them by is not a readout - hence the
    // minimums.
    { type: "media", label: "Playing", icon: "󰎆", w: 1, h: 3, minH: 2 },
    { type: "system", label: "System", icon: "󰻠", w: 1, h: 3, minH: 2 },
    // Two more a stored list may hold, neither on a dashboard by default (the
    // dashboard's arrange mode added them until round 26): a few places and
    // their time (shell/dashboard/WorldClockCard.qml), and one plain text
    // file of notes (NotesCard.qml). Three rows hold a heading and three
    // places, or the editor's search and two of its finds; two rows hold a
    // heading, a place and how many more there are. A note below two rows is
    // a heading without room to type.
    { type: "worldClock", label: "World clock", icon: "\u{f01e7}", w: 1, h: 3, minH: 2 },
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
    // Anything not in the table is a widget the dashboard accepts.
    // One of its 64 px rows, not three: a widget is a line, not a card.
    return found ? { w: found.w, h: found.h } : { w: 1, h: 1 }
}

// The smallest cell this card may be pulled to. A month grid below five rows
// loses its last week, and a forecast below two is a heading; the clock is
// happy at a single step, so it says nothing here.
function minSize(type) {
    return Fit.minSize(entry(type))
}

// The cell a stored card is drawn in: its own size, but never below the
// card's minimum. A layout from before a minimum was raised (the month at
// four rows, Default's own) is drawn at the new one rather than cut off,
// and nothing is written - the stored size stays the user's until they
// pull the corner.
function shownSize(type, w, h) {
    const least = minSize(type)
    return { w: Math.max(least.w, Number(w) || 1), h: Math.max(least.h, Number(h) || 1) }
}

function isKnown(type) {
    return entry(type) !== null
}
