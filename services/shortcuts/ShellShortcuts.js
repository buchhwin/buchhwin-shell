.pragma library

// The shell's keyboard shortcuts as Hyprland global shortcuts: hypr/hyprland.lua's
// `shell("launcher toggle")` sends `buchhwin:launcher.toggle`, which shell.qml registers and runs. A
// global shortcut arrives over the shell's own Wayland connection, without starting `sh` and the IPC
// client per key. The action is the IPC call (target, function, arguments), so a shortcut does exactly
// what `buchhwin <target> <function>` does. `checks.py binds` holds hyprland.lua to this list.

var APPID = "buchhwin"

var ACTIONS = [
    "shortcuts toggleSheet",
    "launcher toggle", "controlCenter toggle", "settings toggle", "notifications toggle",
    "dashboard toggle", "powerMenu toggle", "overview toggle", "wallpaperPicker toggle",
    "colorPicker pick", "switcher next", "switcher previous", "switcher confirm",
    "clipboard toggle", "emoji toggle",
    "brightness up", "brightness down",
    "audio up", "audio down", "audio mute", "audio micMute",
    "media toggle", "media next", "media previous",
    "dock toggle",
    "workspaces next", "workspaces previous", "workspaces moveNext", "workspaces movePrevious",
    "workspaces scroll down", "workspaces scroll up",
    "zoom increase", "zoom decrease", "zoom reset",
    "window toggleFloating",
    "notch bar",
    "gestures overview", "gestures launcher", "gestures closePanel"
].concat([1, 2, 3, 4, 5, 6, 7, 8, 9].map(n => "workspaces switchTo " + n))
 .concat([1, 2, 3, 4, 5, 6, 7, 8, 9].map(n => "workspaces move " + n))

// The touchpad swipes (hypr/hyprland.lua's gestures): sent from a gesture's Lua function, where no
// key is held for Hyprland to report on, so a swipe acts on whichever of the two events arrives.
var SWIPES = ["gestures overview", "gestures launcher", "gestures closePanel"]

// The shortcuts that act when the key is let go (`release = true` in the
// bind): Hyprland sends "released" for them, and "pressed" for the rest.
var ON_RELEASE = ["switcher confirm"]

// "launcher toggle" <-> "launcher.toggle": the protocol's id has no spaces.
function nameOf(action) {
    return String(action || "").trim().split(/\s+/).join(".")
}

// { target, fn, args } for a name, numbers as numbers (`switchTo(local: int)`).
function parse(name) {
    const parts = String(name || "").split(".").filter(part => part.length)
    if (parts.length < 2) return null
    return { target: parts[0], fn: parts[1],
             args: parts.slice(2).map(part => /^\d+$/.test(part) ? Number(part) : part) }
}

function onRelease(name) {
    return ON_RELEASE.map(nameOf).indexOf(String(name)) >= 0
}

// Whether a shortcut acts on this event (`pressed` true, or false for the
// release); a swipe acts on either.
function runsOn(name, pressed) {
    if (SWIPES.map(nameOf).indexOf(String(name)) >= 0) return true
    return onRelease(name) !== pressed
}

function names() {
    return ACTIONS.map(nameOf)
}
