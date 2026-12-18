.pragma library

// Who keeps the Wi-Fi scan running, and what nmcli's answers say. Every network view says when it
// arrives (true) and leaves (false), in pairs; counted rather than switched, so the last view out
// does not stop a scan another view still needs (as BluetoothLogic.discoveryStep).
function scanViewers(viewers, value) {
    const count = Math.max(0, Math.round(Number(viewers)) || 0)
    return value ? count + 1 : Math.max(0, count - 1)
}

// ---- nmcli's answers --------------------------------------------------------

// One line of `nmcli -t` as its fields: ':' separates them, and a ':' or '\'
// inside a value comes escaped ('\:', '\\').
function splitTerse(line) {
    const text = String(line || "")
    const fields = []
    let field = ""
    for (let i = 0; i < text.length; ++i) {
        const ch = text[i]
        if (ch === "\\" && i + 1 < text.length) { field += text[++i]; continue }
        if (ch === ":") { fields.push(field); field = ""; continue }
        field += ch
    }
    fields.push(field)
    return fields
}

// `nmcli -t -f NAME,UUID,TYPE,DEVICE,ACTIVE,STATE connection show` →
// { connections: [{ name, uuid, type, device, active, activating }], wired, device }:
// `wired` while an ethernet connection is up, `device` the first Wi-Fi or
// ethernet device in use (for its address). ACTIVE says yes for a connection
// still on its way up or down too (a tunnel waiting for its gateway or a
// secret), so STATE activating is `activating` and neither it nor deactivating
// is `active`; any other STATE, or none, leaves ACTIVE as it is.
function parseConnections(text) {
    const connections = []
    let wired = false
    let device = ""
    for (const line of String(text || "").split("\n")) {
        if (!line.length) continue
        const [name, uuid, type, dev, active, state] = splitTerse(line)
        const shortType = String(type || "").replace("802-11-wireless", "wifi").replace("802-3-ethernet", "ethernet")
        const listed = active === "yes"
        const isActive = listed && state !== "activating" && state !== "deactivating"
        connections.push({ name: name || "", uuid: uuid || "", type: shortType, device: dev || "", active: isActive,
                           activating: listed && state === "activating" })
        if (isActive && shortType === "ethernet") wired = true
        if (isActive && (shortType === "wifi" || shortType === "ethernet") && !device.length) device = dev || ""
    }
    return { connections: connections, wired: wired, device: device }
}

// Whether a line of `nmcli monitor` is news. Its first line, "NetworkManager is running", is the state
// at its start, not a change; later banners (stopped, or back) are news.
function monitorNews(line, first) {
    return !(first === true && /^NetworkManager is (running|stopped)/.test(String(line || "")))
}
