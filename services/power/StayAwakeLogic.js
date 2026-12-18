.pragma library
.import "../appearance/TimeFormat.js" as TimeFormat

// Stay awake (IdleService): screen off, lock and sleep paused, for an hour, until the charger is
// unplugged or until it is turned off. A hold that ends by itself is what a quick switch starts unless
// another limit was picked last. Unit tested (StayAwakeTest).

var MODES = ["off", "1h", "unplug", "manual"]
// The ways a hold can end; a quick switch starts the one chosen last.
var LIMITS = ["1h", "unplug", "manual"]
var HOUR = 3600000
var MINUTE = 60000

function normalLimit(value) {
    return LIMITS.indexOf(value) >= 0 ? value : "1h"
}

// Whether a mode can be started now. "Until the charger is unplugged" needs a
// battery and a charger to unplug: on a desktop or on battery it would end at
// once, or never.
// ctx: { hasBattery, onBattery }
function offered(mode, ctx) {
    if (MODES.indexOf(mode) < 0) return false
    if (mode !== "unplug") return true
    const c = ctx || {}
    return c.hasBattery === true && c.onBattery !== true
}

// The hold a mode starts: { mode, until } (until in ms since the epoch, 0
// unless timed), or null for a mode that cannot be started now.
// ctx: { now, hasBattery, onBattery }
function start(mode, ctx) {
    if (!offered(mode, ctx)) return null
    const now = Number((ctx || {}).now)
    if (mode === "1h") return isFinite(now) ? { mode: mode, until: now + HOUR } : null
    return { mode: mode, until: 0 }
}

// What a quick switch starts: the limit chosen last, or an hour where that
// one is not offered (the charger was the last choice, and now there is none).
function quickMode(limit, ctx) {
    const wanted = normalLimit(limit)
    return offered(wanted, ctx) ? wanted : "1h"
}

// Whether a running hold is over. A timed one ends at its deadline by the wall clock: Qt's timers stand
// still in a suspend. state: { mode, until }; ctx: { now, hasBattery, onBattery }
function ended(state, ctx) {
    const s = state || {}
    const c = ctx || {}
    if (s.mode === "1h") return !(Number(c.now) < Number(s.until))
    if (s.mode === "unplug") return c.hasBattery === true && c.onBattery === true
    return false
}

// How long the timer waits before it looks again: to the deadline, and never past it. A timer
// can fire a little early (Date.now() is not its clock); it then finds the hold still running and
// waits for the rest. A deadline it cannot read: a minute.
function nextCheck(until, now) {
    const left = Number(until) - Number(now)
    if (!isFinite(left)) return MINUTE
    if (left <= 0) return 0
    return Math.max(1, left)
}

// The second line under a switch, a tile or a row. An hour says when it ends, as Do Not
// Disturb's hour does ("Until 14:30", in the clock's 12 or 24 hours): nothing to count
// down, so nothing wakes each minute.
function subtitle(mode, until, twelve) {
    if (mode === "1h") {
        const end = Number(until)
        return end > 0 ? "Until " + TimeFormat.time(new Date(end), twelve === true, ":") : "For 1 hour"
    }
    if (mode === "unplug") return "Until unplugged"
    if (mode === "manual") return "Until turned off"
    return "Off"
}

// The choices in their order, in the same words wherever they are offered:
// the control center's list and Settings > Power's row.
function title(mode) {
    return mode === "1h" ? "For 1 hour"
        : mode === "unplug" ? "Until unplugged"
        : mode === "manual" ? "Until turned off"
        : "Off"
}
