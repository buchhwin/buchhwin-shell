.pragma library

// Reading layout.json. migrate() never throws; callers must not write when
// `readOnly` is set (unknown future version or unreadable file).
var CURRENT_VERSION = 6

function emptyConfig() {
    return { configVersion: CURRENT_VERSION }
}

// v5 -> v6: the dashboard is the month alone (a day's events open in a pane beside it), so
// its stored cards go and the shipped one is read in their place - in a profile's copy
// too, which LayoutLogic.foldProfiles would bring back. Everything else stays.
function fromFive(config) {
    const result = Object.assign({}, config, { configVersion: 6 })
    delete result.dashboard
    if (result.profiles && typeof result.profiles === "object" && !Array.isArray(result.profiles)) {
        const profiles = {}
        for (const name of Object.keys(result.profiles)) {
            const profile = result.profiles[name]
            if (!profile || typeof profile !== "object") { profiles[name] = profile; continue }
            profiles[name] = Object.assign({}, profile)
            delete profiles[name].dashboard
        }
        result.profiles = profiles
    }
    return result
}

// Where LayoutService keeps the file it read before writing over it: named by the step, so
// a later migration never overwrites the copy an earlier one kept (layout.v5.backup.json is
// the profiles' fold at v5).
function backupName(from, to) {
    return from === to ? "layout.v" + from + ".backup.json" : "layout.v" + from + "-v" + to + ".backup.json"
}

// `blank`: there is no layout of the user's to read (an empty file, or one older
// than v5), so a first start may take the shipped setup. An older file is
// `changed`: LayoutService keeps a copy (backupName) before it is written over.
function migrate(input) {
    let parsed = input
    if (typeof input === "string") {
        if (!input.trim().length)
            return { ok: true, readOnly: false, changed: false, blank: true, from: 0, to: CURRENT_VERSION, config: emptyConfig() }
        try {
            parsed = JSON.parse(input)
        } catch (error) {
            // The parser's message alone: "SyntaxError" in the log reads as a defect of the
            // shell's own code to the tests and the smoke, not as a damaged file.
            return { ok: false, readOnly: true, changed: false, from: -1, to: CURRENT_VERSION,
                     config: emptyConfig(), error: "invalid JSON: " + (error && error.message ? error.message : error) }
        }
    }
    if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed))
        return { ok: false, readOnly: true, changed: false, from: -1, to: CURRENT_VERSION,
                 config: emptyConfig(), error: "layout is not an object" }

    const from = typeof parsed.configVersion === "number" ? parsed.configVersion : 1
    if (from > CURRENT_VERSION)
        return { ok: false, readOnly: true, changed: false, from: from, to: CURRENT_VERSION,
                 config: emptyConfig(), error: "layout version " + from + " is newer than this shell" }
    if (from === 5)
        return { ok: true, readOnly: false, changed: true, blank: false, from: from, to: CURRENT_VERSION, config: fromFive(parsed) }
    if (from < CURRENT_VERSION)
        return { ok: true, readOnly: false, changed: true, blank: true, from: from, to: CURRENT_VERSION, config: emptyConfig() }
    return { ok: true, readOnly: false, changed: false, blank: false, from: from, to: CURRENT_VERSION, config: parsed }
}
