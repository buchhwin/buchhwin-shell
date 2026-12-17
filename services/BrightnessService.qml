pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "brightness/BacklightLogic.js" as Backlight
import "model/WatcherLogic.js" as Watcher

// Backlight brightness: read from sysfs, written through brightnessctl with a
// short debounce. Hardware key changes arrive as udev events.
Singleton {
    id: root
    property string device: ""
    property int maximum: 0
    property int current: 0
    property real pending: -1
    // Changes made by the shell itself (dim before screen off) skip the OSD.
    property real quietUntil: 0
    readonly property bool available: device.length > 0 && maximum > 0
    readonly property real value: available ? current / maximum : 0
    // A nested session's shell sees the host's backlight and never writes
    // it: `brightness preview` (shell.qml) shows the OSD there instead.
    readonly property bool writable: Quickshell.env("BUCHHWIN_NESTED") !== "1"

    function refresh() {
        if (!device.length) return
        brightnessFile.reload()
        maxFile.reload()
    }

    function set(ratio) {
        if (!available || !writable) return
        pending = Math.max(0.01, Math.min(1, ratio))
        current = Math.round(pending * maximum)
        debounce.restart()
    }

    // Exact raw value, written at once (the idle dim stage restores the
    // previous brightness unchanged). `quiet` hides the OSD.
    function setRaw(raw, quiet) {
        if (!available || !writable) return
        const target = Math.max(1, Math.min(maximum, Math.round(raw)))
        if (quiet) quietUntil = Date.now() + 1500
        debounce.stop()
        pending = -1
        current = target
        Quickshell.execDetached(["brightnessctl", "-q", "-d", device, "set", String(target)])
    }

    // The brightness keys (`brightness up|down`, a global shortcut from
    // hypr/hyprland.lua): the brightnessctl call the bind used to run itself,
    // then the re-read its `ipc call brightness refresh` tail asked for (the
    // udev monitor below sees the change too - amdgpu does send a change
    // uevent for every write, checked 15.10. - but only after its debounce,
    // and it is what keeps a change made outside the shell in view, so it
    // stays even where the keys re-read). A held key repeats about 25 times a
    // second, and every repeat started sh, brightnessctl and the Quickshell
    // IPC client; now it is brightnessctl alone. Presses that come while one
    // runs are added up and sent as one step when it is done (two presses up
    // are `set 10%+`, up and down cancel), so none is lost and the direction
    // is theirs.
    property int queuedSteps: 0
    function step(direction) {
        const steps = direction > 0 ? 1 : -1
        if (!writable) return
        queuedSteps += steps
        if (!stepProc.running) sendSteps()
    }
    function sendSteps() {
        if (queuedSteps === 0) return
        const steps = queuedSteps
        queuedSteps = 0
        // The device the slider and the OSD read (round 22): without -d the
        // keys changed whichever one brightnessctl picks itself.
        stepProc.command = ["brightnessctl", "-q"].concat(device.length ? ["-d", device] : [])
            .concat(["-e4", "-n2", "set", Math.abs(steps) * 5 + "%" + (steps > 0 ? "+" : "-")])
        stepProc.running = true
    }
    Process {
        id: stepProc
        stderr: ErrorLog { label: "BrightnessService.stepProc" }
        onExited: {
            root.refresh()
            root.sendSteps()
        }
    }

    // Which entry is the backlight: by its type, not the first by name
    // (Backlight.backlightDevice).
    Process {
        stderr: ErrorLog { label: "BrightnessService.process" }
        running: true
        command: ["sh", "-c", "for d in /sys/class/backlight/*; do [ -e \"$d\" ] || continue; "
                  + "t=$(cat \"$d/type\" 2>/dev/null); printf '%s %s\\n' \"${t:-unknown}\" \"${d##*/}\"; done"]
        stdout: StdioCollector { onStreamFinished: root.device = Backlight.backlightDevice(text) }
    }

    FileView {
        id: maxFile
        path: root.device.length ? "/sys/class/backlight/" + root.device + "/max_brightness" : ""
        printErrors: false
        onLoaded: root.maximum = parseInt(text()) || 0
    }

    FileView {
        id: brightnessFile
        path: root.device.length ? "/sys/class/backlight/" + root.device + "/brightness" : ""
        printErrors: false
        onLoaded: if (root.pending < 0) root.current = parseInt(text()) || 0
    }

    Timer {
        id: debounce
        interval: 60
        onTriggered: {
            if (root.pending < 0) return
            Quickshell.execDetached(["brightnessctl", "-q", "-d", root.device, "set", Math.round(root.pending * 100) + "%"])
            root.pending = -1
        }
    }

    // Restarted after a pause if it ever exits, like NetworkService's
    // monitor: without it the slider and the OSD stop following the keys.
    // The pause grows and it gives up after the fifth end in a row (round 22,
    // Watcher.restartDelay; a minute's run counts anew): a broken
    // udevadm started a process every 5 s for the whole session.
    //
    // Only while the laptop panel is on (round 22): at the desk with the
    // panel off it reported nothing all session (backlight events come from
    // the panel's driver). Back with the panel, and a read with it, for a
    // level changed meanwhile.
    readonly property bool panelOn: {
        const name = DisplayService.internalName
        return name.length > 0 && DisplayService.monitors.some(item => item.name === name && !item.disabled)
    }
    readonly property bool monitorWanted: device.length > 0 && panelOn
    onMonitorWantedChanged: if (monitorWanted) refresh()
    property bool monitorPaused: false
    property int monitorFailures: 0
    Process {
        stderr: ErrorLog { label: "BrightnessService.process" }
        running: root.monitorWanted && !root.monitorPaused
        command: Paths.bound(["udevadm", "monitor", "--udev", "--subsystem-match=backlight"])
        stdout: SplitParser {
            onRead: line => { if (line.indexOf("backlight") >= 0) reloadTimer.restart() }
        }
        onRunningChanged: {
            if (running) { monitorHealthy.restart(); return }
            monitorHealthy.stop()
            if (!root.monitorWanted || root.monitorPaused) return
            root.monitorFailures += 1
            const delay = Watcher.restartDelay(root.monitorFailures)
            if (delay < 0) {
                console.warn("buchhwin-shell: BrightnessService: udevadm monitor ended five times in a row; brightness changed outside the shell is not followed")
                return
            }
            root.monitorPaused = true
            monitorRestart.interval = delay
            monitorRestart.restart()
        }
    }
    Timer { id: monitorRestart; onTriggered: root.monitorPaused = false }
    Timer { id: monitorHealthy; interval: 60000; onTriggered: root.monitorFailures = 0 }

    Timer { id: reloadTimer; interval: 50; onTriggered: root.refresh() }
}
