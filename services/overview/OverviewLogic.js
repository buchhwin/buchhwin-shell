.pragma library
.import "../workspaces/WorkspaceLogic.js" as Workspaces
.import "../hypr/HiddenWindows.js" as Hidden

// Pure helpers for the window overview: workspaces with their windows placed
// relative to the monitor, from `hyprctl -j clients / monitors / workspaces`.

function logicalMonitor(monitor) {
    const rotated = Number(monitor.transform) % 2 === 1
    const scale = Number(monitor.scale) || 1
    return {
        id: monitor.id, name: String(monitor.name), x: Number(monitor.x) || 0, y: Number(monitor.y) || 0,
        width: Math.round((rotated ? monitor.height : monitor.width) / scale),
        height: Math.round((rotated ? monitor.width : monitor.height) / scale),
        focused: monitor.focused === true,
        activeWorkspace: monitor.activeWorkspace ? Number(monitor.activeWorkspace.id) : -1,
        model: String(monitor.model || "")
    }
}

// What a monitor's row is called after its number: the model where the
// monitor names one, since the connector (DP-8, DP-10) changes with the port
// a dock hands out, and the connector where the model is a bare product code
// (the laptop's own panel says "0x41B5") or missing.
function monitorTitle(screen) {
    const model = String(screen && screen.model || "").trim()
    return model.length && !/^(0x)?[0-9a-f]+$/i.test(model) ? model : String(screen && screen.name || "")
}

function clamp01(value) {
    return Math.max(0, Math.min(1, value))
}

// Workspaces (regular ids > 0) sorted by id, each with windows in stacking
// order (least recently focused first so the latest is drawn on top): what
// exists, as the indicator shows it.
function build(clients, monitors, workspaces) {
    const screens = (monitors || []).map(logicalMonitor)
    const byId = {}
    const ensure = (id, name, monitorId) => {
        if (!byId[id]) {
            const screen = screens.find(item => item.id === monitorId) || screens[0] || { name: "", x: 0, y: 0, width: 1920, height: 1080, activeWorkspace: -1 }
            byId[id] = { id: id, name: String(name || id), monitor: screen.name, active: screen.activeWorkspace === id,
                         aspect: screen.height / Math.max(1, screen.width), windows: [], screen: screen }
        }
        return byId[id]
    }
    for (const workspace of workspaces || [])
        if (Number(workspace.id) > 0) ensure(Number(workspace.id), workspace.name, workspace.monitorID)
    for (const client of clients || []) {
        if (!client || !client.workspace || Number(client.workspace.id) <= 0 || client.mapped === false || client.hidden === true
            || Hidden.isHiddenClient(client)) continue
        const entry = ensure(Number(client.workspace.id), client.workspace.name, client.monitor)
        const screen = entry.screen
        const at = Array.isArray(client.at) ? client.at : [0, 0]
        const size = Array.isArray(client.size) ? client.size : [0, 0]
        const x = clamp01((at[0] - screen.x) / Math.max(1, screen.width))
        const y = clamp01((at[1] - screen.y) / Math.max(1, screen.height))
        entry.windows.push({
            address: String(client.address), title: String(client.title || ""), appClass: String(client.class || ""),
            x: x, y: y,
            width: Math.max(0.02, Math.min(1 - x, size[0] / Math.max(1, screen.width))),
            height: Math.max(0.02, Math.min(1 - y, size[1] / Math.max(1, screen.height))),
            floating: client.floating === true, fullscreen: Number(client.fullscreen) > 0,
            focusOrder: Number(client.focusHistoryID) >= 0 ? Number(client.focusHistoryID) : 999
        })
    }
    const order = Workspaces.monitorOrder(screens)
    return Object.keys(byId).map(Number).sort((a, b) => a - b).map(id => {
        const entry = byId[id]
        entry.windows.sort((a, b) => b.focusOrder - a.focusOrder)
        delete entry.screen
        // What the card is called. With blocks that is the monitor's own
        // number, unless the workspace has a name somebody chose, or unless it
        // is sitting on a monitor whose block it does not belong to - then the
        // real number, because two cards called "1" in one overview is worse
        // than a number that looks odd.
        const home = order.indexOf(entry.monitor)
        const mine = home >= 0 && Workspaces.monitorIndexOf(id) === home
        entry.label = Workspaces.labelOf(id, entry.name, mine)
        return entry
    })
}

// The overview, gathered by monitor: one row per screen, in the order the
// Displays page numbers them, with the screen the overview opened on first
// because that is where you look. One flow of every workspace of every monitor
// is unreadable the moment there is more than one screen - and with blocks it
// can be twenty-seven cards.
//
// Each row carries its "New workspace" card (`newCard`): the next free number
// of its own monitor's block.
function groups(entries, monitors) {
    const screens = (monitors || []).map(logicalMonitor)
    const order = Workspaces.monitorOrder(screens)
    const focusedName = (screens.find(item => item.focused) || {}).name || ""
    const list = (entries || [])
    const result = []
    for (let index = 0; index < order.length; ++index) {
        const screen = screens.find(item => item.name === order[index])
        const mine = list.filter(entry => entry.monitor === order[index])
        // Each row's cards get their own screen's shape: a portrait monitor
        // beside two landscape ones is exactly the case this is for, and one
        // aspect for all three would draw the windows wrong.
        const aspect = screen ? screen.height / Math.max(1, screen.width) : 0.5625
        const focused = order[index] === focusedName
        // Where this monitor's block of numbers starts, so the row's "New
        // workspace" card offers the next free one *of this monitor*.
        const base = index * Workspaces.perMonitorBlock
        const offered = nextFreeIn(mine, base)
        result.push({
            monitor: order[index],
            title: monitorTitle(screen),
            number: index + 1,
            focused: focused,
            base: base,
            aspect: aspect,
            workspaces: mine,
            newCard: offered > 0 ? newCard(offered, order[index], aspect) : null
        })
    }
    // A workspace on a monitor the list does not know keeps a row of its own
    // rather than vanishing from the overview entirely. Last, because it is
    // the one nobody is looking for.
    const orphans = list.filter(entry => order.indexOf(entry.monitor) < 0)
    if (orphans.length)
        result.push({ monitor: "", title: "", number: 0, focused: false, base: 0, aspect: 0.5625, workspaces: orphans,
                      newCard: newCard(nextFreeIn(orphans, 0), "", 0.5625) })
    // **The rows stay in the monitors' own order**, left to right, and the
    // focused one is marked rather than moved. It used to be pulled to the
    // front, which made sense while there was a row per *workspace*; with a
    // row per monitor it throws the one thing this layout is for away. The
    // rows then stood in a different order every time depending on which
    // screen the overview was opened from - left, middle, right becomes
    // middle, left, right - which reads as the workspaces being jumbled
    // again. A row already says "Monitor 2 - DP-2" and draws that in
    // the accent colour when it is the focused one; that is enough to find it,
    // and it costs nothing to look for.
    return result
}

// A row's "New workspace" card: shaped like the row's other cards, with the
// number a click on it opens.
function newCard(id, monitor, aspect) {
    return { id: id, label: "", name: "", windows: [], aspect: aspect, active: false, monitor: monitor,
             placeholder: true }
}

// `hyprctl -j --batch "clients; monitors; workspaces"`: one process for the
// three answers instead of a shell and three hyprctl. Hyprland writes the
// answers one after another with blank lines between them, and pretty JSON
// has no blank line inside (a string cannot hold a raw newline). `names` are
// the commands in their order; the answer is { name: value } or null when it
// is not exactly that many JSON documents, so the caller can fall back.
function parseBatch(text, names) {
    const keys = Array.isArray(names) ? names : []
    const parts = String(text || "").split(/\n[ \t]*\n/).map(part => part.trim()).filter(part => part.length)
    if (!keys.length || parts.length !== keys.length) return null
    const result = {}
    try {
        for (let index = 0; index < keys.length; ++index) result[keys[index]] = JSON.parse(parts[index])
    } catch (error) {
        return null
    }
    return result
}

function matches(window, query) {
    const q = String(query || "").trim().toLowerCase()
    return !q.length || window.title.toLowerCase().includes(q) || window.appClass.toLowerCase().includes(q)
}

// The next free number inside one monitor's block, for that row's "New
// workspace" card. A global next-free would hand the third monitor the number
// 2, which belongs to the first.
function nextFreeIn(workspaces, base) {
    const start = Math.max(0, Math.round(Number(base)) || 0)
    const ids = (workspaces || []).map(workspace => workspace.id)
    for (let local = 1; local <= Workspaces.perMonitorBlock; ++local)
        if (ids.indexOf(start + local) < 0) return start + local
    return start + 1
}

function normalizeAddress(address) {
    const text = String(address || "").toLowerCase()
    return text.startsWith("0x") ? text.slice(2) : text
}
