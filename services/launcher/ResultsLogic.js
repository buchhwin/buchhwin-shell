.pragma library

// The launcher's result list: the order of the apps mode, and the key each
// row is known by from one keystroke to the next.

// The apps mode mixes everything: a sum's answer, an address, the apps and a few commands. `lead` goes
// before everything (the calculator's row), `addressLeads` says whether the typed address is one beyond
// doubt. A bare host ("readme.md" is one too) comes after the best app, so Enter starts the app; with a
// scheme, a port or a path it is first. With no app to match it leads either way.
// `extras` are the few rows of the other sources (open windows, recent files): after the commands and
// before the rest of the apps, so the best app stays what Enter starts.
function appsMode(lead, address, addressLeads, apps, commands, extras) {
    const head = (lead || []).slice()
    if (address && addressLeads) head.push(address)
    const list = apps || []
    return head.concat(list.slice(0, 1), address && !addressLeads ? [address] : [],
                       commands || [], extras || [], list.slice(1))
}

// What a row is, not where it stands: an app by its id, anything else by the
// key its provider gave it (the calculator's one row, "web:open", a file by
// its path) or else by its kind and title.
function keyOf(result) {
    if (!result || typeof result !== "object") return ""
    if (result.key !== undefined && String(result.key).length) return String(result.key)
    if (result.appId !== undefined && String(result.appId).length) return "app:" + result.appId
    return String(result.kind || "") + ":" + String(result.title || "")
}

// → { keys, byKey }. The launcher's list runs on the keys: plain strings, which Quickshell's
// ScriptModel compares by value, so a row still there after a keystroke is kept and shows the new result
// in place instead of being rebuilt. A key that comes twice gets a count after it.
function keyed(results) {
    const keys = []
    const byKey = {}
    const seen = {}
    for (const result of results || []) {
        const base = keyOf(result)
        const count = seen[base] || 0
        seen[base] = count + 1
        const key = count ? base + "#" + count : base
        keys.push(key)
        byKey[key] = result
    }
    return { keys: keys, byKey: byKey }
}
