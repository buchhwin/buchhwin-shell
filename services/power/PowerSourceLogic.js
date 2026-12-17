.pragma library

// Separate power settings for "On battery" and "Plugged in" (Settings >
// Power): which set applies and the power profile to apply when the source
// changes. Unit tested.

var SOURCES = ["battery", "ac"]
var PROFILES = ["keep", "powerSaver", "balanced", "performance"]

// Battery settings apply only while a laptop battery powers the machine;
// desktops and plugged-in laptops use the "ac" set.
function source(hasBattery, onBattery) {
    return hasBattery && onBattery ? "battery" : "ac"
}

// Profile to apply: when the power source changes, and when the *choice* for the current source
// changes. The first source seen after a *restart* of the shell is only remembered, so a reload keeps a
// profile set by hand; the first start of a login applies it, as power-profiles-daemon comes back with
// the profile it last had.
// state: { source, choice } (source "" before UPower is ready)
// input: { ready, source, choice, login } where choice is one of PROFILES and login is true for the
// shell's first start in the login
// Returns { state, profile } with profile "" when nothing should change.
function profileChange(state, input) {
    const last = state && typeof state.source === "string" ? state.source : ""
    const lastChoice = state && typeof state.choice === "string" ? state.choice : ""
    if (!input || !input.ready || SOURCES.indexOf(input.source) < 0)
        return { state: { source: last, choice: lastChoice }, profile: "" }
    const next = { source: input.source, choice: typeof input.choice === "string" ? input.choice : "" }
    // "keep" is index 0 and means "do not touch the profile at all".
    const choice = PROFILES.indexOf(input.choice) > 0 ? input.choice : ""
    if (!last.length) return { state: next, profile: input.login === true ? choice : "" }
    if (last !== next.source || lastChoice !== next.choice) return { state: next, profile: choice }
    return { state: next, profile: "" }
}
