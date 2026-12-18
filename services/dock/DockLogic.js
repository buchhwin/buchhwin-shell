.pragma library
.import "../hypr/HiddenWindows.js" as Hidden
.import "../workspaces/WorkspaceLogic.js" as Workspaces
.import "RevealLogic.js" as Reveal

// The dock (shell/dock/Dock.qml, services/DockService.qml): pinned apps and the apps that have windows,
// along one edge of a screen. Plain arithmetic, so the tests can ask it everything.

var VISIBILITY = ["always", "intellihide", "hidden"]
// Dots under an app: one per window, up to this many.
var MAX_DOTS = 3
// The smallest an icon is fitted down to when the edge runs out of room.
var MIN_ICON = 20

// Hyprland's events after which a window may have come over the dock or left it. A floating window
// moved by hand sends none (the slow poll, needsPoll); focus changes move no window and are left out.
var COVER_EVENTS = ["openwindow", "closewindow", "movewindow", "movewindowv2", "changefloatingmode",
    "fullscreen", "workspace", "workspacev2", "activespecial",
    "activespecialv2", "moveworkspace", "moveworkspacev2", "pin", "togglegroup", "moveintogroup",
    "moveoutofgroup", "monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2", "configreloaded"]
function lower(text) { return String(text || "").toLowerCase() }

// ---- settings ------------------------------------------------------------------
// A value for `dock setOption KEY VALUE`, or null when it is not one.
function optionValue(key, value) {
    const text = String(value === undefined || value === null ? "" : value).trim()
    switch (key) {
    case "enabled": return text === "true" ? true : text === "false" ? false : null
    case "visibility": return VISIBILITY.indexOf(text) >= 0 ? text : null
    }
    return null
}

// ---- windows and apps ------------------------------------------------------------
function lastSegment(id) {
    const parts = String(id || "").split(".")
    return parts[parts.length - 1]
}

// The app a window class belongs to: a pinned one first, in the pins' order
// (two desktop files for one browser attach to the one that is pinned), then
// what the lookup finds, else the class itself.
function resolve(cls, pins, lookup) {
    return resolver(pins, lookup)(cls)
}

// resolve() for one list of pins, remembering each class's answer: a dock's windows name few classes,
// over and over. A pin matches a class by its id, its StartupWMClass or the last reverse-DNS segment,
// whatever the case. `hint`: the entry a window says it is beyond its class (a Citrix session,
// citrixEntryFor): the pinned one of that id, else the entry itself (`byId`), else the class.
function resolver(pins, lookup, byId) {
    const list = Array.prototype.slice.call(pins || []).filter(pin => pin && lower(pin.id).length > 0)
        .map(pin => ({ entry: pin, id: lower(pin.id), wm: lower(pin.startupClass), last: lower(lastSegment(pin.id)) }))
    const known = Object.create(null)
    const hinted = Object.create(null)
    const classOf = function (cls) {
        const name = String(cls || "")
        if (!name.length) return null
        if (known[name] !== undefined) return known[name]
        const low = lower(name)
        const tail = lower(lastSegment(name))
        let found = null
        for (const pin of list) {
            if (low === pin.id || (pin.wm.length > 0 && low === pin.wm) || low === pin.last || pin.id === tail) {
                found = { key: "app:" + pin.entry.id, entry: pin.entry }
                break
            }
        }
        if (!found) {
            const entry = typeof lookup === "function" ? lookup(name) : null
            found = entry && entry.id ? { key: "app:" + entry.id, entry: entry } : { key: "class:" + low, entry: null }
        }
        known[name] = found
        return found
    }
    return function (cls, hint) {
        const id = String(hint || "")
        if (!id.length || !String(cls || "").length) return classOf(cls)
        if (hinted[id] !== undefined) return hinted[id] || classOf(cls)
        const pinned = list.find(pin => pin.entry.id === id)
        const entry = pinned ? pinned.entry : typeof byId === "function" ? byId(id) : null
        hinted[id] = entry && entry.id === id ? { key: "app:" + id, entry: entry } : null
        return hinted[id] || classOf(cls)
    }
}

// ---- Citrix --------------------------------------------------------------------
// A subscribed Citrix desktop is an entry of its own (StartupWMClass = the desktop's name), but its
// session is a window of class Wfica with the desktop's name at the start of its title.
function isCitrixEntry(categories) {
    return Array.prototype.slice.call(categories || []).some(category => lower(category) === "citrix-subscribed")
}
function isCitrixSession(cls) {
    return lower(cls) === "wfica"
}
// The id of the subscribed desktop a session window's title names as a whole name ("LAB" is not
// "LABRADOR"), the longest first; "" for none. `entries`: [{ id, name, startupClass }].
function citrixEntryFor(title, entries) {
    const text = lower(title).trim()
    if (!text.length) return ""
    let best = null
    for (const entry of Array.prototype.slice.call(entries || [])) {
        const word = lower(entry && (entry.startupClass || entry.name)).trim()
        if (!word.length || text.indexOf(word) !== 0) continue
        const next = text.charAt(word.length)
        if (next.length && /[0-9a-z_.-]/.test(next)) continue
        if (!best || word.length > best.length) best = { id: String(entry.id), length: word.length }
    }
    return best ? best.id : ""
}

// The windows a dock shows: none of the shell's helpers (HiddenWindows.js)
// and nothing without a class.
function visibleWindows(windows) {
    return Array.prototype.slice.call(windows || []).filter(window => window
        && String(window.appClass || "").length > 0
        && !Hidden.isHiddenClass(window.appClass)
        && String(window.workspaceName || "") !== Hidden.workspace)
}

// The dock's apps: the pins in their order, then the apps with windows in the order their first
// window appeared (`seq`), so nothing jumps about. Each: { key, entryId, name, icons, pinned, pinIndex,
// windows, running, urgent, count }. The app in front is not in it (isActive), so a focus change does
// not rebuild. `options.resolve`: a resolver() kept between builds.
function build(pins, windows, lookup, options) {
    const find = options && typeof options.resolve === "function" ? options.resolve : resolver(pins, lookup)
    const items = []
    const byKey = {}
    Array.prototype.slice.call(pins || []).forEach((pin, index) => {
        if (!pin || !pin.id || byKey["app:" + pin.id]) return
        const item = { key: "app:" + pin.id, entryId: pin.id, name: pin.name || pin.id,
                       icons: [pin.icon || "", pin.id], pinned: true, pinIndex: index, windows: [],
                       // What is stored for it: the id, or a default's token (@terminal).
                       pin: pin.pin || pin.id, special: pin.special || "", glyph: pin.glyph || "" }
        byKey[item.key] = item
        items.push(item)
    })
    const sorted = visibleWindows(windows).slice().sort((a, b) => (a.seq || 0) - (b.seq || 0))
    for (const window of sorted) {
        const found = find(window.appClass, window.entryHint)
        let item = byKey[found.key]
        if (!item) {
            const entry = found.entry
            item = { key: found.key, entryId: entry ? entry.id : "",
                     name: entry ? (entry.name || entry.id) : window.appClass,
                     icons: [entry ? entry.icon || "" : "", window.appClass], pinned: false, pinIndex: -1, windows: [],
                     pin: entry ? entry.id : "", special: "", glyph: "" }
            byKey[item.key] = item
            items.push(item)
        }
        item.windows.push({ address: window.address, workspace: window.workspace,
                            workspaceName: String(window.workspaceName || ""), monitor: window.monitor,
                            seq: window.seq || 0, urgent: window.urgent === true, appClass: String(window.appClass) })
    }
    for (const item of items) {
        item.running = item.windows.length > 0
        item.urgent = item.windows.some(window => window.urgent)
        item.count = item.windows.length
    }
    return items
}

// Whether an app is the one in front: one of its windows has the focus
// (DockService.activeAddress, "" for none).
function isActive(item, activeAddress) {
    const address = String(activeAddress || "")
    return !!item && address.length > 0 && Array.prototype.slice.call(item.windows || []).some(window => window && window.address === address)
}

// Whether a list KeyedLogic.keep handed back is the previous one object for object; the old list is
// then handed out again, so bindings on it do not re-run.
function sameObjects(previous, next) {
    const a = previous || [], b = next || []
    if (a.length !== b.length) return false
    for (let index = 0; index < a.length; ++index)
        if (a[index] !== b[index]) return false
    return true
}

// The focused window's address while it is the one in front (on the focused, a special or every
// workspace), else "". Quickshell keeps the last window as `activeToplevel` on an empty workspace.
// window: { address, workspace, pinned }.
function frontAddress(window, focusedId) {
    if (!window || !window.address) return ""
    const workspace = Number(window.workspace)
    const focused = Number(focusedId)
    if (!(focused > 0) || !(workspace > 0) || window.pinned === true) return String(window.address)
    return workspace === focused ? String(window.address) : ""
}

// What a click on an app does: start it (no window), focus its last used window (not active), the
// next of its windows by appearance (active, several), or nothing.
function clickTarget(item, activeAddress, mru) {
    if (!item) return { action: "none", address: "" }
    const windows = item.windows || []
    if (!windows.length) return { action: item.entryId ? "launch" : "none", address: "" }
    const active = windows.findIndex(window => window.address === activeAddress)
    if (active >= 0) {
        if (windows.length < 2) return { action: "none", address: "" }
        return { action: "focus", address: windows[(active + 1) % windows.length].address }
    }
    for (const address of mru || [])
        if (windows.some(window => window.address === address)) return { action: "focus", address: address }
    return { action: "focus", address: windows[0].address }
}

// The marks under an app, one per window up to `max` - or one "active" bar for the app in front, one
// "launching" for an app started and not running yet, one "window" for one without windows of its own.
function dotStates(item, running, active, launching, max) {
    const windows = Array.prototype.slice.call((item && item.windows) || [])
    if (!running) return launching ? ["launching"] : []
    if (active) return ["active"]
    if (!windows.length) return ["window"]
    const limit = Math.max(1, Math.round(Number(max) || MAX_DOTS))
    return windows.slice(0, limit).map(() => "window")
}

// The desktop action that opens a new window, else "" (never the private one). A bare "New" counts
// only when it runs the entry's own program; elsewhere it may be a new document.
// `command` is the entry's (DesktopEntry.command).
function program(command) {
    const list = Array.prototype.slice.call(command || [])
    const first = String(list.length ? list[0] : "")
    return first.split("/").pop()
}
function newWindowAction(actions, command) {
    const list = Array.prototype.slice.call(actions || [])
    const own = program(command)
    const found = list.find(action => {
        const id = String(action && action.id || "")
        if (/^(new[-_ ]?(empty[-_ ]?)?window|new[-_ ]?instance)$/i.test(id)) return true
        return /^new$/i.test(id) && own.length > 0 && program(action.command) === own
    })
    return found ? found.id : ""
}

// The rows of an app's menu, top to bottom: window (up to `maxWindows`, then "more"), new, action,
// pin/unpin, close - closing last, as in any menu, with nothing harmless right under it. A pin row
// that is off says why (`reason`: "full" or "hidden").
function menuRows(item, actions, pinnedFull, maxWindows, command) {
    if (!item) return []
    const rows = []
    const windows = item.windows || []
    const shown = Math.max(0, Math.min(windows.length, maxWindows === undefined ? windows.length : maxWindows))
    for (let index = 0; index < shown; ++index) {
        const row = { kind: "window", address: windows[index].address, workspace: windows[index].workspace,
                      workspaceName: String(windows[index].workspaceName || ""), monitor: String(windows[index].monitor || "") }
        rows.push(row)
    }
    if (windows.length > shown) rows.push({ kind: "more", count: windows.length - shown })
    // The shell's Settings and a default's placeholder: no entry of their
    // own to start a second time or to list actions of.
    if (item.special) {
        rows.push({ kind: "unpin" })
        return rows
    }
    if (item.entryId) {
        rows.push({ kind: "new" })
        const skip = newWindowAction(actions, command)
        for (const action of Array.prototype.slice.call(actions || []))
            if (action && action.id !== skip) rows.push({ kind: "action", id: action.id, name: action.name || action.id })
        if (item.pinned) rows.push({ kind: "unpin" })
        else if (item.pinnable === false) rows.push({ kind: "pin", enabled: false, reason: "hidden" })
        else rows.push(pinnedFull ? { kind: "pin", enabled: false, reason: "full" } : { kind: "pin", enabled: true })
    }
    if (windows.length) rows.push({ kind: "close", count: windows.length })
    return rows
}

// The pin limit, where the menu's pin row or a drop onto full pins meets it.
function pinLimitText(limit) {
    return "At most " + limit + " pinned"
}

// Where a window is, for its menu row: "Workspace 3" as its pip shows (WorkspaceLogic.title), a named
// workspace by its name, a special one without "special:" ("Scratchpad" for the unnamed), else nothing.
function workspaceLabel(id, name, monitor, order) {
    const text = String(name || "")
    if (text === "special" || text.indexOf("special:") === 0) {
        const rest = text.slice("special:".length)
        return rest.length && rest !== "special" ? "Scratchpad " + rest : "Scratchpad"
    }
    return Workspaces.title(id, text, monitor, order)
}

// ---- panels out of the dock -------------------------------------------------------
// Where a panel opened from a place on the dock (`rect`) stands: above a bottom dock, beside a side one,
// centred along the edge. `gap` is measured from the dock's `body` when given, else from the item.
function panelAnchor(edge, rect, gap, body) {
    if (!validRect(rect)) return {}
    const space = Math.max(0, Number(gap) || 0)
    const base = validRect(body) ? body : rect
    if (edge === "left")
        return { anchorY: Math.round(rect.y + rect.height / 2), anchorLeft: base.x + base.width + space, fromDock: true }
    if (edge === "right")
        return { anchorY: Math.round(rect.y + rect.height / 2), anchorRight: base.x - space, fromDock: true }
    return { anchorX: Math.round(rect.x + rect.width / 2), anchorBottom: base.y - space, fromDock: true }
}

// ---- covered: intellihide ------------------------------------------------------------
function validRect(rect) {
    return rect && isFinite(rect.x) && isFinite(rect.y) && rect.width > 0 && rect.height > 0
}

function overlaps(a, b, slack) {
    const s = Math.max(0, Number(slack) || 0)
    return a.x < b.x + b.width + s && a.x + a.width > b.x - s
        && a.y < b.y + b.height + s && a.y + a.height > b.y - s
}

// Whether a window counts on a dock's screen: on that monitor, on the
// workspace it shows (or the special one open over it, or pinned to all), and
// one of the windows a user sees.
function onView(window, view) {
    if (!window || !view || window.monitor !== view.monitor) return false
    if (window.hidden === true || window.mapped === false) return false
    if (Hidden.isHiddenClass(window.appClass) || String(window.workspaceName || "") === Hidden.workspace) return false
    return window.pinned === true || window.workspace === view.workspace
        || (String(view.special || "").length > 0 && window.workspaceName === view.special)
}

// A window's place (global, logical) from Hyprland's `at` and `size`: whether it has one, and the
// rect (null for none or an empty one).
function hasPlace(window) {
    return !!window && !!window.at && !!window.size && window.at.length >= 2 && window.size.length >= 2
}
function windowRect(window) {
    if (!hasPlace(window)) return null
    const rect = { x: Number(window.at[0]), y: Number(window.at[1]), width: Number(window.size[0]), height: Number(window.size[1]) }
    return validRect(rect) ? rect : null
}

// Intellihide: a window touches the dock's body (global, plus `slack`). A window without geometry
// yet does not count.
function covered(body, windows, view, slack) {
    if (!validRect(body)) return false
    for (const window of windows || []) {
        if (!onView(window, view)) continue
        const rect = windowRect(window)
        if (rect && overlaps(rect, body, slack)) return true
    }
    return false
}

// Floating windows move without an event, so while one could come over a dock or leave it the
// service polls: the focused one, one touching the dock already and one whose place is unknown. Only
// on a drawn dock (`bodies`: one per monitor, none under fullscreen), never for floating windows
// elsewhere. `active`: the focused window's address; `slack` as for covered().
function needsPoll(windows, views, bodies, active, slack) {
    const focused = String(active || "")
    for (const view of views || []) {
        const body = view ? (bodies || {})[view.monitor] : null
        if (!validRect(body)) continue
        for (const window of windows || []) {
            if (!window || window.floating !== true || !onView(window, view)) continue
            if (focused.length && window.address === focused) return true
            if (!hasPlace(window)) return true
            const rect = windowRect(window)
            if (rect && overlaps(rect, body, slack)) return true
        }
    }
    return false
}

// The poll's pace in ms: each unchanged answer steps it down, a moved window or a compositor event
// that can move one brings it back to the first step.
var POLL_STEPS = [1000, 5000, 15000]

function pollInterval(step) {
    const index = Math.max(0, Math.min(POLL_STEPS.length - 1, Math.floor(Number(step) || 0)))
    return POLL_STEPS[index]
}

function nextPollStep(step, unchanged) {
    if (unchanged !== true) return 0
    return Math.min(POLL_STEPS.length - 1, Math.max(0, Math.floor(Number(step) || 0)) + 1)
}

// What a poll compares: the place of every floating window on a drawn dock's view and whether each
// dock is covered, as a string so two polls compare by value.
function pollAnswer(windows, views, bodies, slack) {
    const parts = []
    for (const view of views || []) {
        const body = view ? (bodies || {})[view.monitor] : null
        if (!validRect(body)) continue
        parts.push(view.monitor + (covered(body, windows, view, slack) ? "+" : "-"))
        for (const window of windows || []) {
            if (!window || window.floating !== true || !onView(window, view)) continue
            const rect = windowRect(window)
            parts.push(String(window.address) + "@" + (rect ? [rect.x, rect.y, rect.width, rect.height].join(",") : "?"))
        }
    }
    return parts.join(" ")
}

// The special workspace open on each monitor, from `hyprctl -j monitors` ("" for none). Hyprland
// only tells of one as it opens or closes, so one open before the dock listened is read this way.
function specialsFrom(monitors) {
    const result = {}
    for (const monitor of Array.prototype.slice.call(monitors || []))
        if (monitor && monitor.name)
            result[String(monitor.name)] = String(monitor.specialWorkspace && monitor.specialWorkspace.name || "")
    return result
}
// That read laid over the events: a monitor whose activespecial came after the read was asked for
// (`fresh`: { name: true }) keeps the event's word.
function seededSpecials(current, read, fresh) {
    const next = Object.assign({}, current || {})
    for (const name of Object.keys(read || {}))
        if (!(fresh || {})[name]) next[name] = read[name]
    return next
}

// Shown or not, and where input lands, for one dock: the rule it shares with an auto-hidden notch
// (RevealLogic.js), under the dock's names.
function wantRevealed(state) {
    return Reveal.wantRevealed(state)
}

function maskKind(state) {
    return Reveal.maskKind(state)
}

// The screen the key shows the dock on: the focused one when it has a dock,
// else the first that does.
function revealTarget(focused, docks) {
    const list = Array.prototype.slice.call(docks || [])
    if (list.indexOf(focused) >= 0) return focused
    return list.length ? list[0] : ""
}

// What Super+Shift+D does (DockService.toggleFromKey). `s`: { enabled, target, fullscreen, hotkey,
// peeking }. "on": switched on and shown for a moment; "fullscreen": nothing (keys armed under a
// fullscreen window would grab the keyboard when it ends); "hidden": the dock goes; "shown": with keys.
function keyAction(state) {
    const s = state || {}
    if (!s.enabled) return "on"
    if (!String(s.target || "").length) return "none"
    if (s.fullscreen) return "fullscreen"
    if (s.hotkey === s.target && !s.peeking) return "hidden"
    return "shown"
}

// The dock had the keyboard and a panel changed (`active`, "" for none): whether the dock keeps the
// keys, and whether its menu holds them meanwhile (the compositor ends the older grab when a newer one
// starts). Closed with Escape the keys come back; otherwise the dock lets them go.
function keysAfterPanel(active, withMenu, escaped) {
    const panel = String(active || "")
    if (panel === "dockMenu") return { keep: true, withMenu: true }
    if (!panel.length && withMenu) return { keep: escaped === true, withMenu: false }
    return { keep: !panel.length, withMenu: false }
}

// ---- geometry ------------------------------------------------------------------
function vertical(edge) { return edge === "left" || edge === "right" }

// The room an "always" dock reserves: body plus margin on each side, less Hyprland's `gaps_out`
// (it puts that gap before a reserved area anyway). A zone cannot be less than nothing.
function reserveZone(margin, across, gapsOut) {
    const m = Math.max(0, Number(margin) || 0)
    const a = Math.max(0, Number(across) || 0)
    const g = Math.max(0, Number(gapsOut) || 0)
    return Math.max(0, m * 2 + a - g)
}

// The icon size that fits: the setting, or smaller when `count` icons do not
// fit along `room` (never below MIN_ICON).
function fit(count, icon, gap, room, pad) {
    const n = Math.max(0, Math.round(count || 0))
    if (n === 0) return icon
    const free = room - 2 * pad - (n - 1) * gap
    return Math.max(MIN_ICON, Math.min(icon, Math.floor(free / n)))
}

// Where each icon starts along the body, and the body's length. `sep` is the index of the first
// unpinned app (-1: none), which gets a separator's room before it.
function layout(count, icon, gap, pad, sep, sepRoom) {
    const offsets = []
    let at = pad
    for (let index = 0; index < count; ++index) {
        if (index === sep && index > 0) at += sepRoom
        offsets.push(at)
        at += icon + (index < count - 1 ? gap : 0)
    }
    return { offsets: offsets, length: (count > 0 ? at : 0) + pad }
}

// ---- the surface's length --------------------------------------------------------
// A bottom dock in "fit" is only as long as its content and anchored to the bottom alone, so the
// compositor centres it. Every length change costs a configure and a frame at the wrong place, so it
// changes in whole steps only, never to shrink a little and never per frame.
var SURFACE_STEP = 256
// How long the content must have been still before the surface shrinks (ms).
var SURFACE_SETTLE = 1200

// The length the surface asks for: `need` rounded up to a step, within `room`, with the parity of
// `room` so centring lands on a whole pixel. `current` is kept while the content fits and would not
// save a whole step; `shrink` false keeps it whenever it fits (a drawn dock); `spare` is added when it
// has to grow, so the next app or two fit without another resize.
function surfaceLength(need, current, room, step, shrink, spare) {
    const r = Math.max(0, Math.floor(Number(room) || 0))
    const s = Math.max(1, Math.round(Number(step) || SURFACE_STEP))
    const n = Math.max(0, Number(need) || 0)
    const fit = target => {
        const t = Math.min(r, target)
        return r - 2 * Math.floor((r - t) / 2)
    }
    const target = fit(Math.ceil(n / s) * s)
    const c = Number(current) || 0
    if (c <= 0 || c > r || (r - c) % 2 !== 0) return target
    if (n > c) return fit(Math.ceil(n / s) * s + Math.max(0, Number(spare) || 0))
    if (shrink === true && c - target >= s) return target
    return c
}

// The body in global coordinates: moved by where the surface sits (its screen, and a bar on the same
// edge or on the sides it spans).
function globalRect(rect, screen, offsets, thickness, edge) {
    if (!validRect(rect) || !screen) return null
    const o = offsets || {}
    const x0 = screen.x + (o.left || 0)
    const y0 = screen.y + (o.top || 0)
    if (edge === "bottom")
        return { x: x0 + rect.x, y: screen.y + screen.height - (o.bottom || 0) - thickness + rect.y,
                 width: rect.width, height: rect.height }
    if (edge === "right")
        return { x: screen.x + screen.width - (o.right || 0) - thickness + rect.x, y: y0 + rect.y,
                 width: rect.width, height: rect.height }
    return { x: x0 + rect.x, y: y0 + rect.y, width: rect.width, height: rect.height }
}

// ---- drag ---------------------------------------------------------------------
// What a drop does: `index` is the place among the stored pins (without the dragged app; storedSlot).
// A pinned app moves, an unpinned one with an entry is pinned there unless the pins are full (`limit`).
function dropPlan(item, index, pinIds, limit) {
    const pins = Array.prototype.slice.call(pinIds || [])
    const pin = item ? (item.pin || item.entryId || "") : ""
    if (!pin.length) return { action: "none" }
    const others = pins.filter(id => id !== pin)
    const to = Math.max(0, Math.min(others.length, Math.round(Number(index) || 0)))
    if (item.pinned) {
        const from = pins.indexOf(pin)
        return from === to ? { action: "none" } : { action: "move", id: pin, index: to }
    }
    if (pins.length >= limit) return { action: "full" }
    return { action: "pin", id: pin, index: to }
}

// A pin's place among the defaults: @files, @terminal, @browser are the session's default apps
// (default-apps.py's categories), @settings the shell's own Settings. "" for an id.
function pinCategory(pin) {
    const text = String(pin || "")
    return text === "@files" ? "files" : text === "@terminal" ? "terminal" : text === "@browser" ? "browser" : ""
}

// The desktop id a default stands for now, from default-apps.py's list
// ([{ id: "terminal", current: "Alacritty.desktop" } …]), "" when unknown.
function defaultFor(pin, categories) {
    const category = pinCategory(pin)
    if (!category.length) return ""
    const entry = Array.prototype.slice.call(categories || []).find(item => item && item.id === category)
    return entry && entry.current ? String(entry.current).replace(/\.desktop$/, "") : ""
}

// A default's pin that names no app the dock can draw (list not read, none set, a hidden helper) keeps
// its place with the category's glyph. Once the list is `known` a click opens Settings > Default apps
// ("choose"), before that it starts the default like its hotkey ("default"). Always `special`.
// `glyphs`: { files, terminal, browser }.
var DEFAULT_NAMES = { files: "File manager", terminal: "Terminal", browser: "Web browser" }
var DEFAULT_CHOICES = { files: "Choose a file manager", terminal: "Choose a terminal", browser: "Choose a web browser" }
function defaultPlaceholder(pin, known, glyphs) {
    const category = pinCategory(pin)
    if (!category.length) return null
    return { id: "default:" + category, name: known ? DEFAULT_CHOICES[category] : DEFAULT_NAMES[category],
             icon: "", startupClass: "", pin: pin, special: known ? "choose" : "default",
             glyph: String((glyphs || {})[category] || "") }
}

// When a started app shows: a window more than it had, or the time is up. `since`: start time (ms),
// `before`: its window count then.
function launchSettled(count, before, since, now, limit) {
    return count > before || now - since >= limit
}

// The same for a start the dock watches (DockService.markLaunching): `state` at the click { since,
// before, active }, `item` now { count, active }. A single-instance app started again only raises its
// window, and an app that had windows already gets RELAUNCH_SHARE of the limit, as neither may ever
// bring a new window.
var RELAUNCH_SHARE = 0.25
function launchDeadline(state, limit) {
    const s = state || {}
    return (Number(s.since) || 0) + (Number(s.before) > 0 ? limit * RELAUNCH_SHARE : limit)
}
function launchDone(state, item, now, limit) {
    const s = state || {}
    const it = item || {}
    if (launchSettled(Number(it.count) || 0, Number(s.before) || 0, Number(s.since) || 0, now, limit)) return true
    if (it.active === true && s.active !== true) return true
    return now >= launchDeadline(s, limit)
}
// How long until the first of the starts in `states` ({ key: state }) is
// due: the one timer the service keeps for them, -1 for none.
function launchWait(states, now, limit) {
    let wait = -1
    for (const key of Object.keys(states || {})) {
        const left = Math.max(0, launchDeadline(states[key], limit) - now)
        if (wait < 0 || left < wait) wait = left
    }
    return wait
}

// The pin slot under a point along the dock: before the first pin whose middle lies past it. `pins`
// are the pins' [start, size] along the dock, without the dragged one.
function slotAt(along, pins) {
    const list = Array.prototype.slice.call(pins || [])
    for (let index = 0; index < list.length; ++index)
        if (along < list[index][0] + list[index][1] / 2) return index
    return list.length
}

// The slot a drop lands in, counted over the shown pins, as a place in the stored list (which also
// holds pins the dock cannot draw). Both without the dragged pin.
function storedSlot(slot, shownPins, storedPins, dragged) {
    const shown = Array.prototype.slice.call(shownPins || []).filter(pin => pin !== dragged)
    const others = Array.prototype.slice.call(storedPins || []).filter(pin => pin !== dragged)
    const index = Math.max(0, Math.round(Number(slot) || 0))
    if (index >= shown.length) return others.length
    const at = others.indexOf(shown[index])
    return at >= 0 ? at : others.length
}

// Whether a press has become a drag: moved `along` the dock or pulled `out` past the icon by the
// threshold (straight up off a bottom dock is how a pin is pulled off). Out counts only beyond the
// icon, so a wobbling click stays a click.
function dragStarts(along, out, threshold) {
    return Math.abs(Number(along) || 0) >= threshold || Math.max(0, Number(out) || 0) >= threshold
}
// `room`: how far the pointer can go off the body and still be on the dock's surface. Leaving the
// surface makes Qt cancel the drag, so the unpin distance is never more than that.
function unpinDistance(slot, reach, room) {
    const far = Math.max(0, Number(slot) || 0) * Math.max(0, Number(reach) || 0)
    const near = Number(room)
    return isFinite(near) && near > 0 ? Math.min(far, near) : far
}
function dragAway(item, away, slot, reach, room) {
    const out = Number(away)
    return !!item && item.pinned === true && isFinite(out) && out >= unpinDistance(slot, reach, room)
}
// What letting go of a dragged app does: a drop among the pins (`dropSlot` >= 0, the pointer still
// near the dock), an unpin for a pinned app pulled `reach` slots or more away, else nothing. An unknown
// `away` (Infinity) does nothing; a drag the system took away is cancelOutcome's.
function dragOutcome(item, away, slot, dropSlot, reach, room) {
    if (!item || !isFinite(Number(away))) return "none"
    if (dragAway(item, away, slot, reach, room)) return "unpin"
    return dropSlot >= 0 && Math.max(0, Number(away) || 0) < slot ? "drop" : "none"
}
// A drag the system took away. A pull off the dock ends that way too (leaving the surface cancels
// the press), so a cancel unpins when the pull had reached the unpin distance or was still going away
// past half of it. `away` is the last distance, `rising` whether it was growing. Else nothing.
function cancelOutcome(item, away, rising, slot, reach, room) {
    const out = Number(away)
    if (!item || item.pinned !== true || !isFinite(out)) return "none"
    if (dragAway(item, out, slot, reach, room)) return "unpin"
    return rising === true && out >= unpinDistance(slot, reach, room) / 2 ? "unpin" : "none"
}

// A drag whose app went meanwhile (last window closed, pin removed, dock gone): its icon and with it
// the end of the drag are gone, so the drag must be ended here.
function dragLost(key, items) {
    const k = String(key || "")
    return k.length > 0 && !Array.prototype.slice.call(items || []).some(item => item && item.key === k)
}

// ---- the names over the icons -------------------------------------------------------
// The name as the pointer goes over the icons. `state`: { index, shown }; `index`: the icon entered or
// left. Returns the next state and what the timers do: "show" (delay), "hide" (short grace), "stop",
// "keep". Once a name is up the next icon's shows at once; a stale leave changes nothing.
function labelAfter(state, index, entered) {
    const s = state || {}
    const at = Math.round(Number(index))
    const shown = s.shown === true
    const current = s.index === undefined || s.index === null ? -1 : s.index
    if (!entered) {
        if (at !== current) return { index: current, shown: shown, timer: "keep" }
        return { index: current, shown: shown, timer: shown ? "hide" : "stop" }
    }
    return shown ? { index: at, shown: true, timer: "stop" } : { index: at, shown: false, timer: "show" }
}

// The name once the row has `count` icons: an icon removed under the pointer sends no leave, so a
// name past the row's end is taken down and both timers stopped.
function labelInRow(state, count) {
    const s = state || {}
    const index = s.index === undefined || s.index === null ? -1 : s.index
    return index < Math.max(0, Math.round(Number(count) || 0)) ? null : { index: -1, shown: false, timer: "stop" }
}
