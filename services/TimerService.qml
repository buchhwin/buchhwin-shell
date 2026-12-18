pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "timer/TimerLogic.js" as Logic
import "notifications/NotificationLogic.js" as NotificationLogic
import "lock/LockLogic.js" as LockLogic

// The countdown (TimerLogic's runs), shown in the notch strip's timer chip while it runs; its
// end is announced by a notification, seen and heard through Do Not Disturb. Started from
// the launcher or over IPC (`buchhwin timer start 5m`). The clock ticks once a second, only
// while something runs; runs are kept in timer.json, so a shell restart keeps them.
Singleton {
    id: root

    property var runs: []
    readonly property var shown: Logic.shown(runs)
    property real now: Date.now()
    readonly property bool running: shown !== null
    // "timer" while one runs, "" with none.
    readonly property string kind: shown ? shown.kind : ""
    readonly property real endsAt: shown ? shown.endsAt : 0
    readonly property int total: shown ? shown.total : 0
    readonly property real remaining: running ? Math.max(0, endsAt - now) : 0
    readonly property string remainingText: running ? Logic.remainingText(remaining) : ""
    readonly property real fraction: running ? Logic.fraction(remaining, total) : 0
    readonly property bool realSession: Quickshell.env("BUCHHWIN_NESTED") !== "1"
    // The lock process never keeps, ends or announces a countdown: a second writer of
    // timer.json must never come of it.
    readonly property bool sessionSide: !LockLogic.lockProcess(Quickshell)

    function has(kind) { return Logic.find(runs, kind) !== null }
    // Each run's kind and seconds left, for `timer get`.
    function describe() { return Logic.describe(runs, Date.now()) }
    // When the run of `kind` ends (ms since the epoch), 0 when none runs.
    function endOf(kind) {
        const item = Logic.find(runs, kind)
        return item ? item.endsAt : 0
    }

    // A countdown of `seconds`; it replaces a running one.
    function start(seconds, kind) {
        const s = Math.round(Number(seconds) || 0)
        if (s <= 0 || s > Logic.MAX_SECONDS) return false
        now = Date.now()
        runs = Logic.withRun(runs, Logic.run(kind, now + s * 1000, s))
        save()
        return true
    }
    // A typed duration ("5m", "1:30", "25"), as the launcher and IPC take it.
    function startText(text, kind) { return start(Logic.parseDuration(text), kind) }
    // Stop the countdown.
    function stop(kind) {
        const which = kind === undefined || kind === null || kind === "" ? root.kind : Logic.kindOf(kind)
        if (!which.length || !has(which)) return false
        runs = Logic.withoutRun(runs, which)
        save()
        return true
    }
    // What "Timer: stop" and `timer stop` mean.
    function stopTimer() { return stop() }

    // ---- the stopwatch --------------------------------------------------------
    // The open notch's timer page starts, stops and resets it. In memory only, and no clock of
    // its own: the page reads the time while shown (TimerLogic.stopwatchElapsed).
    property var stopwatch: Logic.stopwatchRest()
    readonly property bool stopwatchRunning: Logic.stopwatchRunning(stopwatch)
    function toggleStopwatch() { stopwatch = Logic.stopwatchToggled(stopwatch, Date.now()) }
    function resetStopwatch() { stopwatch = Logic.stopwatchRest() }
    function stopwatchElapsed() { return Logic.stopwatchElapsed(stopwatch, Date.now()) }

    function tick() {
        now = Date.now()
        for (const item of Logic.due(runs, now)) finish(item)
    }

    function finish(item) {
        runs = Logic.withoutRun(runs, item.kind)
        save()
        announce(item)
    }

    // The ends that wait for NotificationService's state (Logic.announceStep), announced a
    // turn after the read: `stateLoaded` turns true before a Do Not Disturb set during the
    // read is laid over it. NotificationService is asked only while one waits.
    property var pendingEnds: []
    Connections {
        target: root.pendingEnds.length ? NotificationService : null
        function onStateLoadedChanged() { Qt.callLater(root.announcePending) }
    }
    function announcePending() {
        const items = pendingEnds
        pendingEnds = []
        for (const item of items) announce(item)
    }

    function announce(item) {
        const step = Logic.announceStep(sessionSide, sessionSide && NotificationService.stateLoaded)
        if (step === "wait") pendingEnds = pendingEnds.concat([item])
        if (step !== "now") return
        const texts = Logic.endTexts(item.kind, item.total)
        const state = { suppressed: NotificationService.suppressed, dndMode: NotificationService.dndMode }
        const plan = Logic.endActions({
            real: realSession,
            popsUp: NotificationLogic.shouldPopup(state, true),
            canNotice: typeof NotificationService.postNotice === "function"
        })
        if (plan.send) Quickshell.execDetached(Logic.notifyCommand(texts))
        else console.info("buchhwin-shell: timer: notification (nested, not sent):", texts.body)
        // Urgent, so it stays until closed, and forced through every Do Not Disturb: the user
        // started this one.
        if (plan.notice) NotificationService.postNotice({ summary: texts.summary, body: texts.body, icon: "alarm-symbolic",
                                                          appName: Logic.APP_NAME, urgent: true, force: true })
        if (plan.sound) Quickshell.execDetached(Logic.soundCommand(Logic.ALARM_SOUND))
    }

    // Under the session lock or with the screens off nobody sees the countdown: the tick
    // waits for the first end instead, and the unlock, the screens on or a wall-clock jump (a
    // resume the monotonic wait slept through) read the time again at once.
    readonly property bool lockedQuiet: sessionSide && LockStateService.unseen
    readonly property real lockedWait: runs.length ? Math.max(1000, Math.min(2147483000, runs[0].endsAt - now + 50)) : 1000
    Timer {
        interval: root.lockedQuiet ? root.lockedWait : 1000
        repeat: true
        running: root.loaded && root.runs.length > 0
        triggeredOnStart: true
        onTriggered: root.tick()
    }
    Connections {
        target: root.runs.length ? LockStateService : null
        function onUnseenChanged() { if (!LockStateService.unseen) root.tick() }
    }
    Connections {
        target: root.lockedQuiet && root.runs.length ? WallClock : null
        function onJumped() { root.tick() }
    }

    // ---- kept across a restart ---------------------------------------------------
    // Read once at the start and written when a run starts, stops or ends; nothing watches
    // it, only this process writes it.
    property bool loaded: false
    function restore(text) {
        if (loaded) return
        const boot = bootFile.text().trim()
        let next = Logic.restored(text, boot, Date.now())
        // A run started before the file was read (IPC right at the start) wins over the stored
        // one of its kind.
        for (const item of runs) next = Logic.withRun(next, item)
        const early = runs.length > 0
        runs = next
        loaded = true
        if (early) save()
    }
    // Written a turn later, never from inside the read's own handler, once for several changes
    // in one turn.
    function save() {
        if (sessionSide && loaded) saveTimer.restart()
    }
    Timer {
        id: saveTimer
        interval: 0
        onTriggered: stateFile.setText(Logic.stateText(root.runs, bootFile.text().trim()))
    }

    // The kernel's boot marker (read blocking as NotificationService does): runs of another
    // boot are gone.
    FileView {
        id: bootFile
        path: "/proc/sys/kernel/random/boot_id"
        blockLoading: true
        printErrors: false
    }
    FileView {
        id: stateFile
        path: Paths.stateDir + "/timer.json"
        atomicWrites: true
        printErrors: false
        onLoaded: root.restore(text())
        onLoadFailed: root.restore("")
    }
}
