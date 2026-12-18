.pragma library
.import "../appearance/TimeFormat.js" as TimeFormat
.import "../display/DisplayLogic.js" as DisplayLogic

// Pure helpers for the notch (shell/notch): texts, the strip, its places and
// the outline of the shape.

// The time the way the clock widget writes it: "18:52", or "6:52 PM" with a twelve-hour clock
// (SettingsService.twelveHourClock, passed in). Through TimeFormat, the one place a time becomes text.
function timeText(date, twelve) {
    return TimeFormat.time(date, twelve === true, ":")
}

// The blocks the strip cannot draw (it has no widget file for them); one stored in the strip is left
// out as the layout is read (LayoutLogic.sanitizeNotch).
var STRIP_REFUSES = ["media", "events", "status"]

function stripTakes(type) {
    return STRIP_REFUSES.indexOf(String(type)) < 0
}

// Width of the collapsed notch: the strip plus padding on both sides, never below the minimum and
// never wider than the expanded shape (a wider strip would be cut off). The strip is measured, as it
// is a list.
function collapsedWidth(contentWidth, minWidth, maxWidth, padding) {
    const room = Math.max(minWidth, maxWidth)
    const content = Math.ceil(contentWidth + padding * 2)
    return Math.min(room, Math.max(minWidth, content))
}

// The strip as it is drawn: the stored list, led by the timer chip while a
// countdown runs and the list does not carry one itself. The automatic chip
// has no id because it is not in the list.
function stripItems(items, timer) {
    const list = Array.isArray(items) ? items.slice() : []
    if (timer && !list.some(item => item && item.type === "timer"))
        return [{ id: "", type: "timer" }].concat(list)
    return list
}

// Whether a part of the strip is drawn: a widget with nothing to say (`hasData` false) is left out,
// as the band does; a placed timer item only while one runs.
function stripShows(type, hasData, timer) {
    if (type === "timer") return timer === true
    return hasData !== false
}

// The strip around its clock. The notch is centred on the screen, so the clock is only in the middle
// if the strip is as wide on its lighter side as on its heavier one: the lighter side is padded to the
// heavier one's width (`leftPad`, `rightPad`; one is 0). The padding is split, half at the outer edge
// and half beside the clock, so the lighter group stands in the middle of its half. `offset` is the
// row's shift inside the strip (the left pad's outer half). Without a clock the row stands as measured.
function stripSymmetry(rowWidth, clockX, clockWidth) {
    const row = Math.max(0, Number(rowWidth) || 0)
    if (!(clockWidth > 0) || !(clockX >= 0) || clockX + clockWidth > row + 0.5)
        return { width: row, offset: 0, leftPad: 0, rightPad: 0 }
    const left = clockX
    const right = Math.max(0, row - clockX - clockWidth)
    const side = Math.max(left, right)
    const leftPad = side - left
    const rightPad = side - right
    return { width: 2 * side + clockWidth, offset: leftPad / 2, leftPad: leftPad, rightPad: rightPad }
}

// Corner sizes that fit a body of width x height: the ears at most half the
// height, the bottom radius at most half the width and the height left below
// the ears.
function fitCorners(width, height, ear, radius) {
    const e = Math.max(0, Math.min(ear, height / 2))
    const r = Math.max(0, Math.min(radius, width / 2, height - e))
    return { ear: e, radius: r }
}

// Outline of the notch: a body `width` x `height` hanging from the top edge, centred at `centre`,
// with concave "ears" at the top edge and rounded bottom corners. Notch.qml's path elements bind to
// these values, so no SVG string is re-parsed per spring frame.
function geometry(centre, width, height, ear, radius) {
    const w = Math.max(0, width)
    const h = Math.max(0, height)
    const corners = fitCorners(w, h, ear, radius)
    return {
        ear: corners.ear,
        radius: corners.radius,
        left: centre - w / 2,
        right: centre + w / 2,
        bottom: h
    }
}

// A pill is a notch that let go of the top edge: the same thing, the same
// items, the same sizes, drawn detached and rounded all the way round. How far
// down it sits, and how round it is at that size.
function pillTop(shape, margin) {
    return shape === "pill" ? Math.max(0, Math.round(Number(margin) || 0)) : 0
}

// How much room the notch asks the windows to leave (at home, and NotchReserve's band off home,
// which keeps the same): `margin` between itself and the window below. The compositor already puts
// `windowGap` between a window and what is reserved, so it reserves what it covers plus one margin,
// less that gap.
function reserveHeight(height, margin, windowGap) {
    const h = Math.max(0, Math.round(Number(height) || 0))
    const m = Math.max(0, Math.round(Number(margin) || 0))
    const gap = Math.max(0, Math.round(Number(windowGap) || 0))
    return Math.max(0, h + m - gap)
}

function pillRadius(height, collapsedRadius, expandedRadius, expanded) {
    const h = Math.max(0, Number(height) || 0)
    const wanted = expanded ? expandedRadius : Math.max(collapsedRadius, h / 2)
    return Math.max(0, Math.min(wanted, h / 2))
}

// ---- the open notch's pages -------------------------------------
// The open notch is paged vertically: Start, media, weather, the month, timer and stopwatch, notes,
// the system's load. Opening shows Start; a page with nothing to show is left out until it has.
var PAGES = ["start", "media", "weather", "calendar", "timer", "notes", "system"]

// The pages to page through, in order: Start, then every page whose
// `has[name]` is not false.
function shownPages(has) {
    const data = has || {}
    return PAGES.filter(name => name === "start" || data[name] !== false)
}

// The page `step` pages on from `page` (1 down, -1 up), held at both ends
// (a wheel turned on past the last page stays there); Start for a page that
// is not in the list.
function pageAfter(pages, page, step) {
    const list = Array.isArray(pages) && pages.length ? pages : ["start"]
    const index = list.indexOf(page)
    if (index < 0) return list[0]
    return list[Math.max(0, Math.min(list.length - 1, index + (step > 0 ? 1 : step < 0 ? -1 : 0)))]
}

// One wheel event over the open notch as a page step: one movement, one page. Its first `threshold`
// px turn the page, the rest nothing until it rested `settleMs` (the caller's timer calls
// `pageScrollRest`) or a new one begins. On Wayland wheel and touchpad both come as pixels, so one
// rule: a notch is 15 px and turns at once, a fine wheel adds up, two fingers turn one page however far.
// Down is the next page. `state` is { amount, used }; returns the next state and its `step` (-1, 0, 1).
var PAGE_SCROLL = { threshold: 12, settleMs: 150 }

function pageScroll(state, pixelY, angleY, begins) {
    const was = begins === true ? pageScrollRest() : (state || pageScrollRest())
    const pixels = (Number(angleY) || 0) / 8 || Number(pixelY) || 0
    if (!pixels) return { amount: was.amount, used: was.used, step: 0 }
    if (was.used) return { amount: 0, used: true, step: 0 }
    const amount = was.amount - pixels
    if (Math.abs(amount) < PAGE_SCROLL.threshold) return { amount: amount, used: false, step: 0 }
    return { amount: 0, used: true, step: amount > 0 ? 1 : -1 }
}

function pageScrollRest() {
    return { amount: 0, used: false, step: 0, notches: 0 }
}

// A mouse wheel's notches: an event without a scroll phase whose angle is whole notches (120 each)
// is a wheel, and every notch is a page however fast they come. A touchpad's stream has phases and
// stays one movement, one page (pageScroll).
function isWheelNotch(angleY, phaseNone) {
    const angle = Number(angleY) || 0
    return phaseNone === true && angle !== 0 && angle % 120 === 0
}

// The pages a run of wheel notches turns: `state.notches` keeps what is left
// of a notch for the next event; down is the next page. Returns the next
// state with `step`, the signed number of pages to turn.
function wheelPages(state, angleY) {
    const rest = ((state && state.notches) || 0) - (Number(angleY) || 0)
    const steps = Math.trunc(rest / 120)
    return { amount: 0, used: false, step: steps, notches: rest - steps * 120 }
}

// What Start's line under the day says: a meeting that offers Join now (`meeting`, from
// MeetingLogic.nextJoin) first, else the next timed event left today (`remaining`), else nothing.
function dayEvent(remaining, meeting) {
    if (meeting) return { event: meeting, join: true }
    const next = (Array.isArray(remaining) ? remaining : []).find(event => event && !event.allDay)
    return next ? { event: next, join: false } : null
}

// The calendar page's cards: every event of the day when they fit (`fits` cards), else one card less
// and the rest as a figure. What is over goes first then, the earliest first, so the cards and their
// Join show what is still to come; one that is over keeps its card while there is room. A timed event
// is over once its end has passed `now`; an all-day one never is.
function pageEvents(events, now, fits) {
    const list = Array.isArray(events) ? events.filter(event => event) : []
    const room = Math.max(1, Math.floor(Number(fits) || 1))
    if (list.length <= room) return list
    const at = now instanceof Date ? now.getTime() : Number(now)
    let drop = list.length - (room - 1)
    const kept = list.filter(event => {
        const over = !event.allDay && event.end instanceof Date && event.end.getTime() <= at
        if (over && drop > 0) { drop -= 1; return false }
        return true
    })
    return kept.slice(0, room - 1)
}

// ---- the collapsed body ------------------------------------------------------
// The radius the collapsed body is drawn with (already scaled), never more than half its height: past
// that the bottom corners would run into the ears.
function collapsedRadius(radius, height) {
    const r = Math.max(0, Number(radius) || 0)
    const h = Math.max(0, Number(height) || 0)
    return Math.min(r, h / 2)
}

// ---- where the notch stands -----------------
// Dragged (NotchDrag), the notch stands anywhere along the top edge or on a side. Only the top centre
// is "home": attached, reserving its band. Off home it is a pill and reserves nothing.
// One place per monitor (`notch.places`, a JSON object as text): { "<connector>": { description, edge,
// offset } }, found by DisplayLogic.matchKey (description first, as connector names move with docks).
// No entry is home. `offset`: the notch's middle along its edge, 0 to 1 of the screen.
var PLACE_EDGES = ["top", "left", "right"]
var HOME = { edge: "top", offset: 0.5 }

function placeValue(entry) {
    if (!entry || typeof entry !== "object") return { edge: HOME.edge, offset: HOME.offset }
    const edge = PLACE_EDGES.indexOf(entry.edge) >= 0 ? entry.edge : HOME.edge
    const offset = Number(entry.offset)
    return { edge: edge, offset: isFinite(offset) ? Math.max(0, Math.min(1, offset)) : HOME.offset }
}

function parsePlaces(text) {
    let parsed = null
    try { parsed = typeof text === "string" && text.length ? JSON.parse(text) : null } catch (error) { parsed = null }
    const places = {}
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return places
    for (const key of Object.keys(parsed)) {
        const entry = parsed[key]
        if (!key.length || !entry || typeof entry !== "object") continue
        const place = placeValue(entry)
        places[key] = { description: String(entry.description || ""), edge: place.edge, offset: place.offset }
    }
    return places
}

function isHome(place) {
    return !!place && place.edge === HOME.edge && Math.abs(Number(place.offset) - HOME.offset) < 1e-6
}

// monitor: { name, description }; monitors: the connected ones, for
// matchKey's rule that one entry never serves two screens.
function placeFor(places, monitor, monitors) {
    const key = DisplayLogic.matchKey(places || {}, monitor, monitors || [])
    return placeValue(key === null ? null : places[key])
}

// The entries other than this monitor's, the one it replaces left out. An entry under its connector
// name that belongs to another monitor (another desk's on the same port, which matchKey refused) is
// moved aside to `name@description`, as DisplayLogic.kept does for monitors.json, where matchKey finds
// it again by its description: one desk's place or band never erases another's.
function othersOf(entries, monitor, monitors) {
    const next = {}
    const list = entries || {}
    const key = DisplayLogic.matchKey(list, monitor, monitors || [])
    let aside = null
    for (const name of Object.keys(list)) {
        if (name === key) continue
        if (name === monitor.name) {
            const description = String(list[name].description || "")
            if (description.length && description !== String(monitor.description || ""))
                aside = { key: name + "@" + description, entry: list[name] }
            continue
        }
        next[name] = list[name]
    }
    // The newer one: an older entry moved aside before is replaced.
    if (aside) next[aside.key] = aside.entry
    return next
}

// The text with this monitor's place in it. Home is no entry at all, so a
// notch dragged back leaves the setting as it was before it ever moved.
function withPlace(places, monitor, place, monitors) {
    const next = othersOf(places, monitor, monitors)
    const value = placeValue(place)
    if (!isHome(value))
        next[monitor.name] = { description: String(monitor.description || ""), edge: value.edge,
                               offset: Math.round(value.offset * 10000) / 10000 }
    return Object.keys(next).length ? JSON.stringify(next) : ""
}

// Home within `snap` px of the top centre: the place comes back exactly.
function snapHome(place, screenLength, snap) {
    const value = placeValue(place)
    const length = Math.max(1, Number(screenLength) || 1)
    if (value.edge === "top" && Math.abs(value.offset - HOME.offset) * length <= Math.max(0, Number(snap) || 0))
        return { edge: HOME.edge, offset: HOME.offset }
    return value
}

// The shape it is drawn as: attached ("notch") at home, a pill anywhere else
// on the top edge, and on a side the half-round tab attached to it ("edge").
function placedShape(place) {
    if (place && (place.edge === "left" || place.edge === "right")) return "edge"
    return isHome(place) ? "notch" : "pill"
}

function sideEdge(edge) { return edge === "left" || edge === "right" }

// Where the dragged notch lands when let go: at the nearest edge with the screen's proportions taken
// out - top, left or right, never the bottom (the dock's); below the middle goes to the nearer side.
// Along the top the home snap applies; on a side it lands at the height it was dropped. `x`, `y`: the
// notch's middle.
function dropPlace(x, y, screenWidth, screenHeight, snap) {
    const width = Math.max(1, Number(screenWidth) || 1)
    const height = Math.max(1, Number(screenHeight) || 1)
    const px = Math.max(0, Math.min(width, Number(x) || 0))
    const py = Math.max(0, Math.min(height, Number(y) || 0))
    const choices = [{ edge: "top", distance: py / height }, { edge: "left", distance: px / width },
                     { edge: "right", distance: (width - px) / width }]
    const nearest = choices.reduce((best, item) => item.distance < best.distance ? item : best)
    if (nearest.edge !== "top") return { edge: nearest.edge, offset: py / height }
    return snapHome({ edge: "top", offset: px / width }, width, snap)
}

// The pointer as Hyprland's `j/cursorpos` answers it (`{"x": 5280, "y": 12}`, global logical px,
// read up to its closing brace, which may be cut off), as a point on the screen starting at
// `originX`/`originY`; null for anything else.
function cursorPoint(text, originX, originY) {
    const match = /"x":\s*(-?\d+(?:\.\d+)?)\s*,\s*"y":\s*(-?\d+(?:\.\d+)?)/.exec(String(text || ""))
    if (!match) return null
    return { x: Number(match[1]) - (Number(originX) || 0), y: Number(match[2]) - (Number(originY) || 0) }
}

// ---- the drag's files, shared with hyprland.lua ----------------------
// Where Hyprland finds each notch (NotchService.rectsPath): one line per screen, `name x y width
// height`, whole logical pixels in the layout, read at an ALT press by hyprland.lua's pattern
// `^(%S+) (%-?%d+) (%-?%d+) (%d+) (%d+)$`. RECT_LINE is that pattern; `reach` widens the shape on
// every side. A screen without a shape (`rect` null) has no line.
var RECT_LINE = /^(\S+) (-?\d+) (-?\d+) (\d+) (\d+)$/
function rectLine(name, screen, rect, reach) {
    if (!rect || !String(name || "").length) return ""
    const r = Math.max(0, Number(reach) || 0)
    const sx = Number(screen && screen.x) || 0
    const sy = Number(screen && screen.y) || 0
    return String(name) + " " + [sx + Number(rect.x) - r, sy + Number(rect.y) - r,
        Math.max(0, Number(rect.width) + r * 2), Math.max(0, Number(rect.height) + r * 2)]
        .map(n => Math.round(Number(n) || 0)).join(" ")
}

// What hyprland.lua says in the drag's file (NotchService.dragSignalPath): "start SCREEN X Y N" at the
// press on a notch (the pointer in global logical pixels) and "end N" at the release; N counts the
// signals, so two alike are two changes of the file. `screens`: [{ name, x, y }]. Returns
// { kind: "start", screen, x, y } with the point on that screen, { kind: "end" }, or null (the
// "idle" the shell writes at its start, a screen that is not there, anything else).
function dragSignal(text, screens) {
    const words = String(text || "").trim().split(/\s+/)
    if (words[0] === "end") return { kind: "end" }
    if (words[0] !== "start" || words.length < 4) return null
    const screen = (Array.isArray(screens) ? screens : []).find(item => item && item.name === words[1])
    const x = Number(words[2])
    const y = Number(words[3])
    if (!screen || !isFinite(x) || !isFinite(y)) return null
    return { kind: "start", screen: screen.name, x: x - (Number(screen.x) || 0), y: y - (Number(screen.y) || 0) }
}

// The closed tab on a side: as deep as the top notch is tall, a little shorter than twice that along
// the edge, its far side round.
function sideTab(bodyHeight) {
    const depth = Math.max(8, Math.round((Number(bodyHeight) || 32) * 0.6))
    return { depth: depth, length: Math.round(depth * 2.5) }
}

// The middle of a body `size` wide (ears included) standing at `centre`, kept `margin` inside the
// screen, so its overview opens into the screen, not past it.
function bodyCentre(centre, size, margin, screenLength) {
    const half = Math.max(0, Number(size) || 0) / 2 + Math.max(0, Number(margin) || 0)
    const length = Math.max(0, Number(screenLength) || 0)
    if (half * 2 >= length) return length / 2
    return Math.max(half, Math.min(length - half, Number(centre) || 0))
}

// Where the surface starts: centred on the notch, inside the screen.
function surfaceStart(centre, surfaceLength, screenLength) {
    const length = Math.max(0, Number(screenLength) || 0)
    const surface = Math.max(0, Number(surfaceLength) || 0)
    if (surface >= length) return 0
    return Math.max(0, Math.min(length - surface, Math.round((Number(centre) || 0) - surface / 2)))
}

// ---- the notch as a bar -----------------------------------------
// SUPER+R grows the notch at home into a band across the top edge (shell/notch/NotchBar): workspaces
// and media on its left, status and tray on its right. Per monitor (`notch.bars`, a JSON object as
// text: { "<connector>": { description } }), found as the places are; no entry, no band.
function parseBars(text) {
    let parsed = null
    try { parsed = typeof text === "string" && text.length ? JSON.parse(text) : null } catch (error) { parsed = null }
    const bars = {}
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return bars
    for (const key of Object.keys(parsed)) {
        const entry = parsed[key]
        if (!key.length || !entry || typeof entry !== "object") continue
        bars[key] = { description: String(entry.description || "") }
    }
    return bars
}

function barFor(bars, monitor, monitors) {
    return DisplayLogic.matchKey(bars || {}, monitor, monitors || []) !== null
}

// The text with this monitor's bar open or not. Closed is no entry at all.
function withBar(bars, monitor, on, monitors) {
    const next = othersOf(bars, monitor, monitors)
    if (on === true) next[monitor.name] = { description: String(monitor.description || "") }
    return Object.keys(next).length ? JSON.stringify(next) : ""
}

// The types the band carries, in its order, less those the notch's strip shows on that screen
// already (`shown`). The right side in Windows 11's order: tray, status, notifications at the far end.
var BAR_LEFT = ["workspace", "nowPlaying"]
var BAR_RIGHT = ["tray", "vpn", "bluetooth", "network", "volume", "battery", "notificationIndicator"]

function barTypes(side, shown) {
    const taken = Array.isArray(shown) ? shown : []
    return (side === "left" ? BAR_LEFT : BAR_RIGHT).filter(type => taken.indexOf(type) < 0)
}

// How each type is drawn in the band: a glyph where a glyph says it all, the
// battery with its figure, the player with its cover and title, the tray and
// the workspaces as they come.
var BAR_DISPLAYS = { nowPlaying: "full", tray: "full", battery: "small", workspace: "small" }

function barDisplay(type) {
    return BAR_DISPLAYS[type] || "icon"
}

// How soon after the open notch gives up or takes the keyboard (the Notes page) a cleared focus grab
// is that change's, not a click elsewhere: Hyprland ends the grab when a surface in it changes its
// keyboard interactivity.
var KEYS_REGRAB_MS = 400
