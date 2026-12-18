pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.theme
import "calendar/CalendarLogic.js" as Logic
import "calendar/EventDraftLogic.js" as Draft
import "calendar/EventEditLogic.js" as Edit
import "calendar/MeetingLogic.js" as Meeting
import "calendar/RecurrenceLogic.js" as Rec
import "calendar/WeekLogic.js" as Week
import "lock/LockLogic.js" as LockLogic

// Read-only KDE calendars (Akonadi, Google accounts added in KDE included) through Plasma's
// "pimevents" plugin, the Plasma clock's source; events carry their calendar colour and
// update live. Event titles never go to the log.
// Every change goes through scripts/calendar-helper.py and Akonadi's item API: new events
// into writable calendars (CanCreateItem), changes and deletions against the stored
// incidence. The plugin exposes no UID, so the helper finds an opened event again and says
// whether it is a series and which occurrence was meant. Writes only in the real session;
// elsewhere the request is shown instead. Teams/Meet/Zoom/Webex links get Join (MeetingLogic).
Singleton {
    id: root

    // How long before an event's start the clock's hint shows it.
    readonly property int hintMinutes: 15
    // One switch for the hint: the hints next to the clock.
    readonly property bool hintActive: SettingsService.value("desktop.clockIndicators") === true
    // Re-read on every settings write, whatever the key: an equal list hands back the
    // previous one, so `applySelection` and the bindings below do not rerun. Kept in a
    // holder so reading it adds no dependency.
    property var lastHiddenIds: ({ list: [] })
    readonly property var hiddenIds: {
        const next = Logic.parseIdList(SettingsService.value("calendar.hiddenCalendars"))
        if (JSON.stringify(next) === JSON.stringify(lastHiddenIds.list)) return lastHiddenIds.list
        lastHiddenIds.list = next
        return next
    }
    // The colour of the bar next to an event: its calendar's own colour, the accent when
    // the calendar has none.
    function colorFor(event) { return event && event.color ? event.color : Colors.accent }

    // Nested test sessions sandbox XDG_CONFIG_HOME and never load the Akonadi plugin: a
    // client without the host's server would start a second Akonadi writing into the host's
    // configuration. Tests use `calendar preview`.
    readonly property bool sandboxed: {
        const configHome = Quickshell.env("XDG_CONFIG_HOME") || ""
        return Quickshell.env("BUCHHWIN_NESTED") === "1"
            || (configHome.length > 0 && configHome !== Paths.home + "/.config")
    }

    // The month shown, as its first day: one value, so a step across a year changes it once
    // (a year and a month set one after the other pass through a month a year away, which
    // the plugin would load and the month's 42 days be read for).
    property var viewFirst: {
        const now = new Date()
        return new Date(now.getFullYear(), now.getMonth(), 1)
    }
    readonly property int viewYear: viewFirst.getFullYear()
    readonly property int viewMonth: viewFirst.getMonth()
    // Bumped whenever the plugin delivers data; functions read it so bindings that call them
    // re-evaluate.
    property int revision: 0
    property bool timedOut: false

    readonly property var backendItem: backend.item
    readonly property var calendarRows: backendItem ? backendItem.rows : []
    readonly property var calendarGroups: Logic.groupCalendars(calendarRows)
    readonly property var writableIds: backendItem ? backendItem.writableIds : []
    // Choices for new events: [{ value: collection id, label }].
    readonly property var newEventCalendars: Draft.calendarOptions(calendarGroups, writableIds, hiddenIds)
    readonly property int visibleCalendarCount: calendarRows.filter(row => row.selectable && hiddenIds.indexOf(row.id) < 0).length

    // Plasma's plugin delivers events, but there is no list of calendars to go with them
    // (CalendarBackend.listMissing): events that came count as the calendars being there.
    readonly property bool calendarListMissing: !!backendItem && backendItem.listMissing === true
    // disabled | sandbox | loading | ok | unavailable
    readonly property string status: Logic.status(sandboxed,
        calendarRows.length || (calendarListMissing && revision > 0 ? 1 : 0), timedOut || backendBroken)

    readonly property var todayEvents: {
        const unused = revision
        return backendItem ? backendItem.eventsOn(backendItem.todayCalendar, new Date()) : []
    }
    // Worked out only while a month is shown (an events view holds `track`); with none it
    // keeps the last answer, so a backend that stays warm or samples the hint behind a
    // closed dashboard does not run the 42 days again on every change.
    property var lastEventDays: ({ keys: {} })
    readonly property var eventDays: {
        if (trackers === 0 && !previewEvents) return lastEventDays.keys
        const unused = revision
        const keys = {}
        lastEventDays.keys = keys
        if (!backendItem && !previewEvents) return keys
        const range = Logic.monthRange(viewFirst.getFullYear(), viewFirst.getMonth())
        for (let day = range.start; day < range.end; day = Logic.addDays(day, 1)) {
            const events = previewEvents ? Logic.eventsForDay(previewEvents, day)
                : backendItem.eventsOn(backendItem.viewCalendar, day)
            if (events.length) keys[Logic.dayKey(day)] = events[0].color || true
        }
        return keys
    }

    function showMonth(year, month) {
        const date = new Date(year, month, 1)
        if (date.getTime() !== viewFirst.getTime()) viewFirst = date
    }

    // Synthetic events (IPC `calendar preview`) replace the real ones in
    // eventsFor(), for screenshots of the calendar without private data.
    property var previewEvents: null
    function startPreview(colors) { previewEvents = Week.sampleEvents(new Date(), colors) }

    function eventsFor(date) {
        const unused = revision
        if (previewEvents) return Logic.eventsForDay(previewEvents, date)
        if (!backendItem) return []
        const inView = Logic.inRange(Logic.startOfDay(date), Logic.monthRange(viewFirst.getFullYear(), viewFirst.getMonth()))
        return backendItem.eventsOn(inView ? backendItem.viewCalendar : backendItem.todayCalendar, date)
    }
    // The first event after `date` that the shown month's grid holds, and its day: what a
    // free day's pane offers instead. Only the 42 days already read, so nothing is fetched;
    // a day before the grid looks from the grid's first day on.
    function nextAfter(date) {
        const range = Logic.monthRange(viewFirst.getFullYear(), viewFirst.getMonth())
        const after = Logic.addDays(Logic.startOfDay(date), 1)
        for (let day = after < range.start ? range.start : after; Logic.inRange(day, range); day = Logic.addDays(day, 1)) {
            const events = eventsFor(day)
            if (events.length) return { day: day, event: events[0] }
        }
        return null
    }
    function remainingToday(now) { return Logic.remainingToday(todayEvents, now) }
    // The clock's event hint: from the copy the hint keeps (`hintEvents`), not the backend.
    function upcoming(now) { return Logic.nextUpcoming(hintEvents, now, hintMinutes) }
    function hintJoin(now) {
        const at = now || new Date()
        return Meeting.nextJoin(Logic.remainingToday(hintEvents, at), at)
    }
    function formatRange(event) { return Logic.formatRange(event, SettingsService.twelveHourClock) }

    function setCalendarVisible(id, visible) {
        SettingsService.set("calendar.hiddenCalendars", Logic.formatIdList(Logic.withId(hiddenIds, id, !visible)))
    }

    function refresh() { if (backendItem) backendItem.update() }

    // The remote calendars fetch now (scripts/calendar-sync.sh), at most once a minute:
    // the dashboard asks on every open, so a phone's change is there when it is looked at.
    // Akonadi's own interval check stays for reminders and the notch. A clock set back
    // (negative age) does not hold the next one off.
    property real remoteSyncedAt: 0
    function syncRemote() {
        if (!realSession || LockLogic.lockProcess(Quickshell)) return
        const now = Date.now()
        const age = now - remoteSyncedAt
        if (age >= 0 && age < 60000) return
        remoteSyncedAt = now
        Quickshell.execDetached([Paths.script("calendar-sync.sh")])
    }

    // ---- writing: scripts/calendar-helper.py -------------------------------
    // One helper for everything that changes a calendar: it resolves a shown event to its
    // stored incidence and writes through Akonadi. Titles, locations and notes go on stdin,
    // never as arguments. Outside the real session nothing starts: a nested session must
    // never reach the host's Akonadi, so the dialog shows the request instead.
    property bool editorPreview: false
    // The same test as AppearanceService.realSession, read here: asking AppearanceService
    // would create it in the lock process, which would then apply Hyprland options from there.
    readonly property bool realSession: (Quickshell.env("BUCHHWIN_SHELL_PATH") || "").length > 0
        && Quickshell.env("BUCHHWIN_NESTED") !== "1"
    readonly property bool writeAllowed: realSession && !editorPreview && !previewEvents

    // Whether calendar-helper.py can reach Akonadi here: through KDE's Python bindings
    // (Fedora) or the native bridge it builds on demand (Arch; a few seconds after an
    // upgrade, else cached). Asked when the dashboard opens, where writes happen - not at
    // login through the clock's hint - once it is "ready", again on every open while it is
    // "missing" (headers installed since); nothing is asked of Akonadi itself.
    // "" (not asked) | checking | ready | missing
    property string writerState: ""
    // Writes would happen here and cannot: the editor offers Merkuro instead of a form whose
    // Save would only fail.
    readonly property bool writesBlocked: writeAllowed && writerState === "missing"
    readonly property string writesBlockedReason: writesBlocked ? Edit.refuse("noBindings").message : ""

    function checkWriter() {
        if (writerState === "checking" || writerState === "ready" || !realSession
            || LockLogic.lockProcess(Quickshell)) return
        writerState = "checking"
        writerCheck.running = true
    }

    // Quiet either way: no way to Akonadi is an answer, not a log line.
    Process {
        id: writerCheck
        command: root.helperArgv("backend")
        onExited: code => root.writerState = code === 0 ? "ready" : "missing"
    }
    // "" | saving | saved | error | preview
    property string saveState: ""
    property string saveMessage: ""
    property string previewText: ""

    function helperArgv(command) {
        return ["python3", Paths.script("calendar-helper.py"), command]
    }

    function previewFor(command, request) {
        return command + "\n" + JSON.stringify(request, null, 2)
    }

    // A new event and an existing one are edited in the dashboard's day pane
    // (shell/dashboard/DayPane.qml): these open the dashboard on that day with its form.
    function openEditor(day) {
        // Without the bindings a new event can only be made in Merkuro.
        if (writesBlocked) { openManager(); return }
        PanelService.open("dashboard", { day: Logic.dayKey(day), pane: "new" })
    }
    function openEvent(event) {
        if (!event) return
        PanelService.open("dashboard", { day: Logic.dayKey(event.start), pane: "event", event: event })
    }
    function resetSave() {
        if (saveState === "saving") return
        saveState = ""
        saveMessage = ""
        previewText = ""
    }

    function createEvent(draft, rule) {
        if (saveState === "saving") return false
        if (writesBlocked) return fail(writesBlockedReason)
        const check = Draft.validate(draft)
        if (!check.ok) return fail(check.error)
        const repeat = Rec.validate(rule, draft.date)
        if (!repeat.ok) return fail(repeat.error)
        const request = Draft.addPayload(draft, Rec.payload(rule))
        if (!request) return fail("Nothing to save.")
        writer.calendarId = String(draft.calendarId)
        return startWrite("add", request, "The event could not be saved.")
    }

    function fail(message) {
        saveState = "error"
        saveMessage = message
        return false
    }

    // original/originalRule: what the editor started from.
    function changeEvent(original, draft, locked, originalRule, rule, scope) {
        if (saveState === "saving") return false
        if (writesBlocked) return fail(writesBlockedReason)
        if (!identity.ok) return fail(identityMessage.length ? identityMessage
                                                            : "This event cannot be changed here.")
        const check = Edit.validate(draft, original, locked, rule)
        if (!check.ok) return fail(check.error)
        const planned = Edit.changeRequest(original, draft, identity, locked, originalRule, rule, scope)
        if (!planned) return fail("Nothing changed.")
        writer.calendarId = ""
        return startWrite(planned.command, planned.request, "The event could not be changed.")
    }

    function deleteEvent(scope) {
        if (saveState === "saving") return false
        if (writesBlocked) return fail(writesBlockedReason)
        if (!identity.ok) return fail(identityMessage.length ? identityMessage
                                                            : "This event cannot be deleted here.")
        const planned = Edit.deleteRequest(identity, scope)
        if (!planned) return fail("This event cannot be deleted here.")
        writer.calendarId = ""
        return startWrite(planned.command, planned.request, "The event could not be deleted.")
    }

    function startWrite(command, request, fallback) {
        if (!writeAllowed) {
            previewText = previewFor(command, request)
            saveState = "preview"
            saveMessage = root.realSession ? "Preview: this is what would be written. Nothing was saved."
                : "Test session: this is what would be written. Nothing was saved."
            return true
        }
        previewText = ""
        saveState = "saving"
        saveMessage = ""
        writer.kind = command
        writer.fallback = fallback
        writer.request = JSON.stringify(request)
        writer.exitCode = -1
        writer.outDone = false
        writer.command = helperArgv(command)
        writer.running = true
        writerTimeout.restart()
        return true
    }

    function finishWrite() {
        if (saveState !== "saving" || writer.exitCode < 0 || !writer.outDone) return
        writerTimeout.stop()
        // The answer may contain the title: it is parsed, never logged.
        const answer = Draft.parseAnswer(writer.exitCode, writerOut.text, writer.fallback)
        writer.exitCode = -1
        if (!answer.ok) {
            saveState = "error"
            saveMessage = answer.message
            refresh()
            return
        }
        saveState = "saved"
        saveMessage = Edit.wroteMessage(writer.kind)
        if (writer.kind === "add" && writer.calendarId.length)
            SettingsService.set("calendar.newEventCalendar", writer.calendarId)
        if (writer.kind !== "add") {
            identityState = ""
            identity = Edit.refuse("notFound")
        }
        refresh()
    }

    // ---- resolving an existing event ---------------------------------------
    // identityState: "" | checking | ok | refused. The identity (item ids, the
    // UID) stays inside the service: never logged, never in IPC output.
    property var identityEvent: null
    property string identityState: ""
    property var identity: Edit.refuse("notFound")
    readonly property string identityMessage: identity && identity.ok ? "" : String(identity ? identity.message : "")
    readonly property string identityReason: identity && identity.ok ? "" : String(identity ? identity.reason : "")
    readonly property string identityLocation: identity && identity.ok ? String(identity.location || "") : ""
    readonly property bool identityRecurs: identity !== null && identity.ok === true && identity.recurs === true
    property var queuedEvent: null

    function resolveEvent(event) {
        // An event queued before this one is not wanted any more, whichever way this one goes.
        queuedEvent = null
        identityEvent = event
        identity = Edit.refuse("notFound")
        if (!event) { identityState = ""; return }
        if (previewEvents) {
            applyIdentity(Edit.previewMatch(event))
            return
        }
        // No helper to ask: the details say why, not "could not be matched".
        if (writesBlocked) {
            applyIdentity(Edit.refuse("noBindings"))
            return
        }
        if (status !== "ok") {
            applyIdentity(Edit.refuse("unavailable"))
            return
        }
        const request = Edit.resolveRequest(event, shownCollections())
        if (!request) { applyIdentity(Edit.refuse("notFound")); return }
        identityState = "checking"
        if (resolver.running) {
            queuedEvent = event
            return
        }
        startResolve(request, event)
    }

    // The calendars shown: a shown event comes from one of them, so the helper reads only
    // those (hidden ones are neither read nor a second match).
    function shownCollections() {
        return calendarRows.filter(row => row.selectable && hiddenIds.indexOf(row.id) < 0).map(row => row.id)
    }

    function applyIdentity(found) {
        identity = found
        identityState = found.ok ? "ok" : "refused"
    }

    function startResolve(request, event) {
        resolver.event = event
        resolver.request = JSON.stringify(request)
        resolver.exitCode = -1
        resolver.outDone = false
        resolver.command = helperArgv("resolve")
        resolver.running = true
        resolverTimeout.restart()
    }

    function finishResolve() {
        if (resolver.exitCode < 0 || !resolver.outDone) return
        resolverTimeout.stop()
        const answer = Draft.parseAnswer(resolver.exitCode, resolverOut.text, "")
        resolver.exitCode = -1
        if (queuedEvent) {
            // A newer event was opened meanwhile.
            const next = queuedEvent
            queuedEvent = null
            const request = Edit.resolveRequest(next, shownCollections())
            if (request) { Qt.callLater(() => startResolve(request, next)); return }
        }
        // Only for the event it was asked for: another one opened since (or the pane closed)
        // has its own answer, and a save there must not write to this one.
        if (identityEvent === null || !Edit.sameEvent(resolver.event, identityEvent)) return
        applyIdentity(Edit.applyResolve(answer))
    }

    // The request goes in on stdin so a title is never a process argument.
    Process {
        id: resolver
        property var event: null
        property string request: "{}"
        property int exitCode: -1
        property bool outDone: false
        stdinEnabled: true
        onStarted: {
            write(request + "\n")
            stdinEnabled = false
        }
        // Opened again for the next run, or the next request would go nowhere.
        onExited: code => { stdinEnabled = true; exitCode = code; root.finishResolve() }
        stdout: StdioCollector {
            id: resolverOut
            onStreamFinished: { resolver.outDone = true; root.finishResolve() }
        }
        stderr: ErrorLog { label: "calendar-helper.resolve" }
    }

    Timer {
        id: resolverTimeout
        interval: 60000
        onTriggered: {
            resolver.running = false
            root.queuedEvent = null
            if (root.identityState === "checking")
                root.applyIdentity(Edit.refuse("unavailable"))
        }
    }

    Process {
        id: writer
        property string kind: "add"
        property string calendarId: ""
        property string fallback: ""
        property string request: "{}"
        property int exitCode: -1
        property bool outDone: false
        stdinEnabled: true
        onStarted: {
            write(request + "\n")
            stdinEnabled = false
        }
        onExited: code => { stdinEnabled = true; exitCode = code; root.finishWrite() }
        stdout: StdioCollector {
            id: writerOut
            onStreamFinished: { writer.outDone = true; root.finishWrite() }
        }
        stderr: ErrorLog { label: "calendar-helper.write" }
    }

    Timer {
        id: writerTimeout
        interval: 120000
        onTriggered: {
            if (root.saveState !== "saving") return
            writer.running = false
            root.saveState = "error"
            root.saveMessage = "The calendar helper did not finish or could not start. "
                + "Check the calendar in Merkuro before trying again."
        }
    }

    // ---- joining an online meeting -------------------------------------------
    // The meeting an event joins ({ url, service, label }) or null; whether its Join belongs
    // in a list (until it ends) or in the notch and next to the clock (from
    // MeetingLogic.LEAD_MINUTES before).
    function meetingFor(event) { return Meeting.meeting(event) }
    function listJoin(event, now) { return Meeting.listJoin(event, now || new Date()) }
    function soonJoin(event, now) { return Meeting.soonJoin(event, now || new Date()) }

    // What the last Join in a test session would have opened, without the link:
    // "teams: launch-brave.sh".
    property string joinPreview: ""

    // A Teams meeting opens in the Teams web app when there is one, anything else through
    // xdg-open. Outside the real session nothing starts: a nested session's link would reach
    // the real browser.
    function join(event) {
        const found = Meeting.meeting(event)
        if (!found) return false
        const app = found.service === "teams" ? Meeting.teamsApp(DesktopEntries.applications.values) : null
        const command = Meeting.joinCommand(found, app, Paths.script)
        if (!command) return false
        if (!realSession) {
            joinPreview = found.service + ": " + String(command[0]).split("/").pop()
            console.info("buchhwin-shell: calendar (test session) would join a " + found.service + " meeting with "
                         + joinPreview.slice(found.service.length + 2))
            return true
        }
        Quickshell.execDetached(command)
        PanelService.stepAside()
        return true
    }

    function openManager() {
        // Through launch-app.sh, so Merkuro gets the session's environment and a unit of its
        // own.
        Quickshell.execDetached([Paths.script("launch-app.sh"), "org.kde.merkuro.calendar", "merkuro-calendar"])
        // The panel it was opened from would stay in front of Merkuro.
        PanelService.stepAside()
    }

    onHiddenIdsChanged: if (backendItem) backendItem.applySelection()
    // The 15-s wait below is for one start of the backend (CalendarLogic.status).
    onCalendarRowsChanged: {
        if (calendarRows.length === 0) return
        timedOut = false
        if (sampling) hintSettle.restart()
    }
    Connections {
        target: backend
        function onActiveChanged() { if (backend.active) root.timedOut = false }
    }

    // After a suspend across midnight the day clock is late (its timer slept too): a jump
    // of the wall clock asks for the day at once.
    Connections {
        target: WallClock
        function onJumped() {
            if (root.backendItem) root.backendItem.newDay(new Date())
            root.sampleHint()
        }
    }

    Timer {
        // Without Akonadi the calendar list stays empty. `repeat` so the timer does not clear
        // its own `running` when it fires, which would tear down the binding below for good.
        repeat: true
        interval: 15000
        running: backend.active && root.calendarRows.length === 0 && !root.timedOut
        onTriggered: root.timedOut = true
    }

    // Started when something needs it, not with the shell: every events view says so
    // through CalendarDemand while shown, and it stays five minutes past the last of them.
    // The backend is costly: the pimevents plugin links Akonadi's calendar and with it
    // Qt WebEngine (~20 MB). Qt never unloads a plugin, but the cool-down frees the models
    // and Akonadi's monitors, and a session without an events view saves all of it.
    property int trackers: 0
    property bool warm: false
    function track() { trackers += 1; warm = true; coolDown.stop() }
    function untrack() {
        trackers = Math.max(0, trackers - 1)
        if (trackers === 0) coolDown.restart()
    }
    Timer { id: coolDown; interval: 300000; onTriggered: if (root.trackers === 0) root.warm = false }
    readonly property bool wanted: trackers > 0 || warm || sampling

    // ---- the clock's event hint, sampled --------------------------------------
    // A clock with hints shows a glyph from `hintMinutes` before an event, and Join for a
    // meeting. It samples instead of holding the backend: started (or found running), today's
    // and tomorrow's events copied once settled, and let go at once. Again every
    // `hintEveryMs`, after a wall-clock jump, and whenever a running backend's events change.
    // Under the session lock or with the screens off, where nobody sees the hint, a due sample
    // waits until they are seen again (`hintAfterLock`).
    property int hintTrackers: 0
    property bool sampling: false
    // Plain copies (CalendarLogic.fromEventData), titles included: never logged.
    property var hintEvents: []
    readonly property int hintEveryMs: 3600000
    property bool hintAfterLock: false
    // The copy stays when the last hint lets go: the notch's Start page asks on every open.
    // A demand within `hintEveryMs` of the last copy reads it and samples when due.
    property real hintTakenAt: 0
    function trackHint() {
        hintTrackers += 1
        if (hintTrackers !== 1) return
        const age = Date.now() - hintTakenAt
        if (hintTakenAt > 0 && age >= 0 && age < hintEveryMs) {
            hintNext.interval = Math.max(1000, hintEveryMs - age)
            hintNext.restart()
        } else {
            sampleHint()
        }
    }
    function untrackHint() {
        hintTrackers = Math.max(0, hintTrackers - 1)
        if (hintTrackers > 0) return
        hintNext.stop()
        hintSettle.stop()
        hintGiveUp.stop()
        sampling = false
        hintAfterLock = false
    }
    // Today's events not over yet, from the hint's copy (`calendar preview`'s synthetic ones
    // while shown).
    function hintToday(now) {
        const at = now || new Date()
        return Logic.remainingToday(previewEvents ? Logic.eventsForDay(previewEvents, at) : hintEvents, at)
    }
    function sampleHint() {
        if (hintTrackers === 0 || sandboxed || backendBroken) return
        hintNext.stop()
        if (LockStateService.unseen) {
            hintAfterLock = true
            return
        }
        hintAfterLock = false
        sampling = true
        hintGiveUp.restart()
        if (calendarRows.length > 0 || calendarListMissing) hintSettle.restart()
    }
    function takeHint() {
        if (!backendItem || (calendarRows.length === 0 && !calendarListMissing)) return
        hintEvents = todayEvents.concat(backendItem.eventsOn(backendItem.todayCalendar, Logic.addDays(new Date(), 1)))
        hintTakenAt = Date.now()
    }
    function endSample() {
        hintSettle.stop()
        hintGiveUp.stop()
        sampling = false
        if (hintTrackers > 0) hintNext.restart()
    }
    // New events from the backend: copied once they stop coming for a while (the plugin
    // delivers a month in pieces).
    onRevisionChanged: if (hintTrackers > 0 && backendItem) hintSettle.restart()
    Timer {
        id: hintSettle
        interval: 6000
        onTriggered: {
            root.takeHint()
            if (root.sampling) root.endSample()
        }
    }
    // Akonadi slow or not there: what came is taken, and the next sample is the regular one.
    Timer {
        id: hintGiveUp
        interval: 45000
        onTriggered: {
            root.takeHint()
            root.endSample()
        }
    }
    Timer {
        id: hintNext
        interval: root.hintEveryMs
        onTriggered: {
            interval = root.hintEveryMs
            root.sampleHint()
        }
    }
    Connections {
        target: root.hintAfterLock ? LockStateService : null
        function onUnseenChanged() { if (!LockStateService.unseen) root.sampleHint() }
    }

    // The KDE side (calendar/CalendarBackend.qml) is named by its path, not as a type: a type
    // named here is compiled with this singleton at every start, and a system missing one of
    // its four KDE modules would lose the whole shell. The path is set the first time the
    // backend is wanted and kept, and `active` follows it.
    readonly property bool backendWanted: !sandboxed && wanted
    property bool backendNamed: false
    onBackendWantedChanged: {
        if (!backendWanted) return
        backendNamed = true
        // Built in the same call when it can be (a file loads synchronously); checked a turn
        // later.
        Qt.callLater(checkBackend)
    }
    LazyLoader {
        id: backend
        source: root.backendNamed ? Qt.resolvedUrl("calendar/CalendarBackend.qml") : ""
        active: source.length > 0 && root.backendWanted
    }
    // Wanted with nothing built: a KDE module of the backend is missing. "unavailable" at
    // once rather than after the 15-s wait, for this shell; doctor.sh names the package.
    property bool backendBroken: false
    function checkBackend() { if (backendWanted && !backend.item && !backend.loading) backendBroken = true }
}
