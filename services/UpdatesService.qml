pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "updates/UpdatesLogic.js" as Logic

// Available updates for Settings > Updates: system packages and Flatpaks, read-only through
// scripts/updates-check.sh. Installing runs in the session's terminal, which asks for the
// administrator password itself. The daily check and its notification run only in the real
// session; nested sessions check from the package cache on "Check now" and never notify.
// State is kept in $XDG_STATE_HOME/buchhwin-shell/updates.json.
// And the shell itself, through scripts/shell-update.sh: a clone following origin/main is
// fast-forwarded on request; a worktree that follows nothing says so. The look at start and
// in nested sessions is offline - local git only.
Singleton {
    id: root

    readonly property bool realSession: AppearanceService.realSession
    readonly property bool notifyEnabled: SettingsService.value("updates.notify")

    property var state: Logic.parseState("")
    property bool stateLoaded: false
    property var result: Logic.emptyResult()
    property bool checking: false
    property string message: ""
    property bool messageError: false
    // The shell's own line, under "The shell": a package check never takes it away.
    property string shellMessage: ""
    property bool shellMessageError: false
    property real now: Date.now()

    readonly property var packages: result.packages
    readonly property var flatpaks: result.flatpaks
    readonly property int total: Logic.total(result)
    readonly property string summary: checking && !result.packagesKnown && !result.flatpaksKnown ? "Checking for updates …" : Logic.summary(result)
    readonly property real lastCheck: state.lastCheck
    readonly property string checkedText: Logic.checkedText(lastCheck, now, SettingsService.twelveHourClock)
    readonly property bool actionsAllowed: realSession
    // ---- the shell itself --------------------------------------------------------
    property var shell: Logic.emptyShell()
    readonly property bool shellChecking: shellProc.running
    readonly property bool shellUpdating: shellUpdateProc.running
    readonly property string shellSummary: Logic.shellSummary(shell)
    readonly property string shellSubtitle: Logic.shellSubtitle(shell)
    readonly property bool shellUpdatable: Logic.shellUpdatable(shell)

    // offline: local git only, no fetch - what the start and a nested session may do.
    function checkShell(offline) {
        if (shellProc.running) return
        shellProc.command = Logic.shellCheckCommand(Paths.script("shell-update.sh"), offline || !realSession)
        shellProc.running = true
    }

    function finishShell(text) {
        shell = Logic.parseShellReport(text)
        // Written only when it says something new: most starts find what the last one did.
        if (JSON.stringify(shell) !== JSON.stringify(state.shell)) saveState(Object.assign({}, state, { shell: shell }))
    }

    // The upgrade in its terminal holds the shell's own update back until it has finished:
    // that one restarts the shell and re-runs the installer.
    readonly property bool terminalBusy: upgrading

    function updateShell() {
        if (!actionsAllowed) {
            sayShell("Updating only runs in the buchhwin-shell session", true)
            return
        }
        if (terminalBusy) {
            sayShell("The shell updates once the update in the terminal window has finished", true)
            return
        }
        if (shellUpdateProc.running || !shellUpdatable) return
        shellUpdateProc.command = Logic.shellUpdateCommand(Paths.script("shell-update.sh"))
        shellUpdateProc.running = true
        sayShell("Updating the shell - it restarts in a moment …", false)
    }
    function sayShell(text, isError) {
        shellMessage = text
        shellMessageError = isError
    }

    Process {
        id: shellProc
        stderr: ErrorLog { label: "UpdatesService.shellProc" }
        stdout: StdioCollector { onStreamFinished: root.finishShell(text) }
    }
    // Runs as long as the update (systemd-run --wait). One that restarts the shell ends this
    // with the shell; one that does not (docs, scripts read anew on each use) is looked at
    // again here. A failure also comes as a notification naming the journal.
    Process {
        id: shellUpdateProc
        stderr: ErrorLog { label: "UpdatesService.shellUpdateProc" }
        onExited: (code, status) => {
            if (code !== 0) {
                root.sayShell("The shell update failed (exit " + code + ")", true)
                return
            }
            root.sayShell("", false)
            root.checkShell(true)
        }
    }

    function say(text, isError) {
        message = text
        messageError = isError
    }

    // automatic: from the timer (notifies about new updates).
    function check(automatic) {
        if (checkProc.running) return
        checkProc.finished = false
        const started = Date.now()
        const cacheOnly = !realSession
        const refresh = !cacheOnly && Logic.refreshDue(started, state)
        checkProc.automatic = !!automatic
        checkProc.refresh = refresh
        checkProc.started = started
        checkProc.command = Logic.checkCommand(Paths.script("updates-check.sh"), refresh, cacheOnly)
        checking = true
        if (!automatic) say(cacheOnly ? "Checking with cached package data (test session) …" : "Checking for updates …", false)
        checkProc.running = true
        checkShell(false)
    }

    // The rules live in Logic.finishCheck (tested); here they are applied.
    function finish(text) {
        checkProc.finished = true
        checking = false
        now = Date.now()
        const done = Logic.finishCheck(state, result, Logic.parseReport(text), {
            started: checkProc.started, refresh: checkProc.refresh, automatic: checkProc.automatic,
            realSession: realSession, notify: notifyEnabled
        })
        result = done.result
        say(done.message, done.messageError)
        if (done.notify) notify(done.result)
        saveState(done.state)
    }
    // The script could not be started: no output, no exit. The attempt counts (no new try
    // before the retry delay), and the page says so instead of "Checking …".
    function checkEnded() {
        if (checkProc.finished || checkProc.running) return
        checkProc.finished = true
        say("Updates could not be checked", true)
        saveState(Object.assign({}, state, { lastAttempt: checkProc.started }))
    }

    function saveState(nextState) {
        state = nextState
        stateFile.setText(Logic.serializeState(nextState))
    }

    // ---- the upgrade -----------------------------------------------------------
    // The whole system and every Flatpak in a terminal window, checked again once it closes.
    // Settings closes as it opens: it holds the keyboard and covers the window.
    readonly property bool upgrading: upgradeJob.busy
    function upgrade() {
        if (!actionsAllowed) {
            say("Updating only runs in the buchhwin-shell session", true)
            return
        }
        if (upgradeJob.busy) return
        upgradeJob.start(Logic.terminalUpgradeCommand(Paths.script("launch-terminal.sh"), DistroService.family === "arch"))
        say("Upgrading in a terminal window …", false)
        PanelService.close("settings")
    }

    TerminalJob {
        id: upgradeJob
        unit: Logic.UPGRADE_UNIT
        label: "UpdatesService." + Logic.UPGRADE_UNIT
        onEnded: root.check(false)
        onFailed: code => root.say(upgradeJob.failureText(code), true)
    }

    // A terminal started by the shell before a restart is still the page's.
    Component.onCompleted: if (realSession) upgradeJob.watch()

    // ---- notifications (notify-send to the shell's own server) ----------------
    // A notice still open is taken down, and the new one is sent once its notify-send has
    // exited (stopped and started in one turn, the new one could be lost). notify-send waits
    // until its notice closes, so it is bounded by ten minutes, time enough to click "Open",
    // and bound to the shell (Paths.bound) so a crash leaves no waiter behind.
    property var queuedNotice: null
    function notify(next) {
        queuedNotice = Paths.bound(["timeout", "10m", "notify-send", "--app-name=Updates", "--icon=system-software-update",
                                    "--action=open=Open", "--", Logic.notifyTitle(next), Logic.notifyBody(next)])
        dismissNotifications()
        if (notifier.running) {
            notifier.running = false
            return
        }
        sendNotice()
    }

    function sendNotice() {
        if (!queuedNotice || notifier.running) return
        notifier.command = queuedNotice
        queuedNotice = null
        notifier.running = true
    }

    function dismissNotifications() {
        const list = NotificationService.history
        for (let j = list.length - 1; j >= 0; --j) {
            const item = list[j]
            if (item && item.appName === "Updates" && Logic.isNotice(item.summary)) item.dismiss()
        }
    }

    Process {
        id: notifier
        stderr: ErrorLog { label: "UpdatesService.notifier" }
        // notify-send prints the chosen action and exits when the notice closes, or timeout
        // ends it.
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() === "open") PanelService.open("settings", { page: "updates" })
        }
        onExited: if (root.queuedNotice) Qt.callLater(root.sendNotice)
    }

    // ---- check process and schedule ----------------------------------------------
    Process {
        id: checkProc
        stderr: ErrorLog { label: "UpdatesService.checkProc" }
        property bool automatic: false
        property bool refresh: false
        property real started: 0
        // finish() has run for this check (or checkEnded has).
        property bool finished: true
        stdout: StdioCollector { onStreamFinished: root.finish(text) }
        // A script that cannot start ends with neither output nor `exited` (TerminalJob):
        // "Checking …" must not outlive the process.
        onRunningChanged: if (!running) { root.checking = false; Qt.callLater(root.checkEnded) }
    }

    FileView {
        id: stateFile
        path: Paths.stateDir + "/updates.json"
        atomicWrites: true
        printErrors: false
        onLoaded: {
            root.state = Logic.parseState(text())
            if (!root.checking && root.state.result) root.result = root.state.result
            if (root.state.shell) root.shell = root.state.shell
            root.stateLoaded = true
            // The last result may be a shell restart old (the one an update ends in): local
            // git answers at once and offline, so the page opens on the truth.
            root.checkShell(true)
        }
        onLoadFailed: { root.stateLoaded = true; root.checkShell(true) }
    }

    function tick() {
        now = Date.now()
        if (realSession && stateLoaded && !checkProc.running && Logic.checkDue(now, state)) check(true)
    }

    // First look a few minutes after login, then every 10 minutes (cheap: only compares
    // timestamps until the interval has passed).
    Timer {
        id: startDelay
        interval: 180000
        running: root.realSession
        onTriggered: root.tick()
    }
    Timer {
        interval: 600000
        repeat: true
        running: root.realSession && !startDelay.running
        onTriggered: root.tick()
    }
    // Keeps "5 minutes ago" current, only while something shows it.
    property int trackers: 0
    function track() { trackers += 1 }
    function untrack() { trackers = Math.max(0, trackers - 1) }
    Timer {
        interval: 60000
        repeat: true
        running: root.trackers > 0
        onTriggered: root.now = Date.now()
    }
}
