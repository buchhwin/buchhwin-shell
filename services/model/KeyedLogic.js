.pragma library

// Quickshell's ScriptModel with `objectProp` matches rows by key only until it meets a known key with
// a new object; from there it hands rows on by position, so a list built anew on every change gives rows
// their neighbours' data when an entry goes from the middle. Handed the previous objects wherever nothing
// changed, the model matches by identity, which it gets right.
// keep(previous, next, key[, children]): `next`, with every entry whose `key` is in `previous` and whose
// content did not change replaced by the previous object. `children` names arrays inside an entry to keep
// the same way, with their own key ({ windows: "address" }).
function keep(previous, next, key, children) {
    const before = {}
    for (const entry of previous || [])
        if (entry !== null && typeof entry === "object" && entry[key] !== undefined)
            before[String(entry[key])] = entry
    return (next || []).map(entry => {
        if (entry === null || typeof entry !== "object" || entry[key] === undefined) return entry
        const old = before[String(entry[key])]
        if (!old) return entry
        let candidate = entry
        if (children) {
            candidate = Object.assign({}, entry)
            for (const name of Object.keys(children))
                if (Array.isArray(entry[name]))
                    candidate[name] = keep(old[name], entry[name], children[name])
        }
        return JSON.stringify(old) === JSON.stringify(candidate) ? old : candidate
    })
}

// keepList(previous, next, key[, children]): keep(), and `previous` itself when not one entry changed,
// so a binding returning it notifies nobody.
function keepList(previous, next, key, children) {
    const list = keep(previous, next, key, children)
    const before = previous || []
    if (list.length !== before.length) return list
    for (let index = 0; index < list.length; ++index)
        if (list[index] !== before[index]) return list
    return before
}
