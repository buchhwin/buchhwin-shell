.pragma library

// Pure decisions for BluetoothService and the pairing dialog: who keeps
// discovery running, what a typed passkey means, when the pairing agent runs
// and what follows a pairing. Nothing here talks to BlueZ.

// ---- discovery --------------------------------------------------------------

// One step of the discovery count: a view arriving (`value` true) or leaving (false), against the
// adapter as it is now. → { viewers, start }, `start` true to search, false to stop, null to ask
// nothing. Counted rather than switched, so the last view out does not stop a search another view still
// needs; asked only when the answer changes (BlueZ answers a repeated StartDiscovery with an error).
// A view arriving while the search should run and does not is a retry ("Search again"), not one more
// viewer.
function discoveryStep(viewers, value, enabled, discovering) {
    const count = Math.max(0, Number(viewers) || 0)
    if (value && count > 0 && enabled && !discovering)
        return { viewers: count, start: true }
    const next = value ? count + 1 : Math.max(0, count - 1)
    if (!enabled) return { viewers: next, start: null }
    const wanted = next > 0
    return { viewers: next, start: wanted === !!discovering ? null : wanted }
}

// ---- pairing ----------------------------------------------------------------

// The six digits of a passkey as typed, or "" while it is not one. Spaces are left out, as the dialog
// prints codes as "482 913". BlueZ takes 0-999999 and devices show leading zeros, so six it is.
function passkey(text) {
    const digits = String(text || "").replace(/\s+/g, "")
    return /^\d{6}$/.test(digits) ? digits : ""
}

// Whether what is typed so far can still become a passkey: digits and spaces only, at most six
// digits. Anything else is marked at once rather than refused by the agent after Confirm.
function passkeyPossible(text) {
    const digits = String(text || "").replace(/\s+/g, "")
    return /^\d{0,6}$/.test(digits)
}

// ---- the pairing agent --------------------------------------------------------

// Whether scripts/bluetooth-agent.py runs: it only answers BlueZ during pairings, so it runs only
// while the adapter is on and a Bluetooth view is open, the adapter is discoverable, a pairing this
// shell started is under way or just ended (`grace`), some device is pairing, or a paired device is
// not trusted yet (BlueZ asks before each connection). A question or code on screen keeps it. Off while
// the adapter is off. `state`: { enabled, viewers, discoverable, grace, pairing, untrusted, asking }.
function agentWanted(state) {
    const s = state || {}
    if (s.asking === true) return true
    if (s.enabled !== true) return false
    return (Number(s.viewers) || 0) > 0 || s.discoverable === true || s.grace === true
        || s.pairing === true || s.untrusted === true
}

// The agent's process has stopped. A stop the shell asked for (`asked`, or `wanted` false) or during a
// pause is no failure → null - unless it is wanted again by now, when it restarts at once (retryIn 0;
// Quickshell ignores a start while the old run is exiting). Any other stop is a failure, counted, with
// a backoff from 5 s doubling → { failures, retryIn }, retryIn -1 after five (the agent stays off).
function agentStopped(failures, wanted, paused, asked) {
    const count = Math.max(0, Math.floor(Number(failures) || 0))
    if (paused === true) return null
    if (asked === true) return wanted === true ? { failures: count, retryIn: 0 } : null
    if (wanted !== true) return null
    return { failures: count + 1, retryIn: agentGaveUp(count + 1) ? -1 : 5000 * Math.pow(2, count) }
}

// Whether the agent has failed too often to be started again by itself (agentStopped): a view then
// stops saying the pairing service is starting.
function agentGaveUp(failures) {
    return (Number(failures) || 0) > 5
}

// ---- the agent's questions ----------------------------------------------------

// What follows a line of the agent (scripts/bluetooth-agent.py) for the request on screen, the ones
// waiting behind it and a code shown to be typed. `state`: { request, queue, displayCode }; `states`
// the devices' pairing states (displayFor). → { request, queue, displayCode, open, close }: `open` to
// show the dialog, `close` once nothing is left to show. A request comes on screen or waits its turn;
// a code is shown beside it. A Cancel without an id (BlueZ's Agent1.Cancel) ends everything, the code
// too; one with an id (a request's timeout) ends that request alone and leaves a code that belongs to
// another pairing.
function agentLine(state, message, states) {
    const s = state || {}
    const m = message || {}
    const step = { request: s.request || null, queue: Array.isArray(s.queue) ? s.queue : [],
                   displayCode: s.displayCode || null, open: false, close: false }
    if (m.kind === "display") {
        step.displayCode = displayFor(m, states)
        step.open = step.request === null
        return step
    }
    const hasId = m.id !== undefined && m.id !== null
    if (m.kind === "cancel") {
        if (!hasId) return nextRequest({ queue: [], displayCode: null })
        if (step.request && step.request.id === m.id) return nextRequest(step)
        step.queue = step.queue.filter(item => item.id !== m.id)
        return step
    }
    if (!hasId) return step
    if (step.request) step.queue = step.queue.concat([m])
    else {
        step.request = m
        step.open = true
    }
    return step
}

// The request on screen is done (answered, cancelled, its agent gone): the next one waiting comes on
// screen, else the dialog closes unless a code is still shown. `state`: { queue, displayCode }.
// → as agentLine.
function nextRequest(state) {
    const s = state || {}
    const queue = Array.isArray(s.queue) ? s.queue : []
    const displayCode = s.displayCode || null
    if (queue.length)
        return { request: queue[0], queue: queue.slice(1), displayCode: displayCode, open: true, close: false }
    return { request: null, queue: [], displayCode: displayCode, open: false, close: displayCode === null }
}

// ---- after a pairing ------------------------------------------------------------

// A device's address from its BlueZ object path (…/dev_00_11_22_33_44_55),
// or "".
function addressFromPath(path) {
    const match = /dev_([0-9A-Fa-f]{2}(?:_[0-9A-Fa-f]{2}){5})$/.exec(String(path || ""))
    return match ? match[1].replace(/_/g, ":").toUpperCase() : ""
}

// The state of the device a path or address names, among `states`
// ([{ address, path, paired, pairing, connected, trusted }]), or null.
function stateFor(states, path, address) {
    const list = Array.isArray(states) ? states : []
    const wanted = String(address || addressFromPath(path)).toUpperCase()
    return list.find(item => item && ((path && item.path === path)
        || (wanted.length && String(item.address || "").toUpperCase() === wanted))) || null
}

// A pairing this shell starts (toggleConnection): remembered by address until
// it is over. → the new map ({ address: { seen } }, `seen` once the device
// reported `pairing`).
function startPairing(started, address) {
    const next = Object.assign({}, started || {})
    const key = String(address || "").toUpperCase()
    if (key.length) next[key] = { seen: false }
    return next
}

// What follows a pairing this shell started, once the device's state says so. BlueZ never trusts a
// device itself and Just Works pairings ask the agent nothing, so a device that has paired is trusted
// and connected here (`trust`, by address; as bluedevil and GNOME do). One seen pairing that stopped
// without a bond failed and is forgotten; one not started or not listed waits (`grace` ends the wait).
// → { trust: [address], started }.
function afterPairing(started, states, grace) {
    const trust = []
    const next = {}
    for (const address of Object.keys(started || {})) {
        const entry = started[address] || {}
        const state = stateFor(states, "", address)
        if (state && state.paired) { trust.push(address); continue }
        if (state && state.pairing) { next[address] = { seen: true }; continue }
        if (entry.seen || grace === false) continue
        next[address] = { seen: entry.seen === true }
    }
    return { trust: trust, started: next }
}

// A code shown for a device to type (the agent's "display" line): BlueZ sends no Cancel once that
// pairing is done, so it is tied to the device the line names, as it was when the code came (`paired`,
// `pairing`). → { name, passkey, device, address, paired, pairing }.
function displayFor(message, states) {
    const m = message || {}
    const state = stateFor(states, m.device || "", "")
    return {
        name: m.name || "", passkey: String(m.passkey || ""), device: m.device || "",
        address: state ? String(state.address || "") : addressFromPath(m.device),
        paired: !!(state && state.paired), pairing: !!(state && state.pairing)
    }
}

// Whether the shown code is done with: its device has paired since, or a pairing under way stopped
// (a wrong code). A code without a device waits for the user. → { done, display } with `pairing` updated.
function displayStep(display, states) {
    if (!display || !display.device) return { done: false, display: display || null }
    const state = stateFor(states, display.device, display.address)
    if (!state) return { done: false, display: display }
    if (state.paired && !display.paired) return { done: true, display: null }
    if (display.pairing && !state.pairing && !state.paired) return { done: true, display: null }
    if (state.pairing && !display.pairing) return { done: false, display: Object.assign({}, display, { pairing: true }) }
    return { done: false, display: display }
}

// Whether a device's battery is low, for its line: 15 %, where most
// headsets start to announce it themselves. Unit tested.
function lowBattery(percent) {
    const value = Number(percent)
    return isFinite(value) && value <= 15
}

// A device's line under its name. Settings lists every device in one list, so
// there it names the state; in a section of its own (the popup and the
// control center, whose titles say Connected, Paired or Nearby) it carries
// only what the title does not: a pairing under way and the battery's figure.
// `device` is { pairing, connected, paired, bonded, batteryAvailable, battery 0..1 }.
// Unit tested.
function deviceStatus(device, inSection) {
    if (!device) return ""
    if (device.pairing) return "Pairing …"
    const percent = device.batteryAvailable ? Math.round(device.battery * 100) : -1
    if (inSection === true) return device.connected && percent >= 0 ? percent + "%" : ""
    // A low one says so in words: the line is the same ink either way.
    const battery = percent < 0 ? "" : lowBattery(percent) ? " · Battery low, " + percent + "%" : " · " + percent + "%"
    if (device.connected) return "Connected" + battery
    if (device.paired || device.bonded) return "Paired"
    return "Nearby"
}
