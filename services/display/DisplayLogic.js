.pragma library

// Pure helpers for monitor configuration through Hyprland (`hyprctl -j
// monitors all` in; rules go out through HyprCompat). Unit tested.

// 0.75 too: 100 % can be too large on a Full HD screen.
var SCALES = [0.75, 1, 1.25, 1.5, 1.75, 2]
var TRANSFORMS = [
    { value: 0, label: "Normal" },
    { value: 1, label: "90°" },
    { value: 2, label: "180°" },
    { value: 3, label: "270°" }
]
var VRR = [
    { value: 0, label: "Off" },
    { value: 1, label: "On" },
    { value: 2, label: "Fullscreen only" }
]

function round2(value) {
    return Math.round(Number(value) * 100) / 100
}

// The scales a saved file may ask for: the presets and anything near them. A number outside is a
// file written by hand or by a bug, and the monitor keeps its own.
var SCALE_MIN = 0.5
var SCALE_MAX = 3

function validScale(value) {
    const scale = Number(value)
    return isFinite(scale) && scale >= SCALE_MIN && scale <= SCALE_MAX
}

// The scale Hyprland actually runs a mode at. A scale that does not divide the mode into whole
// logical pixels is corrected (Monitor.cpp, applyMonitorRule): taken to the nearest 1/120, then to the
// first multiple of 1/120 up or down (up first, up to 89 steps) that gives whole numbers. Geometry must
// use that value: 1.67 on a 4K screen is 200/120 and 2304 wide, not 2299.
function effectiveScale(scale, width, height) {
    const asked = Number(scale) || 1
    const w = Number(width) || 0, h = Number(height) || 0
    if (w <= 0 || h <= 0) return asked
    const whole = s => (w / s) === Math.round(w / s) && (h / s) === Math.round(h / s)
    if (whole(asked)) return asked
    const search = Math.round(asked * 120)
    if (whole(search / 120)) return search / 120
    for (let i = 1; i < 90; ++i) {
        if (whole((search + i) / 120)) return (search + i) / 120
        if (search - i > 0 && whole((search - i) / 120)) return (search - i) / 120
    }
    return asked
}

function modeKey(width, height, refresh) {
    return width + "x" + height + "@" + round2(refresh).toFixed(2)
}

function parseModeString(text) {
    const match = /^(\d+)x(\d+)@([\d.]+)Hz$/.exec(String(text || ""))
    return match ? { width: Number(match[1]), height: Number(match[2]), refresh: round2(match[3]) } : null
}

// The monitor another one shows a copy of, by name, or "". `mirrorOf` is "none" for a monitor of its
// own; Hyprland 0.56 gives the source's id as a string, older builds its name, so both are read. A
// mirror is only in `hyprctl monitors all` and stands at its source's position.
function mirrorSource(item, list) {
    const of = item ? item.mirrorOf : undefined
    if (of === undefined || of === null) return ""
    const text = String(of)
    if (!text.length || text === "none") return ""
    const byName = list.find(other => other && other.name === text)
    const byId = byName || (/^\d+$/.test(text) ? list.find(other => other && other.id !== undefined && String(other.id) === text) : null)
    return byId && byId.name !== item.name ? String(byId.name) : ""
}

// Normalised monitors; the current mode is always part of `modes`.
function parseMonitors(json) {
    const list = typeof json === "string" ? JSON.parse(json) : json
    if (!Array.isArray(list)) return []
    return list.filter(item => item && typeof item.name === "string").map(item => {
        const current = { width: Number(item.width) || 0, height: Number(item.height) || 0, refresh: round2(item.refreshRate || 60) }
        const seen = {}
        const modes = (Array.isArray(item.availableModes) ? item.availableModes : [])
            .map(parseModeString).filter(Boolean).concat([current])
            .filter(mode => mode.width > 0 && !seen[modeKey(mode.width, mode.height, mode.refresh)]
                    && (seen[modeKey(mode.width, mode.height, mode.refresh)] = true))
            .sort((a, b) => b.width * b.height - a.width * a.height || b.refresh - a.refresh)
        return {
            name: item.name,
            description: String(item.description || ""),
            make: String(item.make || ""),
            model: String(item.model || ""),
            width: current.width,
            height: current.height,
            refresh: current.refresh,
            x: Number(item.x) || 0,
            y: Number(item.y) || 0,
            scale: round2(item.scale || 1),
            transform: [0, 1, 2, 3, 4, 5, 6, 7].indexOf(Number(item.transform)) >= 0 ? Number(item.transform) : 0,
            vrr: item.vrr === true ? 1 : Number(item.vrr) === 2 ? 2 : 0,
            disabled: item.disabled === true,
            focused: item.focused === true,
            // The monitor this one mirrors, or "": it has no place of its own in the layout (`shown`).
            mirror: mirrorSource(item, list),
            modes: modes
        }
    // Left to right, top to bottom; a mirror after the screens at its source's place, so the order
    // does not hang on localeCompare (which depends on the locale).
    }).sort((a, b) => a.x - b.x || a.y - b.y || (a.mirror !== "") - (b.mirror !== "") || a.name.localeCompare(b.name))
}

// Hyprland reports whether adaptive sync is active now, not the mode it was set to: "Fullscreen only"
// reads off without a fullscreen window, "On" reads off on a screen that refuses it. The monitors as
// read, with the mode last set (`set`: { name: { description, vrr } }, DisplayService.vrrSet) where
// it is on, so a set mode does not read as a change that never goes away.
function withSetVrr(monitors, set) {
    const known = set && typeof set === "object" ? set : {}
    return (Array.isArray(monitors) ? monitors : []).map(monitor => {
        const entry = Object.prototype.hasOwnProperty.call(known, monitor.name) ? known[monitor.name] : null
        if (!entry || monitor.disabled || String(entry.description || "") !== String(monitor.description || "")) return monitor
        return [1, 2].indexOf(entry.vrr) >= 0 && entry.vrr !== monitor.vrr ? Object.assign({}, monitor, { vrr: entry.vrr }) : monitor
    })
}

// The screen DisplayService.announceToXWayland moves by a pixel and back: the rightmost one that is on
// and not a mirror (a mirror's re-applied rule would stop the mirroring), nor `dark` (the laptop panel
// the lid keeps dark with dpms: a rule sent to it would light it). null: none.
function announceEntry(monitors, dark) {
    const list = (Array.isArray(monitors) ? monitors : []).filter(item => item && !item.disabled && !item.mirror
                                                                       && item.width > 0 && item.height > 0
                                                                       && (!dark || item.name !== dark))
    return list.length ? list.reduce((best, item) => item.x > best.x || (item.x === best.x && item.y > best.y) ? item : best) : null
}

// What goes back a second after the announce: the screen as it was, while it still reads as it was
// left (moved by the pixel, or not read again since). One switched off, made a mirror, gone or set
// otherwise meanwhile (a layout, the lid) has had its rule from that change: null.
function announceBack(entry, monitors) {
    if (!entry) return null
    const now = (Array.isArray(monitors) ? monitors : []).find(item => item && item.name === entry.name) || null
    if (!now || !shown(now)) return null
    const moved = Object.assign({}, entry, { x: entry.x + 1 })
    return !changed([now], [entry]) || !changed([now], [moved]) ? entry : null
}

function resolutions(monitor) {
    const seen = {}
    return monitor.modes.filter(mode => !seen[mode.width + "x" + mode.height] && (seen[mode.width + "x" + mode.height] = true))
        .map(mode => ({ value: mode.width + "x" + mode.height, label: mode.width + " × " + mode.height }))
}

// Whole hertz reads best, but 59.94 and 60.00 at one resolution would both say "60 Hz": only rates
// whose whole-hertz labels collide keep two decimals.
function refreshRates(monitor, width, height) {
    const modes = monitor.modes.filter(mode => mode.width === width && mode.height === height)
    const count = {}
    modes.forEach(mode => { count[Math.round(mode.refresh)] = (count[Math.round(mode.refresh)] || 0) + 1 })
    return modes.map(mode => ({ value: mode.refresh.toFixed(2),
        label: (count[Math.round(mode.refresh)] > 1 ? mode.refresh.toFixed(2) : String(Math.round(mode.refresh))) + " Hz" }))
}

function scaleChoices(current) {
    const list = SCALES.slice()
    if (list.indexOf(round2(current)) < 0) list.push(round2(current))
    return list.sort((a, b) => a - b)
}

// Size in layout (logical) pixels, honouring scale and rotation - at the
// scale Hyprland runs the mode at (effectiveScale), rounded the way it rounds.
function logicalSize(monitor) {
    const rotated = monitor.transform % 2 === 1
    const scale = effectiveScale(monitor.scale || 1, monitor.width, monitor.height)
    const width = (rotated ? monitor.height : monitor.width) / scale
    const height = (rotated ? monitor.width : monitor.height) / scale
    return { width: Math.round(width), height: Math.round(height) }
}

// The one scale X11 gets (one DPI for its whole screen): with "Sharp X11 applications" on, the
// largest scale any enabled monitor runs at, so an X11 window on a smaller screen is a little large
// rather than small on the big one. 1 while nothing is scaled ("nothing to tell").
function x11Scale(monitors) {
    let best = 1
    for (const monitor of (Array.isArray(monitors) ? monitors : []))
        if (monitor && !monitor.disabled && round2(monitor.scale) > best) best = round2(monitor.scale)
    return best
}

// A monitor as `changed` compares it. The scale is the one Hyprland runs the mode at (effectiveScale)
// and reports back: 1.5 asked on a 1440p screen reads 1.6, and compared as asked the two would never
// match.
function ruleFor(monitor) {
    if (monitor.disabled) return monitor.name + ",disable"
    const scale = round2(effectiveScale(monitor.scale || 1, monitor.width, monitor.height))
    // A mirror stands where its source stands, so its position is no part of it: compared with it, a
    // mirror read back would always look changed.
    if (isMirror(monitor))
        return monitor.name + "," + monitor.width + "x" + monitor.height + "@" + round2(monitor.refresh).toFixed(2)
            + ",mirror," + monitor.mirror + "," + scale + ",transform," + monitor.transform + ",vrr," + monitor.vrr
    return monitor.name + "," + monitor.width + "x" + monitor.height + "@" + round2(monitor.refresh).toFixed(2)
        + "," + Math.round(monitor.x) + "x" + Math.round(monitor.y) + "," + scale
        + ",transform," + monitor.transform + ",vrr," + monitor.vrr
}

function update(monitors, name, patch) {
    return monitors.map(monitor => monitor.name === name ? Object.assign({}, monitor, patch) : monitor)
}

function enabledCount(monitors) {
    return monitors.filter(monitor => !monitor.disabled).length
}

// A monitor that mirrors another (Settings > Displays' "Mirror").
function isMirror(monitor) {
    return !!monitor && typeof monitor.mirror === "string" && monitor.mirror.length > 0
}

// A monitor with a place of its own in the layout: on, and not a mirror (drawn at its source's
// position, so no rule about places counts it).
function shown(monitor) {
    return !!monitor && !monitor.disabled && !isMirror(monitor)
}

function shownCount(monitors) {
    return monitors.filter(shown).length
}

// The monitors `name` can mirror on Settings > Displays: on, with a place of
// their own (a mirror of a mirror is refused by Hyprland), and not itself.
function mirrorChoices(monitors, name) {
    return (Array.isArray(monitors) ? monitors : []).filter(monitor => monitor.name !== name && shown(monitor))
        .map(monitor => monitor.name)
}

// The layout with every mirror that cannot be one cleared (source gone, off, a mirror or itself);
// Hyprland would show it as a screen of its own anyway. It goes at the end of the layout where its
// place is taken (placeAfter). The same list when nothing changed.
function settleMirrors(monitors) {
    const list = Array.isArray(monitors) ? monitors : []
    const broken = list.filter(monitor => isMirror(monitor) && !monitor.disabled
                               && !list.some(other => other.name === monitor.mirror && other.name !== monitor.name && shown(other)))
    if (!broken.length) return list
    let result = list.map(monitor => broken.indexOf(monitor) >= 0 ? Object.assign({}, monitor, { mirror: "" }) : monitor)
    for (const monitor of broken) {
        if (!overlapping(result)) break
        const place = placeAfter(result, monitor.name)
        result = update(result, monitor.name, place)
    }
    return result
}

function changed(before, after) {
    return JSON.stringify(before.map(ruleFor)) !== JSON.stringify(after.map(ruleFor))
}

// The draft after the monitors were read again (Settings > Displays opened, config reload, monitor
// events). A draft without changes follows the monitors; one with unapplied changes is kept while the
// same monitors are there, a monitor changed underneath taking its new state. With a monitor added or
// gone, or one the user changed also changed underneath, `dropped` says it was not kept. In the order
// of the monitors as read, as `dirty` compares them.
function refreshedDraft(previous, live, draft) {
    const before = previous || []
    const now = live || []
    const edited = draft || []
    if (!edited.length || !changed(before, edited)) return { draft: now.slice(), dropped: false }
    const lost = { draft: now.slice(), dropped: true }
    const names = list => list.map(monitor => monitor.name).sort().join("\n")
    if (names(now) !== names(edited) || names(now) !== names(before)) return lost
    const next = []
    for (const is of now) {
        const was = before.find(monitor => monitor.name === is.name)
        const mine = edited.find(monitor => monitor.name === is.name)
        if (!changed([was], [is])) next.push(mine)
        else if (!changed([was], [mine])) next.push(is)
        else return lost
    }
    return { draft: next, dropped: false }
}

// Shift enabled monitors so the layout starts at 0,0. A mirror keeps the
// place it had, which is its own for when it stops being one.
function normalize(monitors) {
    const enabled = monitors.filter(shown)
    if (!enabled.length) return monitors
    const minX = Math.min.apply(null, enabled.map(monitor => monitor.x))
    const minY = Math.min.apply(null, enabled.map(monitor => monitor.y))
    return monitors.map(monitor => !shown(monitor) ? monitor : Object.assign({}, monitor, { x: monitor.x - minX, y: monitor.y - minY }))
}

// Snap a dragged monitor (logical position) to the edges of the others:
// side by side horizontally or vertically, aligned at the matching edge.
function snap(monitors, name, x, y, threshold) {
    const target = monitors.find(monitor => monitor.name === name)
    if (!target) return { x: x, y: y }
    const size = logicalSize(target)
    let bestX = x, bestY = y, dx = threshold + 1, dy = threshold + 1
    for (const other of monitors) {
        if (other.name === name || !shown(other)) continue
        const o = logicalSize(other)
        const xs = [other.x + o.width, other.x - size.width, other.x, other.x + o.width - size.width]
        const ys = [other.y + o.height, other.y - size.height, other.y, other.y + o.height - size.height]
        for (const candidate of xs) if (Math.abs(candidate - x) < dx) { dx = Math.abs(candidate - x); bestX = candidate }
        for (const candidate of ys) if (Math.abs(candidate - y) < dy) { dy = Math.abs(candidate - y); bestY = candidate }
    }
    return placeApart(monitors, name, dx <= threshold ? bestX : Math.round(x), dy <= threshold ? bestY : Math.round(y))
}

// A place for the monitor that overlaps nobody: moved out of every enabled monitor it would cover,
// along the axis of the smaller move, towards the side its centre is on. Hyprland keeps explicit
// positions as given and only warns about overlaps (input then lands on the wrong screen), so no
// position may leave here overlapping.
function placeApart(monitors, name, x, y) {
    const target = monitors.find(monitor => monitor.name === name)
    let px = Math.round(x), py = Math.round(y)
    if (!target) return { x: px, y: py }
    const size = logicalSize(target)
    for (let pass = 0; pass < 8; ++pass) {
        let moved = false
        for (const other of monitors) {
            if (other.name === name || !shown(other)) continue
            const o = logicalSize(other)
            const overlapX = Math.min(px + size.width, other.x + o.width) - Math.max(px, other.x)
            const overlapY = Math.min(py + size.height, other.y + o.height) - Math.max(py, other.y)
            if (overlapX <= 0 || overlapY <= 0) continue
            if (overlapX <= overlapY) px += px + size.width / 2 < other.x + o.width / 2 ? -overlapX : overlapX
            else py += py + size.height / 2 < other.y + o.height / 2 ? -overlapY : overlapY
            moved = true
        }
        if (!moved) break
    }
    return { x: px, y: py }
}

// The whole layout without overlaps: enabled monitors placed one after another, left to right and
// top to bottom, each pushed out of the ones already placed (placeApart); a clean layout is unchanged.
// Run on load and after a resolution, scale or rotation change, which change a size under neighbours.
// `last` (a name, optional) is placed after all others and, where it lands on one, at the end of the
// layout (placeAfter): a panel coming back on must neither push the desk's screens nor come first.
function spread(monitors, last) {
    const result = monitors.slice()
    const order = result.map((monitor, index) => index).filter(index => shown(result[index]))
        .sort((a, b) => (result[a].name === last) - (result[b].name === last)
                        || result[a].x - result[b].x || result[a].y - result[b].y)
    const placed = []
    for (const index of order) {
        const monitor = result[index]
        const position = monitor.name === last
            ? (overlapping(placed.concat([monitor])) ? placeAfter(placed.concat([monitor]), monitor.name) : { x: monitor.x, y: monitor.y })
            : placeApart(placed.concat([monitor]), monitor.name, monitor.x, monitor.y)
        result[index] = Object.assign({}, monitor, position)
        placed.push(result[index])
    }
    return result
}

// A place right of every other enabled monitor, level with the top of the layout, for a screen
// coming back to a layout arranged without it: the monitor order goes by position
// (WorkspaceLogic.monitorOrder), so anywhere else every block of workspaces would move one screen on.
function placeAfter(monitors, name) {
    const target = monitors.find(monitor => monitor.name === name)
    const others = monitors.filter(monitor => monitor.name !== name && shown(monitor))
    if (!others.length) return target ? { x: Math.round(target.x), y: Math.round(target.y) } : { x: 0, y: 0 }
    return {
        x: Math.max.apply(null, others.map(monitor => monitor.x + logicalSize(monitor).width)),
        y: Math.min.apply(null, others.map(monitor => monitor.y))
    }
}

// Move a monitor by whole steps with the arrow keys, then let `snap` finish. `step` is in logical
// pixels like x and y, so a step is the same distance at any scale. The snap runs after the step, so
// the last step before an edge lands on it.
function nudge(monitors, name, dx, dy, step, threshold) {
    const target = monitors.find(monitor => monitor.name === name)
    if (!target) return null
    const size = Math.abs(Math.round(Number(step))) || 1
    const moveX = Math.sign(Number(dx) || 0) * size
    const moveY = Math.sign(Number(dy) || 0) * size
    if (moveX === 0 && moveY === 0) return { x: Math.round(target.x), y: Math.round(target.y) }
    return snap(monitors, name, Math.round(target.x) + moveX, Math.round(target.y) + moveY,
                Math.max(0, Number(threshold) || 0))
}

// True when enabled monitors overlap: Hyprland keeps such positions and input lands on the wrong
// screen, so the page refuses to apply it.
function overlapping(monitors) {
    const enabled = monitors.filter(shown)
    for (let i = 0; i < enabled.length; ++i) {
        for (let j = i + 1; j < enabled.length; ++j) {
            const a = enabled[i], b = enabled[j]
            const sa = logicalSize(a), sb = logicalSize(b)
            if (a.x < b.x + sb.width && b.x < a.x + sa.width && a.y < b.y + sb.height && b.y < a.y + sa.height) return true
        }
    }
    return false
}

// Laptop panels (for the lid).
function isInternal(name) {
    return /^(eDP|LVDS|DSI)/.test(String(name))
}

// Lid closed with "screen off": disable the internal panel when another
// monitor is on (windows move there), otherwise only switch it off (dpms) so
// the session keeps an output.
function lidPlan(monitors, internalName) {
    if (!monitors.some(monitor => monitor.name === internalName)) return "none"
    return monitors.some(monitor => monitor.name !== internalName && !monitor.disabled) ? "disable" : "dpms"
}

// What closing the lid does (IdleService), as { panel, lock, suspend }; `panel` goes to
// DisplayService.setLidClosed (lidPlan). At a desk (another screen on) the panel goes off and the laptop
// stays awake whatever the action, the shell holding the lid switch itself; "Lock" still locks. On its
// own the laptop does what the action says: "Screen off", "Lock", "Sleep" (after a moment), "Nothing".
function lidClose(action, monitors, internalName) {
    const docked = lidPlan(Array.isArray(monitors) ? monitors : [], internalName) === "disable"
    return {
        panel: docked || action === "screenOff",
        lock: action === "lock",
        suspend: !docked && action === "suspend"
    }
}

// The laptop panel as it comes back when the lid opens, or null when there is nothing to switch on.
// `restore`: the panel before the lid took it (DisplayService.lidRestore), `saved`: the monitors file.
// A panel switched off with the lid open (saved "off" with `lidOpen`) stays off. Beside other screens it
// goes to its saved place where free, else after them (placeAfter), so it does not come first.
function lidOpenTarget(monitors, saved, internalName, restore) {
    const list = Array.isArray(monitors) ? monitors : []
    const panel = list.find(monitor => monitor.name === internalName)
    if (!panel) return null
    const entries = saved && saved.version === 1 && saved.monitors && typeof saved.monitors === "object" ? saved.monitors : {}
    const key = matchKey(entries, panel, list)
    const entry = key !== null ? entries[key] : null
    if (entry && entry.disabled === true && entry.lidOpen === true) return null
    const before = restore && restore.name === panel.name ? restore : null
    if (!before && !panel.disabled) return null
    const on = Object.assign({}, before || panel, { disabled: false })
    const others = list.filter(monitor => monitor.name !== panel.name && !monitor.disabled)
    if (!others.length) return on
    const placed = entry ? withEntry(on, entry, internalName) : on
    const layout = others.concat([placed])
    if (entry && !overlapping(layout)) return placed
    return Object.assign({}, placed, placeAfter(layout, panel.name))
}

// The target layout while the lid is closed: the internal panel is disabled
// whenever another monitor is enabled, and enabled again when it is the last one.
function lidAdjusted(monitors, internalName, lidClosed) {
    if (!lidClosed || !internalName) return monitors
    const plan = lidPlan(monitors.map(monitor => monitor.name === internalName ? Object.assign({}, monitor, { disabled: false }) : monitor), internalName)
    if (plan === "none") return monitors
    return update(monitors, internalName, { disabled: plan === "disable" })
}

// The target layout while nobody has said yet whether the lid is shut: a laptop panel that is off
// now stays off, so a restart at the dock with the lid shut does not switch it on for a moment. Held
// only while another screen stays on.
function lidPending(target, live, internalName) {
    if (!internalName) return target
    const now = live.find(monitor => monitor.name === internalName)
    const wanted = target.find(monitor => monitor.name === internalName)
    if (!now || !now.disabled || !wanted || wanted.disabled) return target
    if (!target.some(monitor => monitor.name !== internalName && !monitor.disabled)) return target
    return update(target, internalName, { disabled: true })
}

// What applying the saved layout makes of the live monitors (DisplayService.applySavedIfNeeded):
// `base` the saved file over them, `target` that with the lid's adjustment and, while the lid is not
// known, the panel held as it is (`held`, lidPending). null when there is nothing to do. A missing
// monitors.json alone is no reason to skip: with the lid shut the panel still has to go off. A mirror
// whose source the lid took is a screen of its own again (settleMirrors).
function savedTarget(monitors, saved, internalName, lidClosed, lidKnown) {
    if (!monitors || !monitors.length || (!saved && !lidClosed)) return null
    const base = saved ? applySaved(monitors, saved, internalName) : monitors
    const adjusted = lidAdjusted(base, internalName, lidClosed)
    const pending = !lidKnown && !lidClosed ? lidPending(adjusted, monitors, internalName) : adjusted
    return { base: base, target: settleMirrors(pending), held: pending !== adjusted }
}

// Whether `name` is the laptop panel. DisplayService passes the name it
// found (a nested session can name any output); without one the connector
// name decides, as `isInternal` does.
function isPanel(name, internalName) {
    if (internalName === undefined || internalName === null) return isInternal(name)
    return String(name) === String(internalName)
}

// Persistence: saved settings per monitor, keyed by the connector name it was last kept on. Only a
// mirror names its source, by connector and by description, so it finds it as `matchKey` does.
function toSaved(monitors) {
    const result = { version: 1, monitors: {} }
    for (const monitor of monitors) {
        result.monitors[monitor.name] = {
            description: monitor.description,
            width: monitor.width, height: monitor.height, refresh: monitor.refresh,
            x: monitor.x, y: monitor.y, scale: monitor.scale, transform: monitor.transform,
            vrr: monitor.vrr, disabled: monitor.disabled
        }
        if (isMirror(monitor)) {
            const source = monitors.find(other => other.name === monitor.mirror)
            result.monitors[monitor.name].mirror = monitor.mirror
            result.monitors[monitor.name].mirrorDescription = source ? String(source.description || "") : ""
        }
    }
    return result
}

// The monitor a saved mirror entry names among the connected ones: by description where the file has
// one (a dock hands out connector names in the order it finds screens), else by connector; never the
// monitor itself. "" when it is not there.
function savedMirrorSource(entry, monitor, monitors) {
    if (!entry || typeof entry.mirror !== "string" || !entry.mirror.length) return ""
    const list = Array.isArray(monitors) ? monitors : []
    const description = typeof entry.mirrorDescription === "string" ? entry.mirrorDescription : ""
    const found = (description.length ? list.find(other => other.name !== monitor.name && String(other.description || "") === description) : null)
        || list.find(other => other.name !== monitor.name && other.name === entry.mirror
                     && (!description.length || !String(other.description || "").length))
    return found ? found.name : ""
}

function hasEntry(entries, key) {
    return Object.prototype.hasOwnProperty.call(entries, key) && entries[key] !== null && typeof entries[key] === "object"
}

// Which saved entry belongs to this monitor, as its key, or null. By description first wherever both
// sides have one, since one connector name can be a different screen at another desk; the name decides
// only where a description is missing. The same screen on another connector finds its entry under the
// old name unless a connected screen of that name claims it: one entry never serves two screens.
function owns(monitor, entry) {
    const description = String(monitor.description || "")
    const saved = String(entry.description || "")
    return !description.length || !saved.length || saved === description
}

function matchKey(entries, monitor, monitors) {
    if (!entries || typeof entries !== "object" || !monitor) return null
    if (hasEntry(entries, monitor.name) && owns(monitor, entries[monitor.name])) return monitor.name
    const description = String(monitor.description || "")
    if (!description.length) return null
    const connected = Array.isArray(monitors) ? monitors : []
    for (const key of Object.keys(entries)) {
        if (key === monitor.name || !hasEntry(entries, key)) continue
        if (String(entries[key].description || "") !== description) continue
        const holder = connected.find(other => other && other.name === key)
        if (holder && owns(holder, entries[key])) continue
        return key
    }
    return null
}

// A monitor with a saved entry's settings. A saved "off" for the laptop panel counts only when kept
// with the lid open (`lidOpen`): the lid switches it off at runtime, and that is no choice. Files
// without the marker are read as "on".
function withEntry(monitor, entry, internalName) {
    const mode = (monitor.modes || []).find(item => item.width === entry.width && item.height === entry.height
                                                  && Math.abs(item.refresh - entry.refresh) < 0.5)
    return Object.assign({}, monitor, {
        width: mode ? mode.width : monitor.width,
        height: mode ? mode.height : monitor.height,
        refresh: mode ? mode.refresh : monitor.refresh,
        x: Number(entry.x) || 0, y: Number(entry.y) || 0,
        // A custom scale is allowed, within what a monitor can be run at.
        scale: validScale(entry.scale) ? round2(entry.scale) : monitor.scale,
        // Flipped ones (4-7) too, as parseMonitors reads them: a screen flipped in the config keeps it.
        transform: [0, 1, 2, 3, 4, 5, 6, 7].indexOf(entry.transform) >= 0 ? entry.transform : 0,
        vrr: [0, 1, 2].indexOf(entry.vrr) >= 0 ? entry.vrr : 0,
        disabled: entry.disabled === true && (!isPanel(monitor.name, internalName) || entry.lidOpen === true)
    }, isMirror(monitor) || isMirror(entry) ? { mirror: "" } : {})
}

// What Keep writes, merged into the file: entries of monitors not connected now stay. An entry under
// a connected screen's name but with another description is another desk's screen on that connector and
// moves aside to "<name>@<description>" (matchKey still finds it). With the lid shut the panel is saved
// as it is without the lid: its kept entry, else `restore`, else on and at the end (placeAfter).
// `lidOpen` on its entry says whether its on/off came from an open lid.
function kept(saved, draft, internalName, lidClosed, restore) {
    const old = saved && saved.version === 1 && saved.monitors && typeof saved.monitors === "object" ? saved.monitors : {}
    const panelName = String(internalName || "")
    const panel = panelName.length ? draft.find(monitor => monitor.name === panelName) || null : null
    let list = draft
    let lidOpen = !lidClosed
    if (lidClosed && panel && panel.disabled) {
        const key = matchKey(old, panel, draft)
        const source = restore && restore.name === panel.name ? restore : panel
        let free = key !== null ? withEntry(source, old[key], panelName) : Object.assign({}, source, { disabled: false })
        const others = draft.map(monitor => monitor.name === panel.name ? free : monitor)
        if (!free.disabled && overlapping(others)) free = Object.assign({}, free, placeAfter(others, panel.name))
        lidOpen = free.disabled
        list = draft.map(monitor => monitor.name === panel.name ? free : monitor)
    }
    const result = toSaved(list).monitors
    if (panel) result[panel.name].lidOpen = lidOpen
    const consumed = list.map(monitor => matchKey(old, monitor, list)).filter(key => key !== null)
    const names = list.map(monitor => monitor.name)
    for (const key of Object.keys(old)) {
        if (consumed.indexOf(key) >= 0 || !hasEntry(old, key)) continue
        let target = key
        if (names.indexOf(key) >= 0) {
            const description = String(old[key].description || "")
            if (!description.length) continue
            target = key + "@" + description
        }
        if (!Object.prototype.hasOwnProperty.call(result, target)) result[target] = Object.assign({}, old[key])
    }
    return { version: 1, monitors: result }
}

// The saved file with the positions `applySaved` had to correct (spread), nothing else touched
// (entries of disconnected monitors stay, so not via `toSaved`). A panel "off" without `lidOpen` is
// cleared on the way, as withEntry never applies it. Null when the file already says what the layout says.
function repairSaved(saved, monitors, internalName) {
    if (!saved || saved.version !== 1 || !saved.monitors) return null
    let changed = false
    const entries = {}
    for (const name in saved.monitors) entries[name] = Object.assign({}, saved.monitors[name])
    for (const monitor of monitors) {
        const key = matchKey(entries, monitor, monitors)
        if (key === null) continue
        const entry = entries[key]
        if (isPanel(monitor.name, internalName) && entry.disabled === true && entry.lidOpen !== true) {
            entry.disabled = false
            changed = true
        }
        // A mirror stands at its source's place: not a position to write back over its own.
        if (!shown(monitor) || isMirror(entry)) continue
        if (Number(entry.x) === monitor.x && Number(entry.y) === monitor.y) continue
        entry.x = monitor.x
        entry.y = monitor.y
        changed = true
    }
    return changed ? { version: 1, monitors: entries } : null
}

// Monitors with saved settings applied (only connected ones; never disables
// every monitor). `internalName` as in `isPanel`.
function applySaved(monitors, saved, internalName) {
    if (!saved || saved.version !== 1 || !saved.monitors) return monitors
    let back
    let mirrored = false
    const next = monitors.map(monitor => {
        const key = matchKey(saved.monitors, monitor, monitors)
        if (key === null) return monitor
        const entry = saved.monitors[key]
        let result = withEntry(monitor, entry, internalName)
        if (entry.disabled === true && !result.disabled) back = monitor.name
        const source = savedMirrorSource(entry, monitor, monitors)
        if (source.length) { result = Object.assign(result, { mirror: source }); mirrored = true }
        return result
    })
    // Spread, because positions in the file may come from wrong widths (effectiveScale) or a mode or
    // scale changed by hand. A panel whose saved "off" was not taken goes last (see `spread`); a mirror
    // whose source is off or a mirror is a screen of its own again (settleMirrors).
    if (enabledCount(next) <= 0) return monitors
    const placed = spread(next, back)
    return mirrored ? settleMirrors(placed) : placed
}
