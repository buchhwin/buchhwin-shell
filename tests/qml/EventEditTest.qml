import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/calendar/EventEditLogic.js" as E
import "../../services/calendar/RecurrenceLogic.js" as R
import "../../services/calendar/EventDraftLogic.js" as D

// An event is resolved by scripts/calendar-helper.py, which answers with one
// JSON object: what the shell makes of that answer and what it sends back.
ShellRoot {
    function at(day, hours, minutes) { return new Date(2026, 2, day, hours, minutes || 0) }
    function timed(title, day, h1, m1, h2, m2) {
        return { title: title, start: at(day, h1, m1), end: at(day, h2, m2), allDay: false, description: "" }
    }
    function allDay(title, day, days) {
        return { title: title, start: at(day, 0), end: at(day + days, 0), allDay: true, description: "" }
    }
    function answer(data) { return { ok: true, message: "", data: Object.assign({ ok: true }, data) } }

    readonly property var single: {
        "ok": true, "uid": "single@example.invalid", "item": 11, "masterItem": 11, "exceptionItem": 0,
        "collection": 8, "writable": true, "allDay": false, "location": "Room 2, north",
        "description": "Notes", "recurs": false, "isOccurrence": false, "isException": false,
        "recurrenceId": "", "rrule": "", "repeat": "", "weekday": "", "count": 0, "until": "", "ruleKnown": true
    }
    readonly property var series: {
        "ok": true, "uid": "series@example.invalid", "item": 20, "masterItem": 20, "exceptionItem": 0,
        "collection": 8, "writable": true, "allDay": false, "location": "", "description": "",
        "recurs": true, "isOccurrence": true, "isException": false, "recurrenceId": "20260310T080000",
        "rrule": "FREQ=WEEKLY;BYDAY=TU", "repeat": "weekly", "weekday": "TU", "count": 0, "until": "",
        "ruleKnown": true
    }
    readonly property var exception: {
        "ok": true, "uid": "series@example.invalid", "item": 21, "masterItem": 20, "exceptionItem": 21,
        "collection": 8, "writable": true, "allDay": false, "location": "", "description": "",
        "recurs": false, "isOccurrence": false, "isException": true, "recurrenceId": "20260310T080000",
        "rrule": "", "repeat": "", "weekday": "", "count": 0, "until": "", "ruleKnown": true
    }

    Component.onCompleted: {
        // ---- the request that identifies a shown occurrence ----------------
        T.eq(E.resolveRequest(timed("Review \"Q1\", draft", 10, 14, 0, 15, 30)),
             { day: "2026-03-10", start: "14:00", allDay: false, title: "Review \"Q1\", draft" }, "resolve request")
        T.eq(E.resolveRequest(allDay("Vacation", 10, 3)).start, "", "an all-day event has no time")
        T.eq(E.resolveRequest(timed("x", 10, 9, 0, 10, 0), [7, 9]).collections, [7, 9],
             "the shown calendars go with it, the only ones its event can come from")
        T.eq(E.resolveRequest(timed("x", 10, 9, 0, 10, 0), []).collections, undefined, "none known, none named")
        T.eq(E.resolveRequest(null), null, "no event, no request")
        T.eq(E.resolveRequest({ title: "x", start: new Date(NaN), allDay: false }), null, "an invalid date is refused")

        // ---- what the helper's answer means --------------------------------
        const found = E.applyResolve(answer(single))
        T.eq([found.ok, found.item, found.location, found.recurs], [true, 11, "Room 2, north", false], "a single event")
        const occurrence = E.applyResolve(answer(series))
        T.eq([occurrence.recurs, occurrence.isOccurrence, occurrence.masterItem, occurrence.recurrenceId],
             [true, true, 20, "20260310T080000"], "one occurrence of a series")
        const moved = E.applyResolve(answer(exception))
        T.eq([moved.recurs, moved.isException, moved.item, moved.masterItem], [true, true, 21, 20],
             "a changed occurrence knows its series")
        T.eq(E.applyResolve({ ok: false, message: "", data: { ok: false, reason: "ambiguous" } }).reason, "ambiguous",
             "the helper's reason is kept")
        T.eq(E.applyResolve(answer(Object.assign({}, single, { writable: false }))).reason, "readOnly",
             "a read-only calendar is refused before anything is offered")
        T.eq(E.applyResolve(null).reason, "unavailable", "no answer at all")
        T.ok(E.applyResolve({ ok: false, message: "", data: { ok: false, reason: "notFound" } }).message.length > 0,
             "every refusal says something")
        // A helper that could not work at all answers with an error and no
        // reason (the Akonadi bindings missing on Arch): its words, not "could
        // not be matched safely".
        const broken = E.applyResolve({ ok: false, message: "", data: { ok: false,
            error: "the Akonadi Python bindings are missing (Arch does not package them)", detail: "No module named 'PySide6'" } })
        T.eq([broken.ok, broken.reason], [false, "unsure"], "an error without a reason is still a refusal")
        T.eq(broken.message, "The Akonadi Python bindings are missing (Arch does not package them).",
             "and says the helper's error, as a sentence")
        T.eq(E.applyResolve({ ok: false, message: "", data: { ok: false } }).message, E.refuse("unsure").message,
             "without an error either, the general refusal")
        T.ok(E.refuse("noBindings").message.indexOf("Akonadi Python bindings") >= 0
             && E.refuse("noBindings").message.indexOf("Merkuro") >= 0,
             "no way to Akonadi says what is missing and where to edit instead")
        T.eq(E.refuse("noBindings").message.indexOf("package"), -1,
             "without saying the distribution does not package them: Fedora does, they are only missing there")

        T.eq(E.previewMatch({ title: "Lunch break", start: at(10, 12), sampleLocation: "Cafeteria" }).location,
             "Cafeteria", "preview sample")
        T.eq(E.previewMatch({ title: "Standup", start: at(10, 9), sampleRecurring: true }).recurs, true,
             "the flagged preview sample is a series")
        T.eq(E.previewMatch({ title: "Standup", start: at(10, 9), sampleRecurring: true }).repeat, "weekly",
             "and it says how it repeats")

        // ---- drafts and changes ---------------------------------------------
        const event = Object.assign(timed("Review \"Q1\", draft", 10, 14, 0, 15, 30), { description: " Notes\nline 2 " })
        const original = E.draftFor(event, "Room 2, north")
        T.eq([original.title, original.date, original.start, original.end, original.allDay, original.location, original.notes],
             ["Review \"Q1\", draft", "2026-03-10", "14:00", "15:30", false, "Room 2, north", "Notes\nline 2"], "timed draft")
        const vacation = E.draftFor(allDay("Vacation sample", 10, 3), "")
        T.eq([vacation.date, vacation.endDate, vacation.allDay], ["2026-03-10", "2026-03-12", true],
             "all-day draft has an inclusive end")
        T.eq(E.draftFor(timed("(No title)", 10, 18, 0, 18, 30), "").title, "", "untitled draft")

        const edit = changes => Object.assign({}, original, changes)
        const noRule = R.emptyDraft(event.start)
        T.eq(E.changes(original, edit({ title: "A", notes: "B" }), noRule, noRule), ["title", "notes"], "changed field names")
        T.eq(E.changes(original, edit({}), noRule, { repeat: "daily", ending: "never", count: 0, until: "" }),
             ["repeat"], "a changed repetition counts as a change")
        T.eq(E.validate(edit({ end: "25:00" }), original, false, noRule).error, "Enter the end time as HH:MM.",
             "changed times are validated")
        T.eq(E.validate(edit({}), original, false, { repeat: "weekly", ending: "count", count: 0, until: "" }).error,
             "Repeat between 1 and 999 times.", "the repetition is validated too")

        const trip = { title: "Night train", start: at(10, 22), end: at(12, 8), allDay: false, description: "" }
        T.eq([E.timesLocked(trip), E.timesLocked(event), E.timesLocked(allDay("Vacation sample", 10, 3))],
             [true, false, false], "times locked for day-long timed events")
        // Counted in days on the clock: across the night the clocks go forward 10:00 to 10:00
        // is 23 hours and still a day, and back 10:00 to 09:30 is 24.5 hours and still overnight.
        T.eq([E.timesLocked({ start: new Date(2027, 2, 27, 10), end: new Date(2027, 2, 28, 10), allDay: false }),
              E.timesLocked({ start: new Date(2027, 9, 30, 10), end: new Date(2027, 9, 31, 9, 30), allDay: false }),
              E.timesLocked({ start: at(10, 22), end: at(11, 0), allDay: false })],
             [true, false, false], "a day is a day whatever the clocks do")
        // An event without a length moves without one.
        const marker = E.draftFor(timed("Deadline", 10, 17, 0, 17, 0), "")
        const markerMoved = E.validate(Object.assign({}, marker, { date: "2026-03-12" }), marker, false, noRule)
        T.eq([markerMoved.ok, markerMoved.endDate, markerMoved.overnight], [true, "2026-03-12", false],
             "an event without a length moves to another day")
        T.eq(E.validate(Object.assign({}, marker, { start: "23:59", end: "23:59" }), marker, false, noRule).endDate,
             "2026-03-10", "and to the day's last minute, on the same day")
        T.eq(E.validate(edit({ end: "14:00" }), original, false, noRule).error, "The event ends when it starts.",
             "while one with a length may not lose it")
        T.eq([E.noLength(marker), E.noLength(original), E.noLength(null)], [true, false, false], "which has none")
        const tripDraft = E.draftFor(trip, "")
        T.eq(E.validate(Object.assign({}, tripDraft, { start: "07:00" }), tripDraft, true, noRule).error,
             "Change the times of multi-day events in Merkuro.", "locked times refused")

        // ---- which command a change takes ------------------------------------
        T.eq(E.changeCommand(found, "single"), "modify", "an event that does not repeat is just modified")
        T.eq(E.changeCommand(occurrence, "single"), "occurrence", "one occurrence becomes its own incidence")
        T.eq(E.changeCommand(occurrence, "series"), "modify", "the whole series is modified")
        T.eq(E.changeCommand(moved, "single"), "modify", "a changed occurrence already is its own incidence")
        T.eq(E.changeCommand(E.refuse("notFound"), "single"), "", "an unresolved event has no command")

        // ---- the requests ----------------------------------------------------
        T.eq(E.changeRequest(original, edit({}), found, false, noRule, noRule, "single"), null, "nothing changed")
        const renamed = E.changeRequest(original, edit({ title: "New title" }), found, false, noRule, noRule, "single")
        T.eq([renamed.command, renamed.request.item, renamed.request.changes.title], ["modify", 11, "New title"],
             "only the title is sent")
        T.eq(renamed.request.changes.day, undefined, "untouched times are not sent")
        const retimed = E.changeRequest(original, edit({ start: "930", end: "10:00" }), found, false, noRule, noRule, "single")
        T.eq([retimed.request.changes.day, retimed.request.changes.start, retimed.request.changes.end],
             ["2026-03-10", "09:30", "10:00"], "new times")
        T.eq(E.changeRequest(original, edit({ start: "23:00", end: "01:00" }), found, false, noRule, noRule, "single")
              .request.changes.endDay, "2026-03-11", "an overnight event ends the next day")
        const madeAllDay = E.changeRequest(original, edit({ allDay: true, endDate: "2026-03-11" }), found, false, noRule, noRule, "single")
        T.eq([madeAllDay.request.changes.allDay, madeAllDay.request.changes.start], [true, ""], "timed to all-day")

        const movedOne = E.changeRequest(original, edit({ start: "11:00", end: "12:00" }), occurrence, false, noRule, noRule, "single")
        T.eq([movedOne.command, movedOne.request.item, movedOne.request.recurrenceId],
             ["occurrence", 20, "20260310T080000"], "one occurrence is written against its series")
        const weekly = { repeat: "weekly", weekday: "TU", ending: "never", count: 0, until: "" }
        const everyDay = { repeat: "daily", weekday: "", ending: "count", count: 5, until: "" }
        const rerule = E.changeRequest(original, edit({}), occurrence, false, weekly, everyDay, "series")
        T.eq([rerule.command, rerule.request.changes.repeat, rerule.request.changes.count],
             ["modify", "daily", 5], "the series' repetition changes with the series")
        T.eq(E.changeRequest(original, edit({ title: "x" }), occurrence, false, weekly, everyDay, "single")
              .request.changes.repeat, undefined, "one occurrence never changes the rule")

        // "All" from an occurrence: a day sent would become the series' first day.
        const birthday = E.draftFor(allDay("Birthday sample", 10, 1), "")
        const yearly = { repeat: "yearly", weekday: "", ending: "never", count: 0, until: "" }
        const noted = E.changeRequest(birthday, Object.assign({}, birthday, { notes: "Cake" }), occurrence, false,
                                      yearly, yearly, "series")
        T.eq([noted.command, noted.request.item, noted.request.changes.notes, noted.request.changes.day,
              noted.request.changes.endDay, noted.request.anchor],
             ["modify", 20, "Cake", undefined, undefined, undefined],
             "an all-day series with only its notes changed sends no day, so it keeps its first one")
        T.eq(E.changeRequest(birthday, Object.assign({}, birthday, { title: "x" }), found, false, noRule, noRule, "single")
              .request.changes.day, undefined, "nor does an all-day event that is no series")
        const later = E.changeRequest(original, edit({ start: "15:00", end: "16:30" }), occurrence, false, weekly, weekly, "series")
        T.eq([later.command, later.request.item, later.request.changes.start, later.request.changes.day, later.request.anchor],
             ["modify", 20, "15:00", "2026-03-10", "2026-03-10"],
             "a series retimed from one occurrence names that occurrence's day, which the helper reads as no move")
        T.eq(E.changeRequest(original, edit({ date: "2026-03-11" }), occurrence, false, weekly, weekly, "series")
              .request.anchor, "2026-03-10", "and one moved by a day says from where")
        T.eq(E.changeRequest(original, edit({ start: "15:00", end: "16:30" }), found, false, noRule, noRule, "series")
              .request.anchor, undefined, "an event that does not repeat just moves")

        // "All" on an occurrence that had been moved: the series, not the moved copy.
        const allMoved = E.changeRequest(original, edit({ title: "Renamed" }), moved, false, weekly, weekly, "series")
        T.eq([allMoved.command, allMoved.request.item, allMoved.request.changes.title], ["modify", 20, "Renamed"],
             "is written against its series")
        T.eq(E.changeRequest(original, edit({ title: "Renamed" }), moved, false, weekly, weekly, "single").request.item, 21,
             "while \"This\" changes only the moved copy")
        T.eq(E.changeRequest(original, edit({}), moved, false, weekly, everyDay, "series").request.changes.repeat, "daily",
             "the series' rule changes from it")
        T.eq(E.changeRequest(original, edit({ title: "x" }), moved, false, weekly, everyDay, "single").request.changes.repeat,
             undefined, "and never in the moved copy")
        // Its own times are not the series': moved a day with "All", the series keeps its times.
        const dayOn = E.changeRequest(original, edit({ date: "2026-03-11" }), moved, false, weekly, weekly, "series")
        T.eq([dayOn.request.changes.day, dayOn.request.changes.start, dayOn.request.changes.end,
              dayOn.request.changes.endDay, dayOn.request.anchor],
             ["2026-03-11", undefined, undefined, undefined, "2026-03-10"], "a day sent alone from a moved occurrence")
        T.eq(E.changeRequest(original, edit({ start: "16:00", end: "17:00" }), moved, false, weekly, weekly, "series")
              .request.changes.start, "16:00", "new times from it are the series' new times")
        T.eq(E.changeRequest(original, edit({ date: "2026-03-11" }), occurrence, false, weekly, weekly, "series")
              .request.changes.start, "14:00", "an occurrence that was not moved has the series' times and sends them")

        T.eq(E.deleteRequest(found, "single"), { command: "delete", request: { item: 11 } }, "delete a single event")
        T.eq(E.deleteRequest(occurrence, "series"), { command: "delete", request: { item: 20 } }, "delete the whole series")
        T.eq(E.deleteRequest(occurrence, "single"),
             { command: "exclude", request: { item: 20, recurrenceId: "20260310T080000", exception: 0 } },
             "drop one occurrence")
        T.eq(E.deleteRequest(moved, "single").request.exception, 21,
             "dropping a moved occurrence removes the moved copy as well")
        T.eq(E.deleteRequest(E.refuse("notFound"), "single"), null, "an unresolved event cannot be deleted")

        T.eq([E.wroteMessage("add"), E.wroteMessage("delete"), E.wroteMessage("exclude"), E.wroteMessage("modify")],
             ["Event saved.", "Event deleted.", "Event deleted.", "Event updated."],
             "what the panel says after a write")

        // ---- the panel copies its arguments ----------------------------------
        T.eq(E.sameEvent(event, Object.assign({}, event)), true, "a copy is the same event")
        T.eq(E.sameEvent(event, timed("Review \"Q1\", draft", 10, 14, 0, 16, 0)), false, "a different end is not")

        // ---- a form that outlives a close (an outside click) -----------------
        const day = new Date(2026, 2, 10)
        const fresh = D.defaultDraft(day, new Date(2026, 2, 9, 8, 0), "")
        const freshRule = R.emptyDraft(day)
        const newArgs = { mode: "new", day: "2026-03-10" }
        const newState = draft => ({ editing: false, opened: fresh, openedRule: freshRule, draft: draft,
                                     rule: freshRule, original: null, originalRule: null, scope: "single" })
        T.eq(E.keptDraft(newArgs, newState(fresh)), null,
             "an untouched form is not kept: it would start at a time long past")
        T.eq(E.keptDraft(newArgs, newState(Object.assign({}, fresh, { calendarId: "8" }))), null,
             "nor one the calendar list filled in by itself")
        const typed = Object.assign({}, fresh, { title: "Planning", notes: "https://meet.example.invalid/x" })
        const keptNew = E.keptDraft(newArgs, newState(typed))
        T.eq([keptNew.mode, keptNew.day, keptNew.state.draft.title], ["new", "2026-03-10", "Planning"],
             "a typed one is kept with the day it was opened for")
        T.ok(E.keptDraft(newArgs, Object.assign(newState(fresh), {
                 rule: Object.assign({}, freshRule, { repeat: "weekly" }) })) !== null,
             "and so is one that only chose to repeat")
        T.eq(E.resumes(keptNew, newArgs), true, "it comes back on the same day")
        T.eq(E.resumes(keptNew, { mode: "new", day: "2026-03-11" }), false, "not on another")
        T.eq(E.resumes(keptNew, { mode: "details", event: event }), false, "nor for an event's details")
        T.eq(E.resumes(null, newArgs), false, "nothing kept, nothing back")

        const before = E.draftFor(event, "Room 2")
        const detailsArgs = { mode: "details", event: event }
        const editState = (editing, draft) => ({ editing: editing, opened: before, openedRule: R.emptyDraft(day),
                                                 draft: draft, rule: R.emptyDraft(day), original: before,
                                                 originalRule: R.emptyDraft(day), scope: "single" })
        T.eq(E.keptDraft(detailsArgs, editState(false, before)), null, "details that were only read keep nothing")
        T.eq(E.keptDraft(detailsArgs, editState(true, before)), null, "nor an edit that changed nothing")
        const keptEdit = E.keptDraft(detailsArgs, editState(true, Object.assign({}, before, { title: "Review, moved" })))
        T.eq(keptEdit.mode, "details", "a changed edit is kept")
        T.eq(E.resumes(keptEdit, { mode: "details", event: Object.assign({}, event) }), true,
             "and comes back for the same event")
        T.eq(E.resumes(keptEdit, { mode: "details", event: timed("Other", 11, 9, 0, 10, 0) }), false,
             "not for another one")
        T.eq(E.keptDraft(null, newState(typed)), null, "no arguments, nothing to key it by")

        T.finish("EventEditTest")
    }
}
