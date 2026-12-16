.pragma library
.import "../appearance/TimeFormat.js" as TimeFormat
.import "../display/DisplayLogic.js" as DisplayLogic

// Pure helpers for the notch (shell/notch): texts, the strip, its places and
// the outline of the shape.

// The time the way the clock widget writes it: "18:52", or "6:52 PM" when
// the clock is set to twelve hours (SettingsService.twelveHourClock, which
// the caller passes). TimeFormat is the one place a time becomes text; this
// was the copy it had missed, so the strip and the open notch said "18:52"
// beside a bar clock that said "6:52 PM".
function timeText(date, twelve) {
    return TimeFormat.time(date, twelve === true, ":")
}

// The event the lock screen shows: the timed event of today that has not ended
// (the one running or starting first), else the first all-day event, else null.
function nextEvent(events, now) {
    let best = null
    let allDay = null
    for (const event of events || []) {
        if (!event || !(event.start instanceof Date)) continue
        if (event.allDay) {
            if (allDay === null) allDay = event
            continue
        }
        const end = event.end instanceof Date ? event.end : event.start
        if (end.getTime() <= now.getTime() && event.start.getTime() < now.getTime()) continue
        if (best === null || event.start.getTime() < best.start.getTime()) best = event
    }
    return best || allDay
}

// Short time line for the event row. `twelve` as in `timeText`.
function eventWhen(event, now, twelve) {
    if (!event) return ""
    if (event.allDay) return "All day"
    const start = event.start.getTime()
    const end = event.end instanceof Date ? event.end.getTime() : start
    const current = now.getTime()
    if (start <= current && end > current) return "Now · until " + timeText(event.end, twelve)
    const minutes = Math.ceil((start - current) / 60000)
    if (minutes >= 0 && minutes < 60) return minutes <= 1 ? "In 1 min" : "In " + minutes + " min"
    return end > start ? timeText(event.start, twelve) + " – " + timeText(event.end, twelve) : timeText(event.start, twelve)
}

// The blocks the strip cannot draw. It draws the time and the timer itself
// and loads a widget file for everything else, and these have none: they
// were the arranged open notch's own (round 26 took it out), and one stored
// in the strip is left out as the layout is read (LayoutLogic.sanitizeNotch).
var STRIP_REFUSES = ["media", "events", "status"]

function stripTakes(type) {
    return STRIP_REFUSES.indexOf(String(type)) < 0
}

// Width of the collapsed notch: room for the strip plus padding on both
// sides, never below the minimum and never wider than the expanded shape - a
// strip that outgrew the surface would be cut off by it. The strip is
// measured rather than computed, because what it carries is a list and not a
// clock alone. (A width dragged in the layout editor was a floor too, until
// round 26.)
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

// Whether a part of the strip is drawn. A widget with nothing to say
// (`hasData` false: a privacy item while nothing listens, a player that is
// not there) is left out, as the band leaves it out; a placed timer item
// only while one runs - before, the strip showed "Microphone active" all
// day.
function stripShows(type, hasData, timer) {
    if (type === "timer") return timer === true
    return hasData !== false
}

// ---- beside a taskbar ----------------------------------------------------------
// notch.dockDuplicates: "keep" (the default) or "hide". A dock along a whole
// edge and always there - the Taskbar preset - with the status glyphs or the
// clock on it shows them a second time on the screen the strip is on (Island's
// strip: the time, Wi-Fi and the battery). With "hide" the strip on such a
// screen leaves out the readouts the dock holds too; a dock that hides, fits
// its apps, is off or is on another screen leaves the strip as it is.
var DOCK_DUPLICATES = ["keep", "hide"]
// What counts as a readout the two would show twice. The workspaces and
// anything else stay on the strip.
var DOCK_READOUTS = ["clock", "date", "network", "bluetooth", "volume", "battery", "notificationIndicator"]

function dockDuplicates(value) {
    return DOCK_DUPLICATES.indexOf(value) >= 0 ? value : "keep"
}

// The types the strip on `screenName` leaves out. `dock`: { enabled, span,
// visibility, screens: [names it is on] }; `held`: the types its layout
// holds. [] unless the setting is "hide" and the dock is a full, always
// shown one on that screen.
function dockDuplicateTypes(setting, dock, held, screenName) {
    if (dockDuplicates(setting) !== "hide" || !dock || dock.enabled !== true) return []
    if (dock.span !== "full" || dock.visibility !== "always") return []
    if (!screenName || !Array.isArray(dock.screens) || dock.screens.indexOf(screenName) < 0) return []
    return (Array.isArray(held) ? held : []).filter(type => DOCK_READOUTS.indexOf(type) >= 0)
}

// The strip's items without those types; the very list when nothing goes.
function withoutTypes(items, types) {
    const list = Array.isArray(items) ? items : []
    if (!Array.isArray(types) || !types.length) return list
    return list.filter(item => !(item && types.indexOf(item.type) >= 0))
}

// The strip around its clock. The notch's shape is centred on the screen, so
// the clock sits in the middle of the screen only if the strip is as wide on
// its lighter side as on its heavier one: five workspace dots on the left and
// two glyphs on the right would otherwise push the time to the right. The
// strip is therefore clock + 2 x the wider side, and the lighter side is
// padded to the heavier one's width (`leftPad`, `rightPad`; one of them is 0).
//
// The padding is split in two, half at the outer edge and half between the
// group and the clock, so the lighter group stands in the middle of its half
// rather than pressed against the clock with all the air outside it (two
// glyphs right of the time, and the room to the right of them, was the
// complaint). `offset` is the row's shift inside the strip, the outer half of
// the left pad; the strip puts the inner halves beside the clock. Without a
// clock the row stands as measured.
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

// Outline of the notch: a body `width` x `height` hanging from the top edge,
// centred at `centre`, with concave "ears" where it meets the top edge and
// rounded bottom corners (like a MacBook notch). The path elements of
// shell/notch/Notch.qml bind to these values; the springs move every frame,
// so no SVG string is built and re-parsed for each one.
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

// How much room the shape asks the windows to leave.
//
// Both shapes want the same `margin` between themselves and the window below.
// The compositor already puts `windowGap` between a window and whatever is
// reserved, so each reserves what it actually covers plus one margin, less
// that gap, and lets the window's own gap do the rest of the work.
//
// A notch used to reserve its bare height, so the compositor's whole gap of 12
// showed under it while the pill - which subtracted the gap - left 6. The user
// reported that twice. Reserving less than the shape covers is right, not a
// bug: the compositor adds the gap back, and it is the sum that the window
// actually starts at.
function reserveHeight(shape, height, margin, windowGap) {
    const h = Math.max(0, Math.round(Number(height) || 0))
    const m = Math.max(0, Math.round(Number(margin) || 0))
    const gap = Math.max(0, Math.round(Number(windowGap) || 0))
    return Math.max(0, pillTop(shape, m) + h + m - gap)
}

function pillRadius(height, collapsedRadius, expandedRadius, expanded) {
    const h = Math.max(0, Number(height) || 0)
    const wanted = expanded ? expandedRadius : Math.max(collapsedRadius, h / 2)
    return Math.max(0, Math.min(wanted, h / 2))
}

// ---- how the notch opens -----------------------------------------------------
// hover: resting the pointer on it opens the overview, and so does a click,
//        at once (round 23: a click opening the dashboard instead was a
//        setting nobody wanted - a quick click opened the dashboard where the
//        pointer meant the overview)
// click: only a click opens the overview
// off:   the overview never opens; a click opens the dashboard
var HOVER_MODES = ["hover", "click", "off"]
// notch.visibility: "always" on the screen, or "autohide" - off the top edge,
// reserving nothing, until the pointer rests on the edge (the dock's rule,
// services/dock/RevealLogic.js); a click on it then opens the overview.
var VISIBILITIES = ["always", "autohide"]

function visibility(value) {
    return VISIBILITIES.indexOf(value) >= 0 ? value : "always"
}
var OPEN_DELAY = { min: 0, max: 1000, fallback: 150 }
var CLOSE_DELAY = { min: 0, max: 2000, fallback: 400 }

function hoverMode(value) {
    return HOVER_MODES.indexOf(value) >= 0 ? value : "hover"
}

function hoverOpens(mode) {
    return hoverMode(mode) === "hover"
}

// Whether the hover's delay may open the overview now: the pointer still on
// the notch, no panel up - and no notification or level
// on display (`holding`, Notch.qml's holdsHover). Either widens the notch, and
// a pointer resting near the top found the notch grown under it: the overview
// opened, took the display away from the notch, and the notification jumped
// out into a popup of its own over the overview. The pointer that was there
// first did not ask for the overview; it opens once the display has ended, if
// the pointer is still there. Unit tested.
function hoverMayOpen(hovered, panelsOpen, holding) {
    return hovered === true && panelsOpen !== true && holding !== true
}

// What a click on the *collapsed* notch does: the overview, or the
// dashboard where the overview never opens ("off").
function clickResult(mode) {
    return hoverMode(mode) === "off" ? "dashboard" : "expand"
}

// What the middle and the right button do on the collapsed notch; the left
// one is `clickResult` and stays exactly what it was. "none" by default: a
// click that does something new is a change nobody asked the notch for.
var BUTTON_ACTIONS = ["none", "dashboard", "controlCenter", "notifications", "launcher",
                      "clipboard", "mediaPopup", "playPause", "overview"]

function buttonAction(value) {
    return BUTTON_ACTIONS.indexOf(value) >= 0 ? value : "none"
}

// ---- the open notch's pages (round 26) -------------------------------------
// The open notch is paged vertically: Start (today's overview, the simple
// notch), what is playing, the weather, the month, the timer and the
// stopwatch, the system's load. Opening always shows Start. A page can be
// switched off in Settings > Bar & notch (`notch.hiddenPages`, the pages
// switched off as one comma-string - the settings file cannot hold a list -
// so a page added later is on until the user says otherwise); Start cannot.
// A page with nothing to show (no player, no forecast) is left out of the
// paging until it has.
var PAGES = ["start", "media", "weather", "calendar", "timer", "notes", "system"]

// The pages switched off, known names only and never Start, in PAGES' order.
function hiddenPages(text) {
    const named = String(text === undefined || text === null ? "" : text).split(",").map(part => part.trim())
    return PAGES.filter(name => name !== "start" && named.indexOf(name) >= 0)
}

// The setting with `name` switched on or off; the same text for Start or an
// unknown name.
function withPage(text, name, on) {
    const hidden = hiddenPages(text)
    if (name === "start" || PAGES.indexOf(name) < 0) return hiddenPages(text).join(",")
    const next = on === true ? hidden.filter(item => item !== name)
        : hidden.indexOf(name) >= 0 ? hidden : hidden.concat([name])
    return PAGES.filter(item => next.indexOf(item) >= 0).join(",")
}

// The pages to page through, in order: Start, then every page not switched
// off whose `has[name]` is not false.
function shownPages(text, has) {
    const hidden = hiddenPages(text)
    const data = has || {}
    return PAGES.filter(name => name === "start" || (hidden.indexOf(name) < 0 && data[name] !== false))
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

// One wheel event over the open notch as a page step: one movement, one
// page. Its first `threshold` px turn the page and the rest of it turns
// nothing, until it has rested `settleMs` (the caller's timer calls
// `pageScrollRest`) or a new one begins. On Wayland a mouse wheel's notch
// and a touchpad's fingers come alike - pixels, the angle eight times them,
// the device a touchpad either way (probed nested, round 26) - so one rule
// for both: a notch is 15 px and turns its page at once, a fine wheel adds
// its eighths up to it, and two fingers turn one page however far they
// travel. Notches turned faster than the settle are one movement. Down is
// the next page, as a list scrolls. `state` is { amount, used }; the answer
// is the next state and its `step` (-1, 0 or 1).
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

// A mouse wheel's notches (the user, 16.12.: paging was slower than the
// wallpaper strip): an event without a scroll phase whose angle is whole
// notches (120 each) is a wheel, and every notch is a page, however fast
// they come - as the strip takes a picture a notch. A touchpad's stream
// comes with its phases and stays one movement, one page (pageScroll).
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

// What Start's line under the day says (what the collapsed notch's date page
// said until round 26): a meeting that offers Join now (`meeting`, from
// MeetingLogic.nextJoin) first, else the next timed event left today
// (`remaining`, today's events not yet over), else nothing.
function dayEvent(remaining, meeting) {
    if (meeting) return { event: meeting, join: true }
    const next = (Array.isArray(remaining) ? remaining : []).find(event => event && !event.allDay)
    return next ? { event: next, join: false } : null
}

function delay(value, range) {
    const number = Number(value)
    if (!isFinite(number)) return range.fallback
    return Math.round(Math.max(range.min, Math.min(range.max, number)))
}

// The ranges a number the IPC sets is checked against, by its key: the same
// ones the notch clamps to when it reads them. One rule for all five - the
// open delay used to be accepted up to 2000 ms and stored, while the notch
// clamped it to 1000 and `notch get` said 1000.
function optionRange(key) {
    if (key === "openDelay") return OPEN_DELAY
    if (key === "closeDelay") return CLOSE_DELAY
    return Object.prototype.hasOwnProperty.call(BODY_RANGES, key) ? BODY_RANGES[key] : null
}

// The whole number to store for `key`, or null when the key takes no number
// or the value is not one inside its range: refused, not clamped.
function optionNumber(key, value) {
    const range = optionRange(key)
    if (range === null) return null
    const text = String(value === undefined || value === null ? "" : value).trim()
    const number = Number(text)
    if (!text.length || !isFinite(number) || number < range.min || number > range.max) return null
    return Math.round(number)
}

// ---- status glyphs in the accent ---------------------------------------------
// notch.accentGlyphs: the neutral status glyphs (network, Bluetooth, battery,
// volume, the bell, the system page's meters) in the accent instead of the
// notch's white - nowhere, only in the open notch ("overview": its pages, since
// round 26; until then the arranged overview), or on the collapsed strip as
// well. Only the neutral ink: a glyph that shows a state (charging, low,
// unread, a warning) keeps its own colour wherever this says, because that
// colour is the message.
var ACCENT_GLYPHS = ["off", "overview", "all"]

function accentGlyphs(value) {
    return ACCENT_GLYPHS.indexOf(value) >= 0 ? value : "off"
}

// Whether the glyphs in `where` ("overview", the open notch's pages, or
// "strip") take the accent.
function glyphsInAccent(setting, where) {
    const value = accentGlyphs(setting)
    if (where === "overview") return value === "overview" || value === "all"
    if (where === "strip") return value === "all"
    return false
}

// ---- the collapsed body ------------------------------------------------------
// How round the collapsed shape's bottom corners are and how much air the
// strip keeps at both ends (notch.bodyRadius / bodyPadding), as numbers at the
// Default step's 32 px; the size step scales them with the height. The
// theme's tokens are the defaults (14 / 22); a profile may carry others (the
// notch presets did until round 26). `BODY_RANGES` names them by their
// setting, for the IPC's checks.
var BODY_RADIUS = { min: 0, max: 32 }
var BODY_PADDING = { min: 0, max: 48 }
var BODY_RANGES = { bodyRadius: BODY_RADIUS, bodyPadding: BODY_PADDING }

// notch.size: steps like a cursor's size (round 20, the user: one too small
// should simply be made bigger), as the body's height in pixels - the same
// four in every profile (round 24; they were factors on a profile's own
// height, so each profile showed other numbers). The air, the corners and
// everything in the strip scale with the height over the Default's 32.
var SIZES = { small: 28, "default": 32, large: 38, xlarge: 46 }
var SIZE_NAMES = ["small", "default", "large", "xlarge"]
var SIZE_BASE = 32

function sizeName(value) {
    return SIZE_NAMES.indexOf(value) >= 0 ? value : "default"
}

function sizeHeight(value) {
    return SIZES[sizeName(value)]
}

function sizeScale(value) {
    return sizeHeight(value) / SIZE_BASE
}

// The step nearest to a height; the lower one between two.
function nearestSize(height) {
    let best = SIZE_NAMES[0]
    for (const name of SIZE_NAMES)
        if (Math.abs(SIZES[name] - height) < Math.abs(SIZES[best] - height)) best = name
    return best
}

// Like `delay`, but the fallback is the caller's: the theme's token, which
// this file cannot see, so a value that is not a number leaves the body as
// the theme draws it.
function bodySize(value, range, fallback) {
    const number = Number(value)
    if (!isFinite(number)) return fallback
    return Math.round(Math.max(range.min, Math.min(range.max, number)))
}

// The radius the collapsed body is drawn with: the setting (already under the
// shell corner scale), never more than half the body's height. The height is
// a slider now and the radius a separate number, so a low body with large
// corners is a pair anyone can set; past half the height the bottom corners
// would run up into the ears. Clamped rather than scaled with the height: the
// corners stay the number chosen while the height moves, and only a body too
// low for them rounds off at its ends, as a pill's do. The stored radius is
// untouched.
function collapsedRadius(radius, height) {
    const r = Math.max(0, Number(radius) || 0)
    const h = Math.max(0, Number(height) || 0)
    return Math.min(r, h / 2)
}

// settings.json from before hoverMode: expandOnHover false meant "a click
// opens it". The old key is dropped either way; SettingsService would drop it
// as unknown anyway, and this keeps what it meant.
// And from before the steps were heights (round 24): notch.bodyHeight was the
// profile's own height under factors 0.85 / 1 / 1.2 / 1.4. What it drew becomes
// the nearest step (38 -> large, 32 and 34 -> default), and a stored radius and
// air are taken to the Default's 32 so they draw as before at that step.
var OLD_FACTORS = { small: 0.85, "default": 1, large: 1.2, xlarge: 1.4 }

function migrateBody(notch) {
    const stored = Number(notch.bodyHeight)
    const next = {}
    for (const key of Object.keys(notch))
        if (key !== "bodyHeight") next[key] = notch[key]
    if (!isFinite(stored)) return next
    const old = Math.max(24, Math.min(64, stored)) * OLD_FACTORS[sizeName(notch.size)]
    next.size = nearestSize(old)
    const rescale = (key, range) => {
        const value = Number(notch[key])
        if (notch[key] === undefined || !isFinite(value)) return
        next[key] = Math.round(Math.max(range.min, Math.min(range.max, value * old / stored * SIZE_BASE / SIZES[next.size])))
    }
    rescale("bodyRadius", BODY_RADIUS)
    rescale("bodyPadding", BODY_PADDING)
    return next
}

function migrate(document) {
    if (!document || typeof document !== "object") return document
    const notch = document.notch
    if (!notch || typeof notch !== "object" || (notch.expandOnHover === undefined && notch.bodyHeight === undefined))
        return document
    let next = {}
    for (const key of Object.keys(notch))
        if (key !== "expandOnHover") next[key] = notch[key]
    if (notch.expandOnHover !== undefined && next.hoverMode === undefined)
        next.hoverMode = notch.expandOnHover === false ? "click" : "hover"
    if (next.bodyHeight !== undefined) next = migrateBody(next)
    const result = Object.assign({}, document)
    result.notch = next
    return result
}

// ---- where the notch stands (round 25: the movable notch) -----------------
// Dragged with SUPER+ALT held (NotchDrag), the notch stands anywhere along the
// top edge; only the top centre is "home", where it is exactly what it was -
// attached or a pill as `notch.shape` says, reserving its band. Off home it
// is a pill and reserves nothing, so the windows take the top.
//
// One place per monitor, in a profile's settings (`notch.places`, a JSON
// object as text): { "<connector>": { description, edge, offset } }. Found by
// DisplayLogic.matchKey, the description first, as the saved display
// settings are: a dock hands out connector names in the order it finds its
// screens. A monitor without an entry is at home. `offset` is where the
// notch's middle stands along its edge, 0 to 1 of the screen.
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

// The text with this monitor's place in it. Home is no entry at all, so a
// notch dragged back leaves the setting as it was before it ever moved.
function withPlace(places, monitor, place, monitors) {
    const next = {}
    const key = DisplayLogic.matchKey(places || {}, monitor, monitors || [])
    for (const name of Object.keys(places || {}))
        if (name !== key && name !== monitor.name) next[name] = places[name]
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

// The shape it is drawn as: the user's own at home, a pill anywhere else on
// the top edge, and on a side the half-round tab attached to it ("edge").
// `notch.shape` itself is never written by a drag, so home gives back
// exactly what it was.
function placedShape(shape, place) {
    const own = shape === "pill" ? "pill" : "notch"
    if (place && (place.edge === "left" || place.edge === "right")) return "edge"
    return isHome(place) ? own : "pill"
}

function sideEdge(edge) { return edge === "left" || edge === "right" }

// Where the dragged notch lands when it is let go: at the edge nearest to
// where it was dropped, the screen's own proportions taken out - the top,
// the left or the right side, never the bottom (the dock's); a point below
// the middle goes to the nearer side. A side that `blocked` names (a dock
// stands there) is left out. Along the top the home snap applies; on a side
// it lands at the height it was dropped at. `x`, `y`: the notch's middle.
function dropPlace(x, y, screenWidth, screenHeight, snap, blocked) {
    const width = Math.max(1, Number(screenWidth) || 1)
    const height = Math.max(1, Number(screenHeight) || 1)
    const px = Math.max(0, Math.min(width, Number(x) || 0))
    const py = Math.max(0, Math.min(height, Number(y) || 0))
    const no = Array.isArray(blocked) ? blocked : []
    const choices = [{ edge: "top", distance: py / height }]
    if (no.indexOf("left") < 0) choices.push({ edge: "left", distance: px / width })
    if (no.indexOf("right") < 0) choices.push({ edge: "right", distance: (width - px) / width })
    const nearest = choices.reduce((best, item) => item.distance < best.distance ? item : best)
    if (nearest.edge !== "top") return { edge: nearest.edge, offset: py / height }
    return snapHome({ edge: "top", offset: px / width }, width, snap)
}

// The pointer as Hyprland's `j/cursorpos` request answers it (`{"x": 5280,
// "y": 12}`, global logical pixels; read up to its closing brace, which may
// be cut off), as a point on the screen that starts at `originX`/`originY`;
// null for anything else (an error, an empty answer).
function cursorPoint(text, originX, originY) {
    const match = /"x":\s*(-?\d+(?:\.\d+)?)\s*,\s*"y":\s*(-?\d+(?:\.\d+)?)/.exec(String(text || ""))
    if (!match) return null
    return { x: Number(match[1]) - (Number(originX) || 0), y: Number(match[2]) - (Number(originY) || 0) }
}

// The closed tab on a side: as deep as the top notch is tall, a little
// shorter than twice that along the edge, its far side round (the user:
// half-round at the edge, only a dot in it).
function sideTab(bodyHeight) {
    const depth = Math.max(8, Math.round((Number(bodyHeight) || 32) * 0.6))
    return { depth: depth, length: Math.round(depth * 2.5) }
}

// The middle of a body `size` wide (ears included) standing at `centre`,
// kept `margin` inside the screen: a notch dragged to the edge stops there,
// and its overview opens into the screen, not past it.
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

// ---- the notch as a bar (round 26) -----------------------------------------
// SUPER+R grows the notch at home into a band across the whole top edge: the
// notch stays where it is, clock and all, and the band (shell/notch/NotchBar)
// carries the workspaces and what is playing on its left, the status and the
// tray on its right. Open or not per monitor and profile (`notch.bars`, a
// JSON object as text: { "<connector>": { description } }), found as the
// places are; a monitor without an entry shows the notch alone.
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
    const next = {}
    const key = DisplayLogic.matchKey(bars || {}, monitor, monitors || [])
    for (const name of Object.keys(bars || {}))
        if (name !== key && name !== monitor.name) next[name] = bars[name]
    if (on === true) next[monitor.name] = { description: String(monitor.description || "") }
    return Object.keys(next).length ? JSON.stringify(next) : ""
}

// The types the band carries, in its order, less those the notch's own strip
// shows on that screen already (`shown`: an island's dots, Wi-Fi, battery).
// The right side in Windows 11's order (the user, 15.12.): the tray, the
// status, the notifications at the far end.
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

// How soon after the open notch gives up or takes the keyboard (the Notes
// page, round 26) a cleared focus grab is that change's, not a click
// elsewhere: Hyprland ends the grab when a surface in it changes its
// keyboard interactivity (probed nested).
var KEYS_REGRAB_MS = 400
