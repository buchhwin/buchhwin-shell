.pragma library

// The installed icon themes for Settings > Theme > Icons (scripts/icon-themes.py),
// kept for the session (round 22). The page ran the script - a Python start of
// some 60 ms - on every open of Settings while Theme was the page, and Theme
// is the page Settings opens on, for a list that changes only when an icon
// theme is installed. A library script is one instance for the whole shell,
// so the list outlives the page; the page reads it again only when the Icons
// select opens.
var text = ""
var themes = []

// Takes the script's output; true when the list is a new one.
function take(output) {
    if (output === text) return false
    text = output
    try { themes = JSON.parse(output) } catch (error) { themes = [] }
    if (!Array.isArray(themes)) themes = []
    return true
}
