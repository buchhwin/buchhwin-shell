.pragma library

// Which /sys/class/backlight entry the backlight is (BrightnessService).
// `lines`: "TYPE NAME" per entry, as BrightnessService lists them. The
// kernel's own order (sysfs-class-backlight: firmware before platform before
// raw, for two interfaces to one panel), by name among equals; "" for none.
// Unit tested (BacklightTest).
var BACKLIGHT_TYPES = ["firmware", "platform", "raw"]
function backlightDevice(lines) {
    const rank = type => { const at = BACKLIGHT_TYPES.indexOf(type); return at < 0 ? BACKLIGHT_TYPES.length : at }
    const found = String(lines || "").split("\n").map(line => line.trim().split(/\s+/))
        .filter(parts => parts.length === 2 && /^[\w.:-]+$/.test(parts[1]))
        .map(parts => ({ type: parts[0], name: parts[1] }))
    found.sort((a, b) => rank(a.type) - rank(b.type) || (a.name < b.name ? -1 : a.name > b.name ? 1 : 0))
    return found.length ? found[0].name : ""
}
