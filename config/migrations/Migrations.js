.pragma library

// Reading layout.json. migrate() never throws; callers must not write when
// `readOnly` is set (unknown future version or unreadable file).
var CURRENT_VERSION = 5

function emptyConfig() {
    return { configVersion: CURRENT_VERSION, activeProfile: "default",
             profiles: { "default": { label: "Default" } } }
}

// `blank`: there is no layout of the user's to read - an empty file, or one
// older than v5 (the steps from v1 to v4 went in round 28, when every
// machine had been on v5 for weeks) - so a first start may take the shipped
// Default. An older file is `changed`: LayoutService keeps a copy of it
// (layout.v<N>.backup.json) before the defaults are written over it.
function migrate(input) {
    let parsed = input
    if (typeof input === "string") {
        if (!input.trim().length)
            return { ok: true, readOnly: false, changed: false, blank: true, from: 0, to: CURRENT_VERSION, config: emptyConfig() }
        try {
            parsed = JSON.parse(input)
        } catch (error) {
            return { ok: false, readOnly: true, changed: false, from: -1, to: CURRENT_VERSION,
                     config: emptyConfig(), error: "invalid JSON: " + error }
        }
    }
    if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed))
        return { ok: false, readOnly: true, changed: false, from: -1, to: CURRENT_VERSION,
                 config: emptyConfig(), error: "layout is not an object" }

    const from = typeof parsed.configVersion === "number" ? parsed.configVersion : 1
    if (from > CURRENT_VERSION)
        return { ok: false, readOnly: true, changed: false, from: from, to: CURRENT_VERSION,
                 config: emptyConfig(), error: "layout version " + from + " is newer than this shell" }
    if (from < CURRENT_VERSION)
        return { ok: true, readOnly: false, changed: true, blank: true, from: from, to: CURRENT_VERSION, config: emptyConfig() }
    return { ok: true, readOnly: false, changed: false, blank: false, from: from, to: CURRENT_VERSION, config: parsed }
}
