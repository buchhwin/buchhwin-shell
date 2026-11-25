.pragma library

// The interface font as Typography draws it (appearance.fontFamily, round 24).
//
// A family named after one of its weights - "Inter Medium", which Settings
// lists because fontconfig names the static Inter's Medium face that way too -
// pins every text to that one face: under it a semibold label drew Medium and
// a bold one Medium made bold by the renderer (rendered both ways, 25.11.). Such a
// name is drawn as its own family ("Inter") with that weight as the base:
// regular text takes it, under a heavier base the lighter weights rise to it
// too (the look the name chose), the heavier ones are the family's real
// faces (weight()).
//
// A family this system does not have falls back to Inter, then to Inter
// Variable - never to whatever fontconfig picks (Noto Sans here), which is
// what Qt draws for an unknown name. The weight a name carries still holds
// there: "Inter Medium" on a system with only Inter Variable is Inter Variable
// at 500.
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

// families: the names the system has, as an object used as a set
// ({ "Inter": true, ... }; Qt.fontFamilies(), read once). Returns
// { family, weight }: the family to set and the weight every lighter one
// rises to.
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
    // A name the system has without a family of the name's first words
    // ("Inter Medium" with no "Inter" beside it): as it is, its face is the
    // weight already.
    if (has(wanted))
        return { family: wanted, weight: REGULAR }
    for (const fallback of FALLBACKS) {
        if (has(fallback))
            return { family: fallback, weight: weight }
    }
    // Nothing known: Qt's own fallback, as before.
    return { family: wanted.length ? wanted : FALLBACKS[0], weight: weight }
}

function familySet(list) {
    const set = {}
    for (const family of list || [])
        set[family] = true
    return set
}

// A weight as drawn under a base: regular text takes the base; under a
// heavier base nothing is lighter than it either. A plain family (base 400)
// keeps every weight its own.
function weight(wanted, base) {
    const floor = base || REGULAR
    if (wanted === REGULAR)
        return floor
    return floor > REGULAR ? Math.max(wanted, floor) : wanted
}
