import QtQuick

// Tells a moving pointer from a resting one with a list moving under it: Qt re-delivers hover
// whenever something moves under a still pointer. One per list, so a row made under the pointer
// compares with the last event from another row; the first event after `reset()` only takes the place.
QtObject {
    property bool known: false
    property real lastX: 0
    property real lastY: 0

    function reset() { known = false }
    function moved(item, x, y) {
        const at = item.mapToItem(null, x, y)
        // Not exact equality: a gliding row's place is fractional, and mapping back can round.
        const real = known && (Math.abs(at.x - lastX) > 0.01 || Math.abs(at.y - lastY) > 0.01)
        known = true
        lastX = at.x
        lastY = at.y
        return real
    }
}
