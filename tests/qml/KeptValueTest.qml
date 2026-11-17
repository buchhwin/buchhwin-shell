import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/calendar/CalendarLogic.js" as Calendar

// What CalendarService.hiddenIds relies on: a `var` binding that hands back
// the very object it returned before is not announced as a change, so its
// dependants do not run again. It is re-read on every settings write,
// whatever its key; an equal result keeps the previous object (held outside
// the binding's dependencies), a different one replaces it. The service
// itself is not made here: it pulls in AppearanceService, which talks to the
// compositor the test runs under.
ShellRoot {
    id: root
    // A stand-in for SettingsService.data: replaced whole on every write.
    property var data: ({ hidden: "3,1" })
    function value(path) { return path === "calendar.hiddenCalendars" ? data.hidden : undefined }

    property var lastHiddenIds: ({ list: [] })
    readonly property var hiddenIds: {
        const next = Calendar.parseIdList(root.value("calendar.hiddenCalendars"))
        if (JSON.stringify(next) === JSON.stringify(lastHiddenIds.list)) return lastHiddenIds.list
        lastHiddenIds.list = next
        return next
    }
    property int hiddenChanges: 0
    onHiddenIdsChanged: hiddenChanges += 1

    function write(change) { data = Object.assign({}, data, change) }

    Component.onCompleted: {
        const hidden = hiddenIds
        hiddenChanges = 0
        write({ unrelated: true })
        T.eq(hiddenChanges, 0, "a write of another key announces nothing")
        T.ok(hiddenIds === hidden, "and the list is the previous object")
        write({ hidden: " 3, 1,x" })
        T.eq(hiddenChanges, 0, "the same calendars written differently are no change")
        write({ hidden: "3,1,7" })
        T.eq([hiddenChanges, hiddenIds], [1, [3, 1, 7]], "another calendar hidden is one")
        write({ hidden: "3,1,7" })
        T.eq(hiddenChanges, 1, "and written again with the same value, none")
        T.finish("KeptValue")
    }
}
