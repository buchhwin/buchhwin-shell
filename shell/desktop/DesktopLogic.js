.pragma library

// Which desktop placements get a window of their own and which are drawn into
// the wallpaper's surface (WidgetRegistry `live`). Pure, so a test can hold it.

// The widget types a placement shows: its own, or its group members'.
function placementTypes(item, members) {
    if (!item) return []
    if (item.members !== undefined) return (members || []).map(entry => entry.type)
    return [item.type]
}

// The ids of `ids` whose placement wants its own window (`own` true) or not
// (`own` false). `typesOf(id)` lists a placement's types, `ownSurface(types)`
// is WidgetRegistry's answer for them. An id that has no types any more (a
// group emptied a moment before it goes) stays in the wallpaper's surface,
// where it costs nothing while it shows nothing.
function placementsFor(ids, own, typesOf, ownSurface) {
    return ids.filter(id => ownSurface(typesOf(id)) === own)
}
