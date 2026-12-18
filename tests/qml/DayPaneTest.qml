import Quickshell
import QtQuick
import qs.services
import qs.shell.dashboard
import "Harness.js" as T
import "../../services/calendar/CalendarLogic.js" as Logic

// The dashboard's day pane (DayPane) on the calendar's sample events: all of a day's
// entries in its list, an entry turned into the event form in place (filled in once the
// event is matched, which the samples are at once), the arrow back, the + as a new event's
// form, a form left without the arrow kept and handed back to the same +, and the ways
// in from elsewhere (CalendarService.openEditor and openEvent) as an open of the dashboard
// on that day. The runner is no real session: nothing is written anywhere.
ShellRoot {
    id: root
    property int waits: 0
    property int step: 0
    property var pane: null
    // Monday of the sample week has three timed events.
    readonly property date monday: {
        const now = new Date()
        return new Date(now.getFullYear(), now.getMonth(), now.getDate() - (now.getDay() + 6) % 7)
    }

    Component {
        id: paneComponent
        DayPane {}
    }
    // In a window: an item outside every scene keeps the visibility it had once hidden.
    FloatingWindow {
        visible: true
        implicitWidth: 460
        implicitHeight: 700
        Item { id: holder; anchors.fill: parent }
    }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            if (!SettingsService.loaded && root.waits < 100) return
            root.next()
        }
    }

    function findList(item) {
        if (item.choosesHere !== undefined && item.live !== undefined) return item
        for (let i = 0; i < item.children.length; ++i) {
            const found = findList(item.children[i])
            if (found) return found
        }
        if (item.contentItem && item.contentItem !== item) return findList(item.contentItem)
        return null
    }

    // The form's text fields by their placeholder, the first one found.
    function findField(item, placeholder) {
        if (item.placeholder === placeholder && item.text !== undefined) return item
        for (let i = 0; i < item.children.length; ++i) {
            const found = findField(item.children[i], placeholder)
            if (found) return found
        }
        return null
    }

    function next() {
        switch (root.step++) {
        case 0: {
            T.ok(!CalendarService.realSession && !CalendarService.writeAllowed, "the runner writes nothing")
            CalendarService.startPreview(["#3366cc", "#33aa66", "#dd8833", "#8855cc"])
            root.pane = paneComponent.createObject(holder, { day: root.monday, width: 460, height: 700 })
            T.eq(root.pane.mode, "list", "a pane opens on its day's list")
            T.eq(root.pane.form, null, "and builds no form before one is asked for")
            const titles = CalendarService.eventsFor(root.monday).map(event => event.title)
            T.eq(titles.length, 3, "the sample Monday has three events")
            break
        }
        case 1: {
            const events = CalendarService.eventsFor(root.monday)
            const review = events.find(event => event.title === "Design review")
            root.pane.editEvent(review)
            T.eq(root.pane.mode, "form", "an entry turns the pane into the form")
            T.ok(root.pane.form !== null && root.pane.form.details, "for that event")
            break
        }
        case 2: {
            // The match and the form's filling come a turn later.
            const form = root.pane.form
            T.eq(form.editing, true, "matched, the event can be changed here: its form, filled in")
            T.eq([form.draft.title, form.draft.start, form.draft.end, form.draft.date],
                 ["Design review", "09:15", "10:45", Qt.formatDate(root.monday, "yyyy-MM-dd")], "with its title, times and day")
            T.eq(form.changedFields, [], "and nothing changed yet")
            form.update({ title: "Design review 2" })
            T.eq(form.changedFields, ["title"], "a typed title is a change")
            root.pane.back()
            T.eq([root.pane.mode, form.active, form.kept], ["list", false, null], "the arrow goes back to the list and throws the form away")
            break
        }
        case 3: {
            root.pane.newEvent()
            const form = root.pane.form
            T.eq([root.pane.mode, form.details, form.editing], ["form", false, false], "the + opens a new event's form")
            T.eq([form.draft.date, form.draft.title], [Qt.formatDate(root.monday, "yyyy-MM-dd"), ""], "on the pane's day, empty")
            form.update({ title: "Typed" })
            // Another day, the pane closed, a click elsewhere: the form goes, its text is kept.
            root.pane.showList()
            T.eq([root.pane.mode, form.active, form.kept !== null], ["list", false, true], "left any other way, it is kept")
            root.pane.newEvent()
            T.eq(form.draft.title, "Typed", "and handed back to the same day's +")
            T.eq(root.pane.dayKey(), Logic.dayKey(root.monday), "the day goes to the form as a key, not through the locale")

            // A start typed with a colon keeps the length, though "10:" and "10:3" are no time.
            const start = root.findField(form, "HH:MM")
            form.update({ start: "09:00", end: "10:00" })
            for (const typed of ["1", "10", "10:", "10:3", "10:30"]) start.text = typed
            T.eq([form.draft.start, form.draft.end], ["10:30", "11:30"], "a start typed key by key keeps the hour")
            // A weekly rule follows the day, and a last day before it moves up to it.
            form.setRule({ repeat: "weekly" })
            const weekday = form.rule.weekday
            form.shiftDay(1)
            T.ok(form.rule.weekday !== weekday && form.rule.weekday === ["SU", "MO", "TU", "WE", "TH", "FR", "SA"][
                     new Date(root.monday.getFullYear(), root.monday.getMonth(), root.monday.getDate() + 1).getDay()],
                 "a weekly rule moves to the day the event moves to")
            form.shiftDay(-1)
            T.eq(form.rule.weekday, weekday, "and back")
            for (let i = 0; i < 7; ++i) form.shiftDay(1)
            form.chooseEnding("until")
            T.eq([form.rule.ending, form.rule.until], ["until", form.draft.date],
                 "a last day filled in before the day moved starts on the event's day")
            root.pane.leaveForm(true)
            T.eq(form.kept, null, "thrown away, nothing is kept")
            // Left for the list, the form takes no Return: the event would be saved again.
            form.submit()
            T.eq(CalendarService.saveState, "", "a form that is not shown saves nothing")
            break
        }
        case 4: {
            // The ways in from elsewhere open the dashboard on the day, with the form asked for.
            const event = CalendarService.eventsFor(root.monday)[0]
            CalendarService.openEvent(event)
            T.eq([PanelService.active, PanelService.args.pane, PanelService.args.day, PanelService.args.event === event],
                 ["dashboard", "event", Qt.formatDate(root.monday, "yyyy-MM-dd"), true], "an event opens the dashboard with its form")
            CalendarService.openEditor(root.monday)
            T.eq([PanelService.active, PanelService.args.pane, PanelService.args.day],
                 ["dashboard", "new", Qt.formatDate(root.monday, "yyyy-MM-dd")], "a new event opens it with the + form")
            PanelService.close()
            T.eq(CalendarService.eventDays[Qt.formatDate(root.monday, "yyyy-MM-dd")] !== undefined, true,
                 "the month marks the sample days too")
            const sunday = new Date(root.monday.getFullYear(), root.monday.getMonth(), root.monday.getDate() - 1)
            const ahead = CalendarService.nextAfter(sunday)
            T.eq([ahead && ahead.day.toDateString(), ahead && ahead.event.title],
                 [root.monday.toDateString(), CalendarService.eventsFor(root.monday)[0].title],
                 "a free day offers the next day with events and its first event")
            // A day before the shown grid looks from the grid's first day on.
            const gridStart = Logic.monthRange(CalendarService.viewYear, CalendarService.viewMonth).start
            const early = CalendarService.nextAfter(new Date(gridStart.getFullYear() - 1, 0, 1))
            T.ok(early !== null && early.day >= gridStart, "a day before the grid still finds the grid's next event")

            // A paged month takes the pane along once its day has left the 42 days.
            const today = new Date(2026, 11, 18)
            T.eq(Logic.followDay(new Date(2026, 11, 30), 2027, 0, today), null,
                 "a day the paged grid still shows stays")
            T.eq(Logic.followDay(new Date(2027, 1, 10), 2026, 11, today).toDateString(), today.toDateString(),
                 "back on today's month the pane goes to today")
            T.eq(Logic.followDay(new Date(2026, 11, 18), 2027, 2, today).toDateString(), new Date(2027, 2, 1).toDateString(),
                 "on another month to its first day")

            // Closed, the kept pane's list holds still: no new list on the calendar's changes.
            const list = root.findList(root.pane)
            const before = list.all
            list.live = false
            CalendarService.revision++
            T.ok(list.all === before, "a list nobody sees is not worked out again")
            list.live = true
            T.ok(list.all === before, "shown again with the same events, it keeps the rows built for them")
            CalendarService.revision++
            T.ok(list.all === before, "as it does on a calendar change that leaves the day as it was")
            CalendarService.startPreview(["#336699", "#33aa66", "#dd8833", "#8855cc"])
            T.ok(list.all !== before && list.all.length === before.length, "a changed day is a new list")

            // The runner is no real session: a dashboard open fetches nothing from the
            // remote calendars and asks nothing of the helper.
            CalendarService.syncRemote()
            CalendarService.checkWriter()
            T.eq([CalendarService.remoteSyncedAt, CalendarService.writerState], [0, ""],
                 "no remote sync and no writer check outside the real session")

            root.pane.destroy()
            CalendarService.previewEvents = null
            T.finish("DayPaneTest")
            break
        }
        }
    }
}
