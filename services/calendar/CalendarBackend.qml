import Quickshell
import QtQuick
import org.kde.plasma.workspace.calendar as PlasmaCalendar
import org.kde.kitemmodels
// This import is where the log's "QSettings::value: Empty key passed" comes from: akonadi_quick_plugin
// links KXmlGui, whose language-override routine asks QSettings for an empty key on load. Harmless,
// and not ours to silence.
import org.kde.akonadi as Akonadi
import qs.services
import "CalendarLogic.js" as Logic

// The KDE side of CalendarService: Plasma's calendar with its "pimevents" plugin, the PIM calendar
// list and Akonadi's writable collections. Loaded by its path (CalendarService's `backend`) the first
// time an events view wants it, so the four KDE modules are compiled only then, and a system missing one
// of them (Fedora without plasma-workspace) loses only the calendar (CalendarService.backendBroken).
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

    // Today's lists anew, once per day: from the day clock and from a wall-clock jump (now), whichever
    // notices the new day first.
    property string shownDay: Logic.dayKey(new Date())
    function newDay(at) {
        if (!Logic.dayChanged(shownDay, at)) return
        shownDay = Logic.dayKey(at)
        CalendarService.revision++
        todayCalendar.today = at
        todayCalendar.resetToToday()
        viewCalendar.today = at
    }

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

    // The PIM calendar list. kdepim-addons renamed its module in 26.12 (org.kde.plasma.PimCalendars ->
    // org.kde.CalendarEventsPlugin), and importing a gone name would leave the whole backend unloaded, so
    // it is not imported here: the file for the new name is made, else the one for the old name. Null when
    // neither loads; the events still come from Plasma's plugin (`listMissing`), and the log says
    // which module is missing.
    readonly property var pimCalendars: {
        for (const file of ["PimCalendarsModel.qml", "PimCalendarsModelOld.qml"]) {
            const component = Qt.createComponent(Qt.resolvedUrl(file))
            if (component.status === Component.Ready) return component.createObject(scope)
        }
        console.warn("buchhwin-shell: CalendarBackend: no PIM calendar list (org.kde.CalendarEventsPlugin or org.kde.plasma.PimCalendars, kdepim-addons); events only")
        return null
    }
    readonly property bool listMissing: pimCalendars === null

    // Calendars that accept new events (read-only Akonadi collection list), for the new-event
    // form's choice: built the first time an events view is open and kept with the backend
    // from then on, never for the clock's hourly sample, which reads only events.
    property bool writableWanted: false
    readonly property bool eventsShown: CalendarService.trackers > 0
    onEventsShownChanged: if (eventsShown) writableWanted = true
    Component.onCompleted: if (eventsShown) writableWanted = true
    LazyLoader {
        id: writableLoader
        active: scope.writableWanted
        Instantiator {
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
    }
    Timer {
        id: writableTimer
        interval: 100
        onTriggered: {
            const objects = writableLoader.item
            if (!objects) return
            const ids = []
            for (let i = 0; i < objects.count; ++i) {
                const row = objects.objectAt(i)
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
