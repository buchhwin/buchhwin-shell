import QtQuick

// Tells a pointer that moved from one that rests while the list moves under
// it. Qt delivers hover again on every frame something moves under a resting
// pointer (pitfall 97): a row that glides in (Entrance), is scrolled under it
// or is made for a new query is "entered" and "moved" too, at the same place
// on the screen. A list whose pointer moves its selection asks `moved(item,
// x, y)` with the event's position in `item`, and selects only on true: the
// pointer stands elsewhere on the screen than at the last event this saw.
//
// One for a whole list (or a menu's lists), so a row made under the pointer
// compares with the event before it, from another row. The first event after
// `reset()` (the list opened) only takes the place: the pointer may rest
// where the rows come in.
//
// Nothing runs at rest: it is asked only while the pointer is on a row.
QtObject {
    property bool known: false
    property real lastX: 0
    property real lastY: 0

    function reset() { known = false }
    function moved(item, x, y) {
        const at = item.mapToItem(null, x, y)
        // Not exactly equal: a row's own place is fractional while it glides,
        // and the way back to the scene can round in the last digits.
        const real = known && (Math.abs(at.x - lastX) > 0.01 || Math.abs(at.y - lastY) > 0.01)
        known = true
        lastX = at.x
        lastY = at.y
        return real
    }
}
