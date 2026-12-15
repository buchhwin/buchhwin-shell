import Quickshell
import QtQuick
import org.kde.plasma.workspace.calendar as PlasmaCalendar
import org.kde.kitemmodels
// This import is where the shell log's "QSettings::value: Empty key passed"
// comes from: akonadi_quick_plugin links KPim6AkonadiWidgets, which links
// KF6XmlGui, and XmlGui's language-override routine
// (KDEPrivate::initializeLanguages, klanguageoverridesrc) runs as the library
// is loaded and asks QSettings for an empty key. A bare ShellRoot with only
// this import prints it (probed 16./17.10., kxmlgui 6.31); nothing of ours
// uses QSettings. Harmless, and not ours to silence.
import org.kde.akonadi as Akonadi
import qs.services
import "CalendarLogic.js" as Logic

// The KDE side of CalendarService: Plasma's calendar with its "pimevents"
// plugin, the PIM calendar list and Akonadi's writable collections. A file of
// its own, loaded by its path (CalendarService's `backend`) the first time an
// events view wants it, so the four KDE modules are compiled only then: as
// imports of the service they were compiled at every start, and a system
// without one of them (Fedora's plasma-workspace, which nothing else there
// pulls in) lost the whole shell over its calendar. Here a missing module
// costs the calendar alone (CalendarService.backendBroken).
Scope {
    id: scope
    property alias todayCalendar: todayCalendar
    property alias viewCalendar: viewCalendar
    property var rows: []
    property var writableIds: []

    function eventsOn(calendar, date) {
        return Logic.fromEventData(calendar.daysModel.eventsForDate(Logic.startOfDay(date)))
    }

    function update() {
        todayCalendar.daysModel.update()
        viewCalendar.daysModel.update()
    }

    // Today's lists anew, once per day: from the day clock (with the
    // time of its own tick) and from a jump of the wall clock (now),
    // whichever notices the new day first.
    property string shownDay: Logic.dayKey(new Date())
    function newDay(at) {
        if (!Logic.dayChanged(shownDay, at)) return
        shownDay = Logic.dayKey(at)
        CalendarService.revision++
        todayCalendar.today = at
        todayCalendar.resetToToday()
        viewCalendar.today = at
    }

    Component.onCompleted: CalendarService.checkWriter()

    function readRows() {
        const result = []
        for (let i = 0; i < rowObjects.count; ++i) {
            const row = rowObjects.objectAt(i)
            if (row) result.push({ id: row.collectionId, name: row.name, icon: row.iconName,
                                   level: row.kDescendantLevel, selectable: row.isEnabled })
        }
        rows = result
    }

    // Every selectable calendar is shown unless hidden in the settings.
    function applySelection() {
        let changed = false
        for (let i = 0; i < rowObjects.count; ++i) {
            const row = rowObjects.objectAt(i)
            if (!row || !row.isEnabled) continue
            const wanted = CalendarService.hiddenIds.indexOf(row.collectionId) < 0
            if (row.isChecked !== wanted) {
                if (pimCalendars) pimCalendars.setChecked(row.collectionId, wanted)
                changed = true
            }
        }
        if (changed && pimCalendars) pimCalendars.saveConfig()
    }

    PlasmaCalendar.EventPluginsManager {
        id: plugins
        enabledPlugins: ["pimevents"]
    }

    SystemClock {
        id: dayClock
        precision: SystemClock.Hours
        enabled: WallClock.ticking
        readonly property string day: Logic.dayKey(date)
        onDayChanged: scope.newDay(date)
    }

    PlasmaCalendar.Calendar {
        id: todayCalendar
        today: new Date()
        displayedDate: new Date()
        days: 7
        weeks: 6
        firstDayOfWeek: 1
        Component.onCompleted: daysModel.setPluginsManager(plugins)
    }

    PlasmaCalendar.Calendar {
        id: viewCalendar
        today: new Date()
        displayedDate: new Date(CalendarService.viewYear, CalendarService.viewMonth, 1)
        days: 7
        weeks: 6
        firstDayOfWeek: 1
        Component.onCompleted: daysModel.setPluginsManager(plugins)
    }

    Connections {
        target: todayCalendar.daysModel
        function onAgendaUpdated(updatedDate) { revisionTimer.restart() }
    }
    Connections {
        target: viewCalendar.daysModel
        function onAgendaUpdated(updatedDate) { revisionTimer.restart() }
    }
    Timer {
        id: revisionTimer
        interval: 50
        onTriggered: CalendarService.revision++
    }

    // The PIM calendar list. kdepim-addons renamed its module with 26.12
    // (org.kde.plasma.PimCalendars -> org.kde.CalendarEventsPlugin), and an
    // import of the name that is gone left the whole backend unloaded - the
    // dashboard said "KDE calendars are unavailable" with Akonadi running. So
    // it is not imported here: the file for the new name is made, else the
    // one for the old name. Null when neither loads; the backend then lists
    // no calendars to hide, and the events still come from Plasma's plugin.
    readonly property var pimCalendars: {
        for (const file of ["PimCalendarsModel.qml", "PimCalendarsModelOld.qml"]) {
            const component = Qt.createComponent(Qt.resolvedUrl(file))
            if (component.status === Component.Ready) return component.createObject(scope)
        }
        return null
    }

    // Calendars that accept new events (read-only Akonadi collection list).
    Instantiator {
        id: writableObjects
        model: Akonadi.CollectionComboBoxModel {
            mimeTypeFilter: [Akonadi.MimeTypes.calendar]
            accessRightsFilter: Akonadi.Collection.CanCreateItem
        }
        delegate: QtObject {
            required property var collectionId
        }
        onObjectAdded: writableTimer.restart()
        onObjectRemoved: writableTimer.restart()
    }
    Timer {
        id: writableTimer
        interval: 100
        onTriggered: {
            const ids = []
            for (let i = 0; i < writableObjects.count; ++i) {
                const row = writableObjects.objectAt(i)
                if (row && Number(row.collectionId) > 0) ids.push(Number(row.collectionId))
            }
            scope.writableIds = ids
        }
    }

    Instantiator {
        id: rowObjects
        model: KDescendantsProxyModel { model: pimCalendars }
        delegate: QtObject {
            required property int collectionId
            required property string name
            required property string iconName
            required property bool isChecked
            required property bool isEnabled
            required property int kDescendantLevel
        }
        onObjectAdded: rowsTimer.restart()
        onObjectRemoved: rowsTimer.restart()
    }
    Timer {
        id: rowsTimer
        interval: 100
        onTriggered: {
            scope.readRows()
            scope.applySelection()
        }
    }
}
