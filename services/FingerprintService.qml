pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "fingerprint/FingerprintLogic.js" as Logic
import "lock/LockLogic.js" as LockLogic

// Fingerprint reader for Settings > Lock Screen and the control center:
// fprintd-list runs while a page tracks the service, read only. Fingers are
// enrolled with fprintd-enroll in a terminal.
// The unlock mode (lock.fingerprint) is read by the lock screen before every
// PAM conversation; this service sets it and reads the lid state for display.
Singleton {
    id: root

    readonly property bool realSession: Quickshell.env("BUCHHWIN_NESTED") !== "1"
    readonly property string user: Quickshell.env("USER") || Quickshell.env("LOGNAME") || ""
    property int trackers: 0
    property bool loading: false
    property var reader: Logic.parseList(undefined, 0)

    readonly property bool known: reader.known
    readonly property bool available: reader.available
    readonly property var fingers: reader.fingers
    // A reader with enrolled fingers (control center tile).
    readonly property bool ready: available && fingers.length > 0

    // Unlock mode: auto | on | off (LockLogic.fingerprintEnabled).
    readonly property string mode: SettingsService.value("lock.fingerprint")
    property bool lidClosed: false
    readonly property bool enabledNow: LockLogic.fingerprintEnabled(mode, lidClosed)
    readonly property string modeLabel: Logic.modeLabel(mode, lidClosed)
    readonly property string modeState: Logic.modeState(mode, lidClosed)
    property real refreshedAt: 0

    function setMode(value) {
        if (LockLogic.FINGERPRINT_MODES.indexOf(value) < 0) return false
        return SettingsService.set("lock.fingerprint", value)
    }

    // Whether PAM offers the reader to the *whole system* (authselect's
    // `with-fingerprint` on Fedora, a hand-made line in system-auth on Arch): null
    // while unknown. With the shell's own mode off but this true, the login
    // screen, sudo and polkit still ask for a finger, which makes the off
    // button look broken - the button works, it just governs the lock
    // screen.
    property var systemEnabled: null
    readonly property bool systemOnly: systemEnabled === true && mode === "off"
    // Whether the PAM stack the lock goes through offers it: the same answer
    // on Fedora, where the lock includes the system stack; on
    // Arch the lock's own /etc/pam.d/buchhwin-lock counts too, which is where
    // the reader belongs there (FingerprintLogic, "Arch").
    property var lockEnabled: null

    // Waits for DistroService: the question is asked differently per
    // distribution, and asking Fedora's tool on Arch only fails. Read
    // again with every refresh (the page opening): the line is added or
    // commented out with sudo outside the shell, and an answer kept from the
    // shell's start would go on offering the command just run.
    readonly property var systemCommand: Logic.systemFingerprintCommand(DistroService.family)
    onSystemCommandChanged: readSystemPam()
    Component.onCompleted: readSystemPam()
    function readSystemPam() {
        if (!realSession || systemCommand.length === 0 || systemProc.running) return
        systemProc.command = systemCommand
        systemProc.running = true
    }
    Process {
        id: systemProc
        stderr: ErrorLog { label: "FingerprintService.systemPam" }
        // The output may arrive before or after the exit; parse once both are in.
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        function finish() {
            if (!outputDone || exitCode < 0) return
            root.systemEnabled = Logic.parseSystemFingerprint(DistroService.family, output, exitCode)
            root.lockEnabled = Logic.parseLockFingerprint(DistroService.family, output, exitCode)
        }
        stdout: StdioCollector { onStreamFinished: { systemProc.output = text; systemProc.outputDone = true; systemProc.finish() } }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        onExited: code => { exitCode = code; finish() }
    }

    // Whether polkit's own PAM file offers the reader (FingerprintLogic, "the
    // reader for admin prompts only"): null while unknown. Read with every
    // refresh, like the lines above, and only then: nothing reads it while
    // Settings > Lock Screen is closed.
    property var polkitEnabled: null
    readonly property string polkitState: Logic.polkitState(DistroService.family, polkitEnabled, systemEnabled)
    function readPolkitPam() {
        const command = Logic.polkitReadCommand(DistroService.family)
        if (!realSession || command.length === 0 || polkitProc.running) return
        polkitProc.command = command
        polkitProc.running = true
    }
    Process {
        id: polkitProc
        stderr: StdioCollector {}
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        function finish() {
            if (!outputDone || exitCode < 0) return
            root.polkitEnabled = Logic.parsePolkit(output, exitCode)
        }
        stdout: StdioCollector { onStreamFinished: { polkitProc.output = text; polkitProc.outputDone = true; polkitProc.finish() } }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        onExited: code => { exitCode = code; finish() }
    }

    // Lid state from UPower (read-only).
    function readLid() {
        if (lidProc.running) return
        lidProc.running = true
    }

    // Control center: reader state at most every few minutes, lid state now.
    function peek() {
        readLid()
        if (!known || Date.now() - refreshedAt > 300000) refresh()
    }

    function track() { trackers += 1 }
    function untrack() { trackers = Math.max(0, trackers - 1) }
    onTrackersChanged: if (trackers > 0) { refresh(); readLid() }

    // A request while fprintd-list runs is kept for one more run after it,
    // so a Refresh after a finger was enrolled in the terminal is not lost.
    property bool refreshQueued: false
    function refresh() {
        readSystemPam()
        readPolkitPam()
        const argv = Logic.listCommand(user)
        if (!argv) return
        if (listProc.running) { refreshQueued = true; return }
        loading = true
        listProc.command = argv
        listProc.running = true
    }

    Process {
        id: lidProc
        stderr: ErrorLog { label: "FingerprintService.lidProc" }
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        command: ["busctl", "--system", "--timeout=1", "get-property", "org.freedesktop.UPower",
                  "/org/freedesktop/UPower", "org.freedesktop.UPower", "LidIsClosed"]
        function finish() {
            if (!outputDone || exitCode < 0) return
            root.lidClosed = LockLogic.parseLidClosed(output, exitCode)
        }
        stdout: StdioCollector { onStreamFinished: { lidProc.output = text; lidProc.outputDone = true; lidProc.finish() } }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        onExited: code => { exitCode = code; finish() }
    }

    Process {
        id: listProc
        stderr: ErrorLog { label: "FingerprintService.listProc" }
        // The output may arrive before or after the exit; parse once both are in.
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        function finish() {
            if (!outputDone || exitCode < 0) return
            root.loading = false
            if (root.refreshQueued) {
                root.refreshQueued = false
                Qt.callLater(root.refresh)
            }
            root.reader = Logic.parseList(output, exitCode)
            root.refreshedAt = Date.now()
        }
        stdout: StdioCollector { onStreamFinished: { listProc.output = text; listProc.outputDone = true; listProc.finish() } }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        onExited: code => { exitCode = code; finish() }
    }
}
