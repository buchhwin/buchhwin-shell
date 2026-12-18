pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "brightness/BacklightLogic.js" as Backlight
import "model/WatcherLogic.js" as Watcher

// Backlight brightness: read from sysfs, written through brightnessctl with a short debounce.
// Hardware key changes arrive as udev events.
Singleton {
    id: root
    property string device: ""
    property int maximum: 0
    property int current: 0
    property real pending: -1
    // Changes made by the shell itself (dim before screen off) skip the OSD.
    property real quietUntil: 0
    readonly property bool available: device.length > 0 && maximum > 0
    // On the keys' curve (Backlight.levelOf), not current / maximum: a key press moves it by
    // its 5 %, and the slider set to half is what half reads on the keys.
    readonly property real value: available ? Backlight.levelOf(current, maximum) : 0
    // A nested session's shell sees the host's backlight and never writes it: `brightness
    // preview` shows the OSD there instead.
    readonly property bool writable: Quickshell.env("BUCHHWIN_NESTED") !== "1"

    // The level only: max_brightness is the device's own and never changes, and its FileView
    // reads it when the device is set.
    function refresh() {
        if (!device.length) return
        brightnessFile.reload()
    }

    // `ratio` is a level on the keys' curve (`value`). Written as the raw value it stands for
    // (setRaw's way): a percentage brightnessctl rounds would move the level again at the
    // next read.
    function set(ratio) {
        if (!available || !writable || panelOff) return
        pending = Math.max(0.01, Math.min(1, ratio))
        current = Backlight.rawForLevel(pending, maximum)
        debounce.restart()
    }

    // Exact raw value, written at once (the idle dim stage restores the previous brightness
    // unchanged). `quiet` hides the OSD.
    function setRaw(raw, quiet) {
        if (!available || !writable) return
        const target = Math.max(1, Math.min(maximum, Math.round(raw)))
        if (quiet) quietUntil = Date.now() + 1500
        debounce.stop()
        pending = -1
        current = target
        Quickshell.execDetached(["brightnessctl", "-q", "-d", device, "set", String(target)])
    }

    // The brightness keys (`brightness up|down`, a global shortcut from hypr/hyprland.lua):
    // brightnessctl alone per press, then a re-read (the udev monitor sees it too, but only
    // after its debounce). A held key repeats ~25 times a second: presses that come while one
    // runs are added up and sent as one step when it is done (up and down cancel), so none is
    // lost.
    // Not while the laptop panel is switched off (the lid shut at a desk): the keys would
    // change a backlight nobody sees and show its OSD on the screen that did not change.
    property int queuedSteps: 0
    function step(direction) {
        if (!writable || panelOff) return
        queue(direction > 0 ? 1 : -1)
    }
    // `direction` 0: what was held while the last run went (Backlight.queueStep).
    function queue(direction) {
        const next = Backlight.queueStep(queuedSteps, direction, stepProc.running)
        queuedSteps = next.held
        if (next.send === 0) return
        // The device the slider and the OSD read: without -d brightnessctl picks its own.
        stepProc.command = Backlight.stepCommand(device, next.send)
        stepProc.running = true
    }
    Process {
        id: stepProc
        stderr: ErrorLog { label: "BrightnessService.stepProc" }
        onExited: {
            root.refresh()
            root.queue(0)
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
            Quickshell.execDetached(["brightnessctl", "-q", "-d", root.device, "set", String(Backlight.rawForLevel(root.pending, root.maximum))])
            root.pending = -1
        }
    }

    // Restarted after a growing pause if it ever exits, giving up after the fifth end in a row
    // (Watcher.restartDelay; a minute's run counts anew): without it the slider and the OSD
    // stop following the keys. Only while the laptop panel is on (backlight events come from
    // its driver); back with the panel, and a read with it.
    readonly property bool panelOn: {
        const name = DisplayService.internalName
        return name.length > 0 && DisplayService.monitors.some(item => item.name === name && !item.disabled)
    }
    // Off rather than not on: a panel the shell does not know (no laptop, a monitor's own
    // backlight) is not a reason to drop the keys.
    readonly property bool panelOff: DisplayService.internalName.length > 0 && !panelOn
    readonly property bool monitorWanted: device.length > 0 && panelOn
    onMonitorWantedChanged: if (monitorWanted) refresh()
    property bool monitorPaused: false
    property int monitorFailures: 0
    Process {
        stderr: ErrorLog { label: "BrightnessService.monitor" }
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
