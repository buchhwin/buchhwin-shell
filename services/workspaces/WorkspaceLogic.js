.pragma library
.import "../display/DisplayLogic.js" as Display

// Workspace indicator (widget and pill): which workspace numbers to show and
// their state. Pure functions, unit tested in WorkspaceTest.qml.

// Whether this workspace shows its name: pips are short bars, and only a workspace somebody named
// keeps its name.
function showsLabel(entry) {
    const item = entry || {}
    return String(item.name || "") !== String(item.id)
}

// A workspace on its way out. Hyprland destroys an empty workspace in the call that leaves it, but
// the shell hears `destroyworkspace` ~2 ms after the new one shows, and a frame in between would draw
// an extra pip. One without any window (`toplevels`), not shown on its screen and not held open
// (`kept`: a persistent rule) is already gone. Unknown counts leave everything as it was.
function leaving(item, activeId) {
    const active = Number(activeId)
    return !!item && active > 0 && item.id !== active && item.kept !== true
        && item.toplevels !== undefined && item.toplevels !== null && Number(item.toplevels) === 0
}

// A workspace from another monitor's block that is empty and not shown (after an undock every
// persistent workspace of the gone screens lands on the laptop); it goes back with its monitor. One
// with a window, the one shown and a named one stay.
function idleStray(item, base, activeId) {
    if (!item) return false
    const named = String(item.name || "") !== String(item.id)
    const mine = item.id > base && item.id <= base + perMonitorBlock
    return !named && !mine && item.id !== Number(activeId) && !(Number(item.windows) > 0)
}

// The existing workspaces of this screen. `offset` is where this monitor's block of ten starts
// (`offsetFor`); `activeId` is the workspace *this monitor* shows, `focusedId` the one with the keyboard.
// workspaces: [{ id, name, windows, screen, toplevels?, kept? }]; special ids (<= 0), `leaving` and
// `idleStray` ones are ignored. Returns [{ id, label, name, active, focused, occupied }] sorted by id,
// never empty. `label`: a name, else the number *of its own monitor*.
function entries(workspaces, screen, activeId, offset, focusedId) {
    const base = Math.max(0, Math.round(Number(offset)) || 0)
    const existing = (Array.isArray(workspaces) ? workspaces : [])
        .filter(item => item && typeof item.id === "number" && item.id > 0 && !leaving(item, activeId)
                && !idleStray(item, base, activeId))
    const byId = {}
    for (const item of existing) byId[item.id] = item
    let ids = existing.filter(item => item.screen === screen).map(item => item.id)
    // No workspace known yet (startup): show this monitor's first so the pill
    // keeps its place.
    const placeholder = ids.length === 0
    if (placeholder) ids = [base + 1]

    const active = Number(activeId)
    const focused = Number(focusedId)
    return ids.filter((id, index) => ids.indexOf(id) === index)
        .sort((a, b) => a - b)
        .map(id => {
            const item = byId[id]
            const name = item && item.name ? String(item.name) : String(id)
            const named = name !== String(id)
            // A workspace from *another* monitor's block (moved here after an unplug) shows its real number,
            // so two pips never claim the same place.
            const mine = id > base && id <= base + perMonitorBlock
            return {
                id: id,
                name: name,
                label: labelOf(id, name, mine),
                stray: !named && !mine,
                active: id === active || (placeholder && !(active > 0)),
                focused: id === focused,
                occupied: !!item && Number(item.windows) > 0
            }
        })
}

// ---- Workspaces per monitor -------------------------------------------------
// Hyprland has one global set of workspaces; here each monitor gets a block of ten ids and the keys act
// on the focused monitor. Monitor 1 keeps 1-10 (a single screen is unchanged), monitor 2 gets 11-20,
// monitor 3 21-30; the pips show 1-9 for each. No plugin: it would have to be built per Hyprland commit.
var perMonitorBlock = 10

// The order monitors are numbered in: by position (left to right, top to bottom, then by name), as
// the Displays page numbers them - except a laptop panel at a desk, which comes after every other
// screen while one is on: it comes and goes with the lid, and first in order it would move every
// block of workspaces one screen on.
function monitorOrder(monitors) {
    const list = (Array.isArray(monitors) ? monitors : [])
        .filter(item => item && typeof item.name === "string" && item.name.length)
    const panelLast = list.some(item => !Display.isInternal(item.name))
    const rank = item => panelLast && Display.isInternal(item.name) ? 1 : 0
    return list.slice()
        .sort((a, b) => rank(a) - rank(b)
            || (Number(a.x) || 0) - (Number(b.x) || 0)
            || (Number(a.y) || 0) - (Number(b.y) || 0)
            || String(a.name).localeCompare(String(b.name)))
        .map(item => String(item.name))
}

function monitorIndex(monitors, name) {
    const index = monitorOrder(monitors).indexOf(String(name))
    return index < 0 ? 0 : index
}

// The id a monitor's own workspace `local` has in the compositor.
function globalId(localId, index) {
    const local = Math.round(Number(localId))
    const slot = Math.round(Number(index))
    if (!isFinite(local) || local < 1) return 0
    return (isFinite(slot) && slot > 0 ? slot : 0) * perMonitorBlock + local
}

// And back: which of a monitor's own numbers this is, and whose it is.
function localId(id) {
    const value = Math.round(Number(id))
    if (!isFinite(value) || value < 1) return 0
    return ((value - 1) % perMonitorBlock) + 1
}

function monitorIndexOf(id) {
    const value = Math.round(Number(id))
    if (!isFinite(value) || value < 1) return 0
    return Math.floor((value - 1) / perMonitorBlock)
}

// The offset a monitor's block starts at, for `entries`.
function offsetFor(monitors, name) {
    return monitorIndex(monitors, name) * perMonitorBlock
}

// What a workspace is called on its pip and wherever the shell names one (overview, dock menu,
// launcher, Alt+Tab): a name somebody chose; else, in its own monitor's block (`mine`), its pip's number
// (the one Super+N goes to); else its real id.
function labelOf(id, name, mine) {
    const value = Math.round(Number(id))
    const text = name === undefined || name === null ? "" : String(name)
    if (text.length && text !== String(value)) return text
    if (!isFinite(value) || value < 1) return text
    return String(mine === true ? localId(value) : value)
}

// The same from where the workspace is: `monitor` the monitor it is on ("" for one that does not
// exist now); `order` the monitors in their blocks' order (`monitorOrder`), empty without blocks.
function label(id, name, monitor, order) {
    const value = Math.round(Number(id))
    const blocks = Array.isArray(order) ? order.map(String) : []
    const slot = isFinite(value) && value > 0 ? monitorIndexOf(value) : -1
    const where = monitor === undefined || monitor === null ? "" : String(monitor)
    const mine = slot >= 0 && slot < blocks.length && (!where.length || blocks.indexOf(where) === slot)
    return labelOf(value, name, mine)
}

// A special workspace (a scratchpad) as the shell names it, in Alt+Tab's badge and the dock menu
// alike: its name without "special:" ("special" for the unnamed one); null for any other.
function specialLabel(name) {
    const text = name === undefined || name === null ? "" : String(name)
    if (text === "special") return text
    return text.indexOf("special:") === 0 ? text.slice("special:".length) || "special" : null
}

// "Workspace 3", a named one by its name, "" for none known.
function title(id, name, monitor, order) {
    const text = label(id, name, monitor, order)
    return text.length ? "Workspace " + text : ""
}

// The workspaces on a monitor other than the one their block names, as `[{ id, monitor }]` moves:
// the rule binds a workspace only when it is created, and Hyprland creates one per monitor before the
// shell starts. Workspaces beyond the blocks and special ones are left where they are.
function misplaced(order, workspaces) {
    const monitors = Array.isArray(order) ? order : []
    const moves = []
    for (const workspace of (Array.isArray(workspaces) ? workspaces : [])) {
        if (!workspace) continue
        const id = Math.round(Number(workspace.id))
        if (!isFinite(id) || id < 1) continue
        const index = monitorIndexOf(id)
        if (index >= monitors.length) continue
        const wanted = monitors[index]
        if (typeof wanted !== "string" || !wanted.length) continue
        if (String(workspace.monitor || "") === wanted) continue
        moves.push({ id: id, monitor: wanted })
    }
    return moves.sort((a, b) => a.id - b.id)
}

// Which workspace each screen shows once the moves are done, as `[{ monitor, id }]` for the
// screens that need telling (what `misplaced` cannot do). `actives`: `[{ monitor, id }]` before the
// moves, `placed`: the workspaces as `misplaced` takes them (`windows` where known), `moves`: its answer.
// A screen whose workspace moves away, or that shows another block's: the one of its own some screen
// was showing, else its lowest own one, else its first (Hyprland fills an emptied monitor with the
// next free number otherwise).
// A screen a workspace moves *to* (Hyprland shows it there without a `workspace` event) goes back to
// its own - unless an arrival has windows and was on screen. Its own only when that one has windows or
// is its lowest.
// A screen showing a workspace beyond the blocks (a gone monitor's) is left alone, as `misplaced` does,
// so an undocked monitor's windows can be stayed with - but not an empty one on a screen its own
// workspaces move to (the number Hyprland gives a screen coming back on).
// `back` (optional: { name: the workspace it showed before, DisplayService.mirrorReturns }): a screen
// back from mirroring or from being off shows that one again where it is its own, else as a screen
// whose view went away.
function views(order, placed, actives, moves, back) {
    const returning = back && typeof back === "object" ? back : {}
    const monitors = Array.isArray(order) ? order : []
    const moving = (Array.isArray(moves) ? moves : []).filter(move => move && typeof move.monitor === "string")
    const movedIds = moving.map(move => Math.round(Number(move.id)))
    const workspaces = (Array.isArray(placed) ? placed : []).filter(Boolean)
    const ids = workspaces.map(item => Math.round(Number(item.id))).filter(id => id >= 1)
    const shown = (Array.isArray(actives) ? actives : []).filter(Boolean)
        .map(active => Math.round(Number(active.id))).filter(id => id >= 1)
    const windowsOf = id => {
        const item = workspaces.find(other => Math.round(Number(other.id)) === id)
        return item ? Number(item.windows) || 0 : 0
    }
    const result = []
    for (const active of (Array.isArray(actives) ? actives : [])) {
        if (!active) continue
        const index = monitors.indexOf(String(active.monitor || ""))
        if (index < 0) continue
        const name = monitors[index]
        const id = Math.round(Number(active.id))
        const valid = isFinite(id) && id >= 1 && movedIds.indexOf(id) < 0
        const own = ids.filter(other => monitorIndexOf(other) === index).sort((a, b) => a - b)
        if (Object.prototype.hasOwnProperty.call(returning, name)) {
            const before = Math.round(Number(returning[name]))
            const seen = own.filter(other => shown.indexOf(other) >= 0)
            result.push({ monitor: name, id: isFinite(before) && before >= 1 && monitorIndexOf(before) === index ? before
                                         : seen.length ? seen[0] : own.length ? own[0] : globalId(1, index) })
            continue
        }
        if (moving.some(move => move.monitor === name)) {
            const arriving = movedIds.filter(other => monitorIndexOf(other) === index
                                             && shown.indexOf(other) >= 0 && windowsOf(other) > 0)
            if (arriving.length) { result.push({ monitor: name, id: Math.min.apply(null, arriving) }); continue }
            if (valid && monitorIndexOf(id) === index && windowsOf(id) === 0 && own.length && own[0] !== id) {
                result.push({ monitor: name, id: own[0] })
                continue
            }
            if (valid && (monitorIndexOf(id) === index || (monitorIndexOf(id) >= monitors.length && windowsOf(id) > 0))) {
                result.push({ monitor: name, id: id })
                continue
            }
        } else if (valid && (monitorIndexOf(id) === index || monitorIndexOf(id) >= monitors.length)) {
            continue
        }
        const seen = own.filter(other => shown.indexOf(other) >= 0)
        result.push({ monitor: name, id: seen.length ? seen[0] : own.length ? own[0] : globalId(1, index) })
    }
    return result
}

// When the compositor started (seconds since the epoch), from its instance
// signature "<hash>_<start>_<random>"; 0 when the signature says nothing.
function signatureTime(signature) {
    const parts = String(signature || "").split("_")
    const value = parts.length >= 3 ? Number(parts[1]) : NaN
    return isFinite(value) && value > 0 ? value : 0
}

// The first look after a login: every screen showing an empty workspace other than the first of
// its own block is shown that first one (Hyprland makes a workspace per monitor before the shell is
// up). Only empty ones (an open window is never hidden), and only right after the compositor started.
function loginViews(order, placed, actives) {
    const monitors = Array.isArray(order) ? order : []
    const workspaces = (Array.isArray(placed) ? placed : []).filter(Boolean)
    const windowsOf = id => {
        const item = workspaces.find(other => Math.round(Number(other.id)) === id)
        return item ? Number(item.windows) || 0 : 0
    }
    const result = []
    for (const active of (Array.isArray(actives) ? actives : [])) {
        if (!active) continue
        const index = monitors.indexOf(String(active.monitor || ""))
        if (index < 0) continue
        const id = Math.round(Number(active.id))
        const home = globalId(1, index)
        if (id !== home && windowsOf(id) === 0) result.push({ monitor: monitors[index], id: home })
    }
    return result
}

// ---- The neighbouring workspace (Super+Page Up/Down, Super+wheel) ---------
// Where a step goes from `activeId` on one monitor: `pips` are its `entries` (a step lands on the pip
// beside the lit one), `direction` +1 or -1, `base` where the block starts (`offsetFor`). Past the last
// pip there is one new workspace, only from one with windows, and never out of the monitor's block.
// No wrap. 0 for nowhere to go.
function step(pips, activeId, direction, base) {
    const dir = Number(direction)
    const active = Math.round(Number(activeId))
    if (!isFinite(dir) || dir === 0 || !isFinite(active) || active < 1) return 0
    const list = (Array.isArray(pips) ? pips : []).filter(item => item && typeof item.id === "number" && item.id > 0)
    const ids = list.map(item => item.id).sort((a, b) => a - b)
    const beyond = dir > 0 ? ids.filter(id => id > active) : ids.filter(id => id < active).reverse()
    if (beyond.length) return beyond[0]
    const current = list.find(item => item.id === active)
    if (!current || current.occupied !== true) return 0
    const start = Math.max(0, Math.round(Number(base)) || 0)
    const next = active + (dir > 0 ? 1 : -1)
    return next > start && next <= start + perMonitorBlock ? next : 0
}
