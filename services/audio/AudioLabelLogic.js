.pragma library

// A device's name the way a row has room for it. PipeWire names an ALSA device "<card> <port>", and a
// row elides at the right, cutting off the part that tells two devices apart: the title is the port,
// the card the line under it.

function words(text) {
    return String(text || "").trim().split(/\s+/).filter(word => word.length > 0)
}

// How many leading words two word lists share.
function sharedWords(first, second) {
    let count = 0
    while (count < first.length && count < second.length && first[count] === second[count]) count += 1
    return count
}

// → { title, subtitle } for `label` (the node's description). `port` is the
// node's `device.profile.description` when PipeWire gave one (it does once
// the node is bound): the label ends with it, and the rest is the card. For
// a node without one, the words it shares with another device of the same
// list (`others`, their labels) are the card. A label that is all card, or
// one that shares nothing, stays whole.
function split(label, port, others) {
    const full = words(label).join(" ")
    const tail = words(port).join(" ")
    if (tail.length && full.length > tail.length + 1 && full.endsWith(" " + tail))
        return { title: tail, subtitle: full.slice(0, full.length - tail.length - 1) }
    const own = words(full)
    let shared = 0
    for (const other of Array.prototype.slice.call(others || []))
        shared = Math.max(shared, sharedWords(own, words(other)))
    if (shared > 0 && shared < own.length)
        return { title: own.slice(shared).join(" "), subtitle: own.slice(0, shared).join(" ") }
    return { title: full, subtitle: "" }
}

// The device on a line of its own, the volume popup's header: the label without a trailing
// profile that names no device ("Analog Stereo", "Mono", "Surround 5.1"), which PipeWire
// appends to a USB headset's or a card's name; a port that does name one ("Speaker",
// "Headphones", "Digital Stereo (HDMI)") stays, and so does a label that is only the profile.
const GENERIC_PROFILE = /^(?:(?:analog|digital|pro)\s+)?(?:stereo|mono|surround(?:\s+\d+(?:\.\d+)?)?|multichannel)(?:\s+(?:input|output|duplex))?$/i
function withoutProfile(label, port) {
    const full = words(label).join(" ")
    const tail = words(port).join(" ")
    if (!tail.length || !GENERIC_PROFILE.test(tail)) return full
    if (full.length > tail.length + 1 && full.endsWith(" " + tail)) return full.slice(0, full.length - tail.length - 1)
    return full
}

// The audio widget's app rows: one per app, by its name, in the order the apps first appear.
// Citrix opens several streams under one name (HdxRtcEngine three times), and three equal
// rows said nothing the one did not. `labels` holds each stream's app name; each group keeps
// the indices of its streams, the key being the name, so a row keeps its identity while the
// streams under it come and go.
function groupByName(labels) {
    const groups = []
    const byKey = {}
    for (let index = 0; index < labels.length; index += 1) {
        const key = String(labels[index] || "")
        if (!(key in byKey)) {
            byKey[key] = groups.length
            groups.push({ key: key, indices: [] })
        }
        groups[byKey[key]].indices.push(index)
    }
    return groups
}

// The icon names to try for an app's stream, best first: the one the app names, then its
// program and its name as icon names (Spotify names none, but the theme has "spotify").
// Citrix plays a session's sound through HdxRtcEngine (and wfica), which no theme knows:
// those try Citrix's own icon.
function iconCandidates(props) {
    const names = []
    const add = name => { const text = String(name || ""); if (text.length && names.indexOf(text) < 0) names.push(text) }
    add(props["application.icon-name"])
    const binary = String(props["application.process.binary"] || "")
    add(binary)
    add(binary.toLowerCase())
    add(String(props["application.name"] || "").toLowerCase())
    if (isCitrix(props)) add("Citrix-Receiver")
    return names
}

// Citrix plays a session's sound through HdxRtcEngine (and wfica).
function isCitrix(props) {
    return /^(hdx|wfica)/i.test(String(props["application.process.binary"] || ""))
}
