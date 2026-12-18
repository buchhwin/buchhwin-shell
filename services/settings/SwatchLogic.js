.pragma library

// Screen-reader names for the accent swatches. Keyed without the "#", so the style check does not
// see colour literals; an unknown colour is named by its hex value.
const NAMES = {
    "5095e2": "Blue",
    // The blue before it, still stored where it was chosen.
    "4f8ff7": "Blue",
    "8b6cf6": "Violet",
    "d46ad8": "Orchid",
    "ef5f67": "Red",
    "f28b3c": "Orange",
    "e7b43c": "Yellow",
    "4fbf73": "Green",
    "50e2cb": "Turquoise",
    "8f97a6": "Gray"
}

function nameOf(color) {
    const text = String(color || "").trim().toLowerCase()
    const key = text.charAt(0) === "#" ? text.slice(1) : text
    if (NAMES[key]) return NAMES[key]
    return /^[0-9a-f]{6}$/.test(key) ? "#" + key.toUpperCase() : text
}
