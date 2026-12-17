.pragma library

// Resolves the interface font (appearance.fontFamily). A name with a weight
// ("Inter Medium") would pin every text to one face, so it becomes its family
// with that weight as the base, and bold stays a real face. A missing family
// falls back to Inter, then Inter Variable, never to fontconfig's pick.
var FALLBACKS = ["Inter", "Inter Variable"]

var WEIGHTS = {
    "Thin": 100, "Hairline": 100,
    "ExtraLight": 200, "UltraLight": 200, "Extra Light": 200,
    "Light": 300,
    "Regular": 400, "Normal": 400, "Book": 400,
    "Medium": 500,
    "SemiBold": 600, "DemiBold": 600, "Semi Bold": 600,
    "Bold": 700,
    "ExtraBold": 800, "UltraBold": 800, "Extra Bold": 800,
    "Black": 900, "Heavy": 900
}

var REGULAR = 400

// families: the installed names as a set (familySet). Returns { family, weight },
// the weight being the base every lighter one rises to.
function resolve(name, families) {
    const has = family => !!family && families[family] === true
    const wanted = String(name || "").trim()
    let base = wanted
    let weight = REGULAR
    const styled = /^(.*\S)\s+(Thin|Hairline|Extra ?Light|UltraLight|Light|Regular|Normal|Book|Medium|Semi ?Bold|DemiBold|Bold|Extra ?Bold|UltraBold|Black|Heavy)$/.exec(wanted)
    if (styled) {
        base = styled[1]
        weight = WEIGHTS[styled[2]]
    }
    if (styled && has(base))
        return { family: base, weight: weight }
    // A styled name without its base family installed: its face already is the weight.
    if (has(wanted))
        return { family: wanted, weight: REGULAR }
    for (const fallback of FALLBACKS) {
        if (has(fallback))
            return { family: fallback, weight: weight }
    }
    // Nothing known: leave it to Qt's own fallback.
    return { family: wanted.length ? wanted : FALLBACKS[0], weight: weight }
}

function familySet(list) {
    const set = {}
    for (const family of list || [])
        set[family] = true
    return set
}

// A weight as drawn under a base: regular takes the base, and nothing is lighter than a heavier base.
function weight(wanted, base) {
    const floor = base || REGULAR
    if (wanted === REGULAR)
        return floor
    return floor > REGULAR ? Math.max(wanted, floor) : wanted
}
