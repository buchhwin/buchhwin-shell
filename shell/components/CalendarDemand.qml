import QtQuick
import qs.services

// Says that something on screen needs the calendar while `active`: the
// backend (Akonadi) starts on the first such need and stops a while after
// the last one (CalendarService.trackers). The clock widget's event hint asks
// with `hint` (round 23): it needs only the next start and a meeting, which
// the service reads now and then and keeps, without holding the backend
// (CalendarService.hintTrackers). Set `hint` before the demand is made.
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
