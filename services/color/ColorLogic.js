.pragma library

// The colour picker's own pure parts: what counts as a colour, and the
// history, which is a comma-string because SettingsService cannot hold a list
// (`sanitizedNode` rebuilds every object with `Object.keys`, so an array
// becomes {"0": ...} on the next write of any setting).

// How many picks are kept. Long enough to find the one from a minute ago,
// short enough that the row does not become a wall.
var HISTORY_MAX = 12

var PATTERN = /^#[0-9a-f]{6}$/

function isColour(value) {
    return PATTERN.test(String(value || "").trim().toLowerCase())
}

function normalize(value) {
    const text = String(value || "").trim().toLowerCase()
    return isColour(text) ? text : ""
}

// Stored newest first, so the row reads left to right in the order they were
// taken.
function parseHistory(text) {
    const seen = {}
    return String(text || "").split(",")
        .map(normalize)
        .filter(colour => colour.length > 0 && !seen[colour] && (seen[colour] = true))
        .slice(0, HISTORY_MAX)
}

// A colour that is already in the list moves to the front rather than being
// added twice: picking the same blue again is not a second blue.
function addToHistory(history, colour) {
    const added = normalize(colour)
    if (!added.length) return (history || []).join(",")
    return [added].concat((history || []).filter(entry => entry !== added))
        .slice(0, HISTORY_MAX).join(",")
}
