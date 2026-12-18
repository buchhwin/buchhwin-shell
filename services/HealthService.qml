pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "health/HealthLogic.js" as Logic
import "fingerprint/FingerprintLogic.js" as FingerprintLogic

// Settings > About's Health: the session's read-only checks (scripts/session-check.sh --json)
// and the package doctor (scripts/doctor.sh --json), run when the page opens - at most once a
// minute, or on "Check again" - with what the shell itself knows on top (HealthLogic). Each
// finding comes with its fix: a command to copy for steps that need sudo, a button for the
// user's own. Nothing runs while the page is closed; a check changes nothing.
Singleton {
    id: root

    property var sessionItems: []
    property var doctorItems: []
    property real lastRun: 0
    readonly property bool running: runPending || sessionProc.running || doctorProc.running
    // The shell's own share, live while anything reads it.
    readonly property var shellItems: Logic.shellItems({
        reader: { available: FingerprintService.available, fingers: FingerprintService.fingers.length,
                  pamMissing: FingerprintLogic.pamLineMissing(DistroService.family, FingerprintService.lockEnabled),
                  onCommand: DistroService.fingerprintOnCommand },
        apps: DefaultAppsService.categories
    })
    readonly property var items: Logic.merge([sessionItems, doctorItems, shellItems])
    readonly property string summary: Logic.summary(items, lastRun > 0, running)
    readonly property bool healthy: lastRun > 0 && !running && Logic.attention(items) === 0

    function actionLabel(action) { return Logic.actionLabel(action) }
    function levelLabel(level) { return Logic.levelLabel(level) }

    // The page's open: again only when the last run is a minute old.
    function check(force) {
        if (running || (!force && !Logic.due(lastRun, Date.now()))) return
        FingerprintService.peek()
        DefaultAppsService.refresh()
        sessionProc.parsed = null
        sessionProc.code = -1
        doctorProc.parsed = null
        doctorProc.code = -1
        runPending = true
        sessionProc.running = true
        doctorProc.running = true
        // Neither could start: the run ends all the same.
        Qt.callLater(ended)
    }
    // A run counts once both scripts have stopped: the session check ends in a fraction of a
    // second and the doctor in about two, and the list or "Everything is set up" must not
    // stand for one of them alone. From a later turn, as a script's output may come after
    // its `running` turned false.
    property bool runPending: false
    function ended() {
        if (!runPending || sessionProc.running || doctorProc.running) return
        runPending = false
        sessionItems = Logic.runItems("session", sessionProc.parsed, sessionProc.code)
        doctorItems = Logic.runItems("doctor", doctorProc.parsed, doctorProc.code)
        lastRun = Date.now()
    }

    function act(action) {
        if (action === "restartShell") SessionService.restartShell()
        else if (action === "lockScreen") PanelService.open("settings", { page: "lockScreen" })
        else if (action === "defaultApps") PanelService.open("settings", { page: "installed", section: "Default apps" })
    }

    // session-check finds the running shell by this path (its IPC and log).
    readonly property string shellDir: Paths.shellFile("").replace(/\/$/, "")
    // The two scripts (HealthServiceTest runs stand-ins).
    property var sessionCommand: ["timeout", "60", Paths.script("session-check.sh"), "--json"]
    property var doctorCommand: ["timeout", "60", Paths.script("doctor.sh"), "--json"]
    Process {
        id: sessionProc
        property var parsed: null
        property int code: -1
        command: root.sessionCommand
        environment: ({ BUCHHWIN_SHELL_PATH: root.shellDir })
        stderr: ErrorLog { label: "HealthService.sessionProc" }
        stdout: StdioCollector { onStreamFinished: sessionProc.parsed = Logic.parseLines(text, "session") }
        onExited: code => sessionProc.code = code
        onRunningChanged: if (!running) Qt.callLater(root.ended)
    }
    Process {
        id: doctorProc
        property var parsed: null
        property int code: -1
        command: root.doctorCommand
        stderr: ErrorLog { label: "HealthService.doctorProc" }
        stdout: StdioCollector { onStreamFinished: doctorProc.parsed = Logic.parseLines(text, "doctor") }
        onExited: code => doctorProc.code = code
        onRunningChanged: if (!running) Qt.callLater(root.ended)
    }
}
