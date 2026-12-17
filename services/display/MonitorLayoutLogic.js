.pragma library
.import "DisplayLogic.js" as Display
.import "../hypr/HyprCommands.js" as Commands

// How a monitor layout reaches Hyprland (DisplayService): in the steps it
// can take it in, as one request per step, and what the shell keeps of it
// meanwhile (the screens it takes away, the mirrors). Settings > Displays'
// apply and revert, the saved layout and the lid all go through here. Unit
// tested (MonitorLayoutTest).

function list(value) {
    return Array.isArray(value) ? value : []
}

// Whether two monitors cover each other, in the layout's logical pixels.
function covers(a, b) {
    const sa = Display.logicalSize(a), sb = Display.logicalSize(b)
    return a.x < b.x + sb.width && b.x < a.x + sa.width && a.y < b.y + sb.height && b.y < a.y + sa.height
}

// Monitors that have a place in the layout again (switched back on, or no
// longer a mirror) keep their own place where it is free and go to the end
// of the layout where it is not (Display.placeAfter): the nearest way out
// could put one first in the monitor order, and every block of workspaces
// would move one screen on.
function placeBack(monitors, names) {
    let result = list(monitors)
    for (const name of list(names)) {
        const me = result.find(monitor => monitor.name === name)
        if (!me || !Display.shown(me)) continue
        if (!result.some(other => other.name !== name && Display.shown(other) && covers(me, other))) continue
        result = Display.update(result, name, Display.placeAfter(result, name))
    }
    return result
}

// A screen on, with a place of its own, and not FALLBACK - the output
// Hyprland makes for itself while no real screen is on.
function real(monitor) {
    return !!monitor && Display.shown(monitor) && monitor.name !== "FALLBACK"
}

// A layout in the steps Hyprland can take it in, as a list of one or two
// lists of monitors to send - [] for a layout with no real screen on, which
// is never sent. Hyprland applies a layout in one pass over the monitors,
// in the order it made them, switching each on or off as it comes to it
// (0.56, MonitorRuleManager.ensureMonitorStatus). So
//   - where every screen that shows something now goes off or becomes a
//     mirror, there is a moment with no screen at all: the panel switched
//     off before the projector came on, and Hyprland fell back to an output
//     of its own and moved every workspace there and back;
//   - a mirror of a screen that is off now mirrors nothing: its source is
//     not on yet when the mirror is set, and both screens stayed side by
//     side.
// In those two cases the screens that come on (`up`: off or a mirror now, a
// place of their own in the layout) go first, alone and at their places -
// at the end of the layout where a screen still on stands there -, and the
// whole layout once they are read back on (DisplayService.send).
function steps(live, layout) {
    const now = list(live)
    const next = list(layout)
    if (!next.some(real)) return []
    const before = name => now.find(monitor => monitor.name === name) || null
    const up = next.filter(monitor => Display.shown(monitor) && !Display.shown(before(monitor.name)))
    const stays = next.some(monitor => Display.shown(monitor) && Display.shown(before(monitor.name)))
    const lateSource = next.some(monitor => !monitor.disabled && Display.isMirror(monitor) && !Display.shown(before(monitor.mirror)))
    if (!up.length || (stays && !lateSource)) return [next]
    const names = up.map(monitor => monitor.name)
    const first = placeBack(now.map(monitor => up.find(item => item.name === monitor.name) || monitor), names)
    return [first.filter(monitor => names.indexOf(monitor.name) >= 0), next]
}

// Whether every monitor named is on and shown now: the first step is in.
function cameUp(monitors, names) {
    return list(names).every(name => Display.shown(list(monitors).find(monitor => monitor.name === name) || null))
}

// The screens a layout takes away, by name: shown now, and a mirror of
// another or off in it - the ones whose workspaces Hyprland hands to the
// screens left (DisplayService.mirrorViews).
function leaving(live, layout) {
    const now = list(live)
    return list(layout).filter(monitor => !Display.shown(monitor)
                                   && Display.shown(now.find(item => item.name === monitor.name) || null))
        .map(monitor => monitor.name)
}

// ---- What Hyprland is sent ----------------------------------------------
//
// One request per layout, in each dialect, made here and nowhere else: the
// saved layout, the lid, and Settings > Displays' apply and revert all send
// what `layoutCommand` makes of their monitors.
//
// The conf dialect: the monitor keywords in one `hyprctl --batch`. Hyprland
// takes a monitor keyword at once but applies the rules only before it next
// draws a frame (0.56: the keyword schedules MonitorRuleManager's reload,
// which runs from the render's pre-checks). With the laptop panel off and
// nothing moving on the other screen nothing was drawn, and a layout that
// switched it back on left it off. The last keyword
// carries hyprctl's refresh flag (`r/`, as `hyprctl -r` does for one
// command), which redraws every screen after it. The Lua dialect's
// hl.monitor refreshes the monitors itself.
function confCommand(entries) {
    const lines = list(entries).map(entry => monitorCommand(entry).legacy).filter(line => line.length > 0)
    if (lines.length) lines[lines.length - 1] = "r/" + lines[lines.length - 1]
    return lines.join(" ; ")
}

// The Lua dialect: an hl.monitor call per monitor, in one eval. Each says
// whether it is on and what it mirrors (`monitorCommand`): hl.monitor keeps
// what an earlier call said and a new one leaves out.
function luaCommand(entries) {
    return list(entries).map(entry => monitorCommand(entry).lua).join("\n")
}

// Both, as HyprCompat.configure takes them.
function layoutCommand(entries) {
    return { legacy: confCommand(entries), legacyEmpty: [], lua: luaCommand(entries) }
}

// The monitors that are connected, as one string: the second step of a
// layout is sent while it stays the same (DisplayService.send). Names and descriptions, so another screen on the same
// connector is a change too; on or off is not (the lid's panel is listed
// either way).
function setKey(monitors) {
    return list(monitors).map(monitor => String(monitor.name) + "\u0001" + String(monitor.description || ""))
        .sort().join("\n")
}

// The monitor rule for one monitor, in both dialects (HyprCommands.monitor
// for a monitor of its own). A mirror's rule names its source; its position
// is "auto", because Hyprland puts a mirror at its source's place, and a
// mirror whose source is not there (gone a moment ago) then still lands
// beside the others rather than on top of one. In Lua it says `disabled =
// false` too: hl.monitor keeps an earlier call's "off" (Commands.monitor), and
// a screen switched off before would stay dark as a mirror.
function monitorCommand(entry) {
    if (entry.disabled || !Display.isMirror(entry)) return Commands.monitor(entry)
    const name = Commands.checkWord(entry.name)
    const source = Commands.checkWord(entry.mirror)
    const mode = Math.round(entry.width) + "x" + Math.round(entry.height) + "@" + Number(entry.refresh).toFixed(2)
    const scale = Math.round(Number(entry.scale) * 100) / 100
    return {
        legacyEmpty: [],
        legacy: "keyword monitor " + name + "," + mode + ",auto," + scale + ",transform," + Number(entry.transform)
            + ",vrr," + Number(entry.vrr) + ",mirror," + source,
        lua: "hl.monitor({ output = " + Commands.luaString(name) + ", mode = " + Commands.luaString(mode)
            + ", position = \"auto\", scale = " + scale + ", transform = " + Number(entry.transform)
            + ", vrr = " + Number(entry.vrr) + ", disabled = false, mirror = " + Commands.luaString(source) + " })"
    }
}

// The names of the monitors that mirror another, sorted: what
// HyprlandService's blocks of workspaces leave out.
function mirrorNames(monitors) {
    return list(monitors).filter(monitor => !monitor.disabled && Display.isMirror(monitor)).map(monitor => monitor.name).sort()
}
