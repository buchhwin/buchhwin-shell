import QtQuick
import qs.services

// Keeps the calendar backend (Akonadi) running while `active`. With `hint` it asks only for the next
// start and meeting, which the service caches without holding the backend; set it before `active`.
QtObject {
    id: demand
    property bool active: true
    property bool hint: false
    property bool counted: false
    property bool countedHint: false
    function sync() {
        if (active && !counted) {
            countedHint = hint
            if (countedHint) CalendarService.trackHint()
            else CalendarService.track()
            counted = true
        } else if (!active && counted) {
            letGo()
        }
    }
    function letGo() {
        if (countedHint) CalendarService.untrackHint()
        else CalendarService.untrack()
        counted = false
    }
    onActiveChanged: sync()
    Component.onCompleted: sync()
    Component.onDestruction: if (counted) letGo()
}
