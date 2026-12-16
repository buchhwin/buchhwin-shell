import Quickshell
import QtQuick
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../services/calendar/CalendarLogic.js" as C

// The calendar backend (Akonadi through Plasma's pimevents plugin, which
// brings Qt WebEngine and some 220 libraries along) starts only for something
// on screen that shows events - the clock widget's event hint included, as a
// demand of its own - and no longer for the hint setting alone, which kept it
// on from login in every mode. The runner's sandboxed configuration keeps the
// service `sandboxed`, so the backend itself never loads here; what is tested
// is when it would. And the status a later start of the backend shows. The
// clock's hint is a demand of its own that only samples (round 23).
ShellRoot {
    id: root
    property int waits: 0

    Component {
        id: demandComponent
        CalendarDemand {}
    }

    Timer {
        id: wait
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            if (!SettingsService.loaded && root.waits < 100) return
            running = false
            root.check()
        }
    }

    function check() {
        T.ok(CalendarService.sandboxed, "the runner's configuration is a sandbox: no Akonadi here")
        T.ok(CalendarService.hintActive, "the event hint is on by default")
        T.eq([CalendarService.trackers, CalendarService.wanted], [0, false],
             "the hint setting alone does not want the backend")
        const demand = demandComponent.createObject(root, { active: true })
        T.eq([CalendarService.trackers, CalendarService.wanted], [1, true], "a shown events view wants it")
        demand.active = false
        T.eq(CalendarService.trackers, 0, "a view that hides lets go")
        T.ok(CalendarService.wanted, "and the backend stays for the cool-down")
        demand.destroy()

        // The clock's hint (round 23): a demand of its own kind, which never
        // holds the backend. In the sandbox it does not even sample.
        const hint = demandComponent.createObject(root, { hint: true, active: true })
        T.eq([CalendarService.hintTrackers, CalendarService.trackers], [1, 0], "a clock's hint is counted apart from the views")
        T.eq(CalendarService.sampling, false, "and samples nothing in the sandbox")
        // It reads the copy the samples keep: the next start within the lead
        // time (a fixed quarter of an hour), and a meeting from five minutes
        // before its start.
        const at = (hours, minutes) => new Date(2026, 9, 19, hours, minutes || 0)
        const call = { title: "Call", description: "https://example.zoom.us/j/1", start: at(10), end: at(10, 30), allDay: false, color: "", type: "Event" }
        const later = { title: "Review", description: "", start: at(15), end: at(16), allDay: false, color: "", type: "Event" }
        CalendarService.hintEvents = [call, later]
        T.eq(CalendarService.hintMinutes, 15, "the lead time is fifteen minutes")
        T.eq(CalendarService.upcoming(at(9, 45)), call, "the next start within the lead time, from the copy")
        T.eq(CalendarService.upcoming(at(9, 44)), null, "not before it")
        T.eq(CalendarService.upcoming(at(11)), null, "none within it")
        T.eq([CalendarService.hintJoin(at(9, 56)), CalendarService.hintJoin(at(9, 40))], [call, null], "Join from five minutes before")
        T.eq(CalendarService.hintJoin(at(15, 10)), null, "an event without a link offers none")
        hint.active = false
        T.eq([CalendarService.hintTrackers, CalendarService.hintEvents.length, CalendarService.wanted], [0, 2, true],
             "the last hint gone: its copy stays for the next (round 26), the view's cool-down above is the only want left")
        T.eq(CalendarService.hintToday(at(14)), [later], "and today's events not over yet read from it (the notch's Start)")
        hint.destroy()
        T.ok(!CalendarService.writesBlocked && CalendarService.writerState === "",
             "outside the real session the writer is never asked for")

        // Status across two starts of the backend: the first one slow.
        T.eq(C.status(true, false, 0, false), "loading", "waiting for the first rows")
        T.eq(C.status(true, false, 0, true), "unavailable", "15 s without rows: unavailable")
        T.eq(C.status(true, false, 3, true), "ok", "rows after all: ok (and the service clears the wait)")
        T.eq(C.status(true, false, 0, false), "loading", "the next start, its rows not in yet: loading again")
        T.eq([C.status(false, false, 3, false), C.status(true, true, 0, true)], ["disabled", "sandbox"],
             "off and sandboxed before anything else")
        T.finish("CalendarDemandTest")
    }
}
