.pragma library

// Pure helpers for keyboard, mouse and touchpad settings, applied as Hyprland
// `input:*` options through HyprCompat. Unit tested.

// Layouts and variants from an xkb rules list (/usr/share/X11/xkb/rules/evdev.lst).
function parseXkbList(text) {
    const layouts = []
    const variants = {}
    let section = ""
    for (const line of String(text || "").split("\n")) {
        const header = /^!\s*(\w+)/.exec(line)
        if (header) { section = header[1]; continue }
        if (section === "layout") {
            const match = /^\s+(\S+)\s+(.+)$/.exec(line)
            if (match) layouts.push({ value: match[1], label: match[2].trim() })
        } else if (section === "variant") {
            const match = /^\s+(\S+)\s+(\S+):\s+(.+)$/.exec(line)
            if (match) {
                if (!variants[match[2]]) variants[match[2]] = []
                variants[match[2]].push({ value: match[1], label: match[3].trim() })
            }
        }
    }
    layouts.sort((a, b) => a.label.localeCompare(b.label))
    return { layouts: layouts, variants: variants }
}

function clamp(value, low, high) {
    return Math.max(low, Math.min(high, value))
}

// Touchpad scroll speed: 0.2-2, anything unusable keeps libinput's own steps.
function scrollFactor(value) {
    const number = Number(value)
    if (!isFinite(number)) return 1
    return Math.round(clamp(number, 0.2, 2) * 100) / 100
}

// A number the setting may not be: a missing or non-numeric value falls back
// to the default rather than becoming NaN, which HyprCommands.luaValue
// refuses and which would take every input option down with it.
function number(value, fallback) {
    const result = Number(value)
    return isFinite(result) ? result : fallback
}

function validLayout(text) {
    return typeof text === "string" && /^[a-z0-9_,-]+$/i.test(text)
}

function validVariant(text) {
    return typeof text === "string" && /^[a-z0-9_,-]*$/i.test(text)
}

// The system's keyboard as localectl keeps it: XKBLAYOUT and XKBVARIANT in
// /etc/vconsole.conf (systemd 255 and later write them there), else the
// XkbLayout and XkbVariant options of /etc/X11/xorg.conf.d/00-keyboard.conf;
// { layout: "", variant: "" } when neither names one. hypr/hyprland.lua
// reads the same two files the same way, for the time before the shell.
function systemKeyboard(vconsoleText, xorgText) {
    const vconsole = String(vconsoleText || "")
    const shellValue = name => {
        const match = new RegExp("^" + name + "=\"?([^\"\n]*)", "m").exec(vconsole)
        return match ? match[1] : ""
    }
    let layout = shellValue("XKBLAYOUT")
    let variant = shellValue("XKBVARIANT")
    if (!validLayout(layout)) {
        const xorg = String(xorgText || "")
        const option = name => {
            const match = new RegExp('Option\\s+"' + name + '"\\s+"([^"]*)"').exec(xorg)
            return match ? match[1] : ""
        }
        layout = option("XkbLayout")
        variant = option("XkbVariant")
    }
    if (!validLayout(layout)) return { layout: "", variant: "" }
    return { layout: layout, variant: validVariant(variant) ? variant : "" }
}

// Sanitised values for the given settings getter (path -> value). An empty
// (or unusable) layout is the system's (`system`, systemKeyboard's answer)
// with its variant, else "us".
function values(get, system) {
    // Tested as text: a regex test of `undefined` is a test of "undefined",
    // which passes and hands the compositor a layout of that name.
    const layoutText = typeof get("input.kbLayout") === "string" ? get("input.kbLayout") : ""
    const variantText = typeof get("input.kbVariant") === "string" ? get("input.kbVariant") : ""
    const fallback = system && validLayout(system.layout) ? system : { layout: "us", variant: "" }
    const own = validLayout(layoutText)
    const layout = own ? layoutText : fallback.layout
    const variant = own ? (validVariant(variantText) ? variantText : "") : (validVariant(fallback.variant) ? fallback.variant : "")
    return {
        kb_layout: layout,
        kb_variant: variant,
        repeat_rate: Math.round(clamp(number(get("input.repeatRate"), 25), 10, 80)),
        repeat_delay: Math.round(clamp(number(get("input.repeatDelay"), 600), 150, 1000)),
        sensitivity: Math.round(clamp(number(get("input.sensitivity"), 0), -1, 1) * 100) / 100,
        // Always flat: the pointer moves as far as the hand, at any speed.
        accel_profile: "flat",
        natural_scroll: get("input.mouseNaturalScroll") === true,
        "touchpad:natural_scroll": get("input.touchpadNaturalScroll") !== false,
        // Touchpad scroll speed; 1 keeps libinput's own steps.
        "touchpad:scroll_factor": scrollFactor(get("input.touchpadScrollFactor")),
        "touchpad:tap-to-click": get("input.tapToClick") !== false,
        "touchpad:disable_while_typing": get("input.disableWhileTyping") !== false
    }
}

// Hyprland option map: { "input:kb_layout": "de", ... }.
function optionMap(settings) {
    const result = {}
    for (const key of Object.keys(settings)) result["input:" + key] = settings[key]
    return result
}
