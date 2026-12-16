.pragma library

// The open notch's checklist (shell/notch/NotchPageNotes.qml, round 26): a
// few things to do, each ticked off or taken away, kept in one small JSON
// file in the state directory (checklist.json, the user's alone, 0600).
// Pure functions, unit tested in ChecklistTest.qml.
//
// As many as the page has rows for, never more: the page does not scroll,
// so a sixth item would have nowhere to stand. The file is a list of
// { text, done }; anything else in it - a broken file, a string where a list
// belongs, an item without text - is read as nothing, never as an error.

var MAX_ITEMS = 5
// An item is a line, not a note: what is past this is cut.
var MAX_TEXT = 200

// One item as the file and the page keep it, or null for nothing.
function item(value) {
    if (value === null || typeof value !== "object") return null
    const text = String(value.text === undefined || value.text === null ? "" : value.text)
        .replace(/\s+/g, " ").trim().slice(0, MAX_TEXT)
    return text.length ? { text: text, done: value.done === true } : null
}

// The file's text -> the list: the first MAX_ITEMS good items.
function parse(text) {
    let value = null
    try {
        value = JSON.parse(String(text === undefined || text === null ? "" : text))
    } catch (error) {
        return []
    }
    if (!Array.isArray(value)) return []
    return value.map(item).filter(entry => entry !== null).slice(0, MAX_ITEMS)
}

// The list -> the file's text, a newline at its end like any text file.
function serialize(items) {
    const list = Array.isArray(items) ? items.map(item).filter(entry => entry !== null) : []
    return JSON.stringify(list) + "\n"
}

// Whether one more fits.
function hasRoom(items) {
    return !Array.isArray(items) || items.length < MAX_ITEMS
}

// The list with `text` added at its end, or null: nothing typed, or no room.
function added(items, text) {
    const list = Array.isArray(items) ? items : []
    const entry = item({ text: text })
    if (entry === null || !hasRoom(list)) return null
    return list.concat([entry])
}

// The list with item `index` ticked off or on again; the same list for an
// index it has not.
function toggled(items, index) {
    const list = Array.isArray(items) ? items : []
    if (index < 0 || index >= list.length) return list
    return list.map((entry, at) => at === index ? { text: entry.text, done: !entry.done } : entry)
}

// The list without item `index`.
function removed(items, index) {
    const list = Array.isArray(items) ? items : []
    return list.filter((entry, at) => at !== index)
}
