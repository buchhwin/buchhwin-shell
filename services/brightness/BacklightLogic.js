.pragma library

// Which /sys/class/backlight entry the backlight is (BrightnessService). `lines`: "TYPE NAME" per
// entry. The kernel's own order (firmware before platform before raw), by name among equals; "" for
// none. Unit tested (BacklightTest).
var BACKLIGHT_TYPES = ["firmware", "platform", "raw"]
function backlightDevice(lines) {
    const rank = type => { const at = BACKLIGHT_TYPES.indexOf(type); return at < 0 ? BACKLIGHT_TYPES.length : at }
    const found = String(lines || "").split("\n").map(line => line.trim().split(/\s+/))
        .filter(parts => parts.length === 2 && /^[\w.:-]+$/.test(parts[1]))
        .map(parts => ({ type: parts[0], name: parts[1] }))
    found.sort((a, b) => rank(a.type) - rank(b.type) || (a.name < b.name ? -1 : a.name > b.name ? 1 : 0))
    return found.length ? found[0].name : ""
}

// The raw value for `ratio` of `maximum` (BrightnessService.set): at least 1, so a slider at its
// bottom never turns the panel black.
function rawFor(ratio, maximum) {
    const top = Math.max(0, Math.round(Number(maximum) || 0))
    const value = Math.max(0, Math.min(1, Number(ratio) || 0))
    return Math.max(Math.min(1, top), Math.round(value * top))
}

// The level the OSD and the slider show and set, on the keys' curve (stepCommand's -e4): the
// raw value is maximum × level⁴, so a key's 5 % is a 5 % step of the level too, and the eye
// sees even steps. levelOf(current, maximum) is 0..1; rawForLevel is the raw value back, at
// least 1 (rawFor). Unit tested.
var EXPONENT = 4
function levelOf(current, maximum) {
    const top = Number(maximum) || 0
    if (top <= 0) return 0
    return Math.pow(Math.max(0, Math.min(1, (Number(current) || 0) / top)), 1 / EXPONENT)
}
function rawForLevel(level, maximum) {
    const value = Math.max(0, Math.min(1, Number(level) || 0))
    return rawFor(Math.pow(value, EXPONENT), maximum)
}

// brightnessctl's call for `steps` key presses added up (BrightnessService.step): 5 % each,
// exponential (-e4) and never down to black (-n2, a raw floor), on `device` when it is known (without -d
// brightnessctl picks its own). null for none.
// A brightness key pressed (`direction` up 1, down -1; 0 for none: the run before has ended), with
// `held` presses kept while brightnessctl runs (`busy`): kept and added up, up and down cancelling,
// or sent now as one step. { held, send }, `send` 0 for nothing to run. Unit tested.
function queueStep(held, direction, busy) {
    const total = (Math.round(Number(held)) || 0) + (direction > 0 ? 1 : direction < 0 ? -1 : 0)
    return busy ? { held: total, send: 0 } : { held: 0, send: total }
}

function stepCommand(device, steps) {
    const count = Math.round(Number(steps) || 0)
    if (count === 0) return null
    return ["brightnessctl", "-q"].concat(device ? ["-d", device] : [])
        .concat(["-e4", "-n2", "set", Math.abs(count) * 5 + "%" + (count > 0 ? "+" : "-")])
}
