.pragma library

// When Settings may let a closed page go to free its items: not while a field holds an unsaved
// draft, which a reload would lose; searches and test lines do not count.

// The first look, and then how often to look again while a draft holds the page.
var CHECK_MS = 60000
// Half an hour is long enough to come back to an unfinished form.
var CAP_MS = 30 * 60000

// Typed into since its last Return, not empty, differing from the stored value, and not `scratch`
// (a search or a test line).
function holdsDraft(field) {
    if (!field || field.edited !== true || field.scratch === true) return false
    var text = String(field.text === undefined || field.text === null ? "" : field.text)
    if (!text.trim().length) return false
    if (field.storedText !== undefined && text === String(field.storedText)) return false
    return true
}

// Never while a display change waits for its answer.
function releaseNow(closedMs, confirming, drafts) {
    if (confirming) return false
    return !drafts || closedMs >= CAP_MS
}

// An emptied field is restored, not stored as nothing: Escape or select-all-and-delete is no
// "store nothing".
function leaveAction(text, storedText) {
    var value = String(text === undefined || text === null ? "" : text)
    if (!value.length) return "restore"
    return value === String(storedText === undefined || storedText === null ? "" : storedText) ? "none" : "commit"
}
