pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.theme
import "power/DimLogic.js" as DimLogic
import "power/StayAwakeLogic.js" as StayAwakeLogic
import "lock/LockLogic.js" as LockLogic
import "display/DisplayLogic.js" as DisplayLogic
import "power/LidLogic.js" as LidLogic
import "model/WatcherLogic.js" as Watcher

// Idle and lid behaviour for the session: screen off, lock and suspend after inactivity
// (Wayland idle-notify, respecting inhibiting apps such as video players), "stay awake",
// locking before sleep and what closing the lid does. Nested test sessions never start the
// system-wide inhibitor or the before-sleep lock.
Singleton {
    id: root

    // Times, dimming and the lid action come from the active power source (battery or
    // charger) and change as soon as it is plugged or unplugged.
    readonly property int screenOffMinutes: PowerService.current("screenOffMinutes")
    readonly property int lockMinutes: PowerService.current("lockMinutes")
    readonly property int suspendMinutes: PowerService.current("suspendMinutes")
    readonly property bool lockBeforeSleep: SettingsService.value("power.lockBeforeSleep")
    readonly property string lidAction: PowerService.current("lidAction")
    property bool screenOff: false
    // What only shows something waits while the screens are off, as under the lock.
    onScreenOffChanged: LockStateService.screensOff = screenOff

    // ---- Stay awake --------------------------------------------------------
    // Screen off, lock and sleep paused. `stayAwake` is the plain switch: set to true it
    // holds until turned off. holdAwake() starts a hold that ends by itself - after an hour,
    // or when the charger is unplugged (StayAwakeLogic) - and a shell restart ends any. The
    // clock's hints and the notch's status show it while it runs.
    property bool stayAwake: false
    // "off", "1h", "unplug" or "manual"; `stayAwakeUntil` is the hour's end (ms since the
    // epoch), `stayAwakeNow` the last time the timer looked.
    property string stayAwakeMode: "off"
    property double stayAwakeUntil: 0
    property double stayAwakeNow: 0
    readonly property string stayAwakeIcon: Icons.stayAwake
    // What a quick switch starts: the way the last hold chosen from a list ended
    // (power.stayAwakeLimit), an hour until there is one.
    readonly property string stayAwakeLimit: StayAwakeLogic.normalLimit(SettingsService.value("power.stayAwakeLimit"))
    readonly property string stayAwakeSubtitle: StayAwakeLogic.subtitle(stayAwakeMode, stayAwakeUntil, stayAwakeNow)

    function stayAwakeContext(now) {
        return { now: now, hasBattery: PowerService.hasBattery, onBattery: PowerService.onBattery }
    }
    // Whether a choice can be made now ("until unplugged" needs a charger in).
    function stayAwakeOffered(mode) {
        return StayAwakeLogic.offered(mode, stayAwakeContext(Date.now()))
    }

    // Starts or ends a hold; false for a mode that cannot start now.
    function holdAwake(mode) {
        if (lockProcess) return false
        const now = Date.now()
        const hold = StayAwakeLogic.start(mode, stayAwakeContext(now))
        if (!hold) return false
        stayAwakeMode = hold.mode
        stayAwakeUntil = hold.until
        stayAwakeNow = now
        stayAwake = hold.mode !== "off"
        armStayAwake()
        return true
    }
    // A hold chosen from a list (the control center, Settings): the next quick switch ends the
    // same way.
    function chooseStayAwake(mode) {
        if (!holdAwake(mode)) return false
        if (mode !== "off" && SettingsService.defaultOf("power.stayAwakeLimit") !== undefined)
            SettingsService.set("power.stayAwakeLimit", mode)
        return true
    }
    // A quick switch: off, or on the way the last choice ended.
    function toggleStayAwake() {
        return holdAwake(stayAwake ? "off" : StayAwakeLogic.quickMode(stayAwakeLimit, stayAwakeContext(Date.now())))
    }

    // Whoever sets `stayAwake` itself gets what the switch always meant.
    onStayAwakeChanged: {
        if (stayAwake && stayAwakeMode === "off") {
            stayAwakeMode = "manual"
            stayAwakeUntil = 0
        } else if (!stayAwake && stayAwakeMode !== "off") {
            stayAwakeMode = "off"
            stayAwakeUntil = 0
        }
        armStayAwake()
    }

    // One timer, only while an hour runs: it wakes at each whole minute left and at the end.
    // The end is the wall clock's, and a resume asks again at once (WallClock.jumped).
    function armStayAwake() {
        if (stayAwakeMode !== "1h") {
            stayAwakeTimer.stop()
            return
        }
        const now = Date.now()
        stayAwakeNow = now
        if (StayAwakeLogic.ended({ mode: stayAwakeMode, until: stayAwakeUntil }, stayAwakeContext(now))) {
            holdAwake("off")
            return
        }
        stayAwakeTimer.interval = StayAwakeLogic.nextCheck(stayAwakeUntil, now)
        stayAwakeTimer.restart()
    }
    Timer {
        id: stayAwakeTimer
        onTriggered: root.armStayAwake()
    }
    Connections {
        target: WallClock
        enabled: root.stayAwakeMode === "1h"
        function onJumped() { root.armStayAwake() }
    }
    // "Until the charger is unplugged": read only while that hold runs. It ends a moment after
    // the unplug, not inside the change, which would be a binding loop on this very binding.
    readonly property bool stayAwakeUnplugged: stayAwakeMode === "unplug"
        && StayAwakeLogic.ended({ mode: "unplug" }, stayAwakeContext(0))
    onStayAwakeUnpluggedChanged: if (stayAwakeUnplugged) Qt.callLater(root.endUnpluggedHold)
    function endUnpluggedHold() {
        if (stayAwakeUnplugged) holdAwake("off")
    }

    // The lock process (lock.qml) is never the session: everything below is the shell's, and a
    // second copy there would disable the laptop panel when the lock starts with the lid shut.
    readonly property bool lockProcess: LockLogic.lockProcess(Quickshell)
    readonly property bool realSession: !lockProcess && LockLogic.sessionIsReal(name => Quickshell.env(name))

    function setScreen(on) {
        screenOff = !on
        // The saved backlight value returns right before the panel wakes; the backlight is
        // never written while the panel is off.
        if (on) dimEvent("screenOn")
        // A closed laptop panel kept dark by dpms goes back off in the same request as the
        // global "dpms on": separate hyprctl runs keep no order, and the panel could stay lit
        // under the lid.
        const panel = on ? DisplayService.lidPanelOff : ""
        if (panel.length)
            HyprCompat.dispatchInOrder([HyprCompat.commands.dpms(true), HyprCompat.commands.dpms(false, panel)])
        else
            HyprCompat.dispatch(HyprCompat.commands.dpms(on))
        if (on && lidUndockPending) undockCheck.restart()
    }
    // A new shell wakes the screens once: one restarted while they were off for idleness (a
    // deploy while away, a crash) has an idle monitor that never turns idle while input comes,
    // so only this brings them back. The idle and locked monitors count afresh from here.
    Component.onCompleted: if (!lockProcess) setScreen(true)

    // Dim stage: 30 s before screen off the backlight drops to 30 % of its value; the exact raw
    // value comes back on activity, screen on, or dimming switched off. Real session only, so
    // nested tests never touch the host backlight.
    readonly property bool dimBeforeScreenOff: PowerService.current("dimBeforeScreenOff")
    readonly property bool dimAllowed: realSession && dimBeforeScreenOff && !stayAwake && screenOffMinutes > 0
        && BrightnessService.available
    property var dimState: ({ dimmed: false, saved: 0 })
    property string dimDevice: ""

    function dimEvent(event) {
        if (!dimState.dimmed && event !== "idle") return
        const result = DimLogic.next(dimState, event, {
            allowed: dimAllowed, current: BrightnessService.current,
            maximum: BrightnessService.maximum, screenOff: screenOff
        })
        dimState = result.state
        if (result.state.dimmed) dimDevice = BrightnessService.device
        if (result.write > 0) BrightnessService.setRaw(result.write, true)
    }

    onDimAllowedChanged: if (!dimAllowed) dimEvent("disabled")
    // A shell reload while dimmed must not leave the screen dark.
    Component.onDestruction: {
        if (dimState.dimmed && dimState.saved > 0 && dimDevice.length)
            Quickshell.execDetached(["brightnessctl", "-q", "-d", dimDevice, "set", String(dimState.saved)])
    }

    // Called by the Hyprland lid switch bindings (hypr/hyprland.lua). All four actions are
    // the shell's, suspend included: logind re-reads the lid when a session appears, so
    // handing suspend back to it suspended a login with the lid shut.
    // Suspend waits for the lid to stay shut a moment: a lid shut and opened again at once is
    // a hand carrying the laptop off a dock, and a suspend with the lid open cannot be woken
    // by opening it. Lock and screen act at once. At a desk the panel goes off and nothing
    // suspends (DisplayLogic.lidClose); the delay asks again, so a dock plugged in within it
    // keeps the laptop awake.
    property bool lidShut: false
    // Another screen on beside the laptop panel.
    readonly property bool docked: DisplayLogic.lidPlan(DisplayService.monitors, DisplayService.internalName) === "disable"
    function lidSteps() {
        return DisplayLogic.lidClose(lidAction, DisplayService.monitors, DisplayService.internalName)
    }
    function lidClosed() {
        lidShut = true
        const steps = lidSteps()
        if (steps.panel) DisplayService.setLidClosed(true)
        if (steps.lock) SessionService.run("lock")
        if (steps.suspend) {
            lidSuspendDelay.interval = 2000
            lidSuspendDelay.restart()
        }
    }
    function lidOpened() {
        lidShut = false
        lidSuspendDelay.stop()
        lidUndockPending = false
        undockCheck.stop()
        DisplayService.setLidClosed(false)
    }
    // Docked or undocked with the lid shut (LidLogic.dockChange): plugged in, the panel goes
    // off; unplugged, the lid action applies as if the lid had just closed. The longer wait
    // covers a slow dock. Undocked while the screens are off for idleness, it waits instead:
    // some docks drop their screens then. The charger going too, or the screens back on with
    // still no dock a moment later, says the laptop really left (LidLogic.undockSettles).
    property bool lidUndockPending: false
    onDockedChanged: {
        if (lockProcess) return
        const change = LidLogic.dockChange(lidShut, docked, screenOff)
        lidUndockPending = change === "wait"
        if (change !== "wait") undockCheck.stop()
        if (change === "panel") {
            lidSuspendDelay.stop()
            DisplayService.setLidClosed(true)
        } else if (change === "apply") {
            undocked()
        }
    }
    function undocked() {
        lidUndockPending = false
        const steps = lidSteps()
        if (steps.lock) SessionService.run("lock")
        if (steps.suspend) {
            lidSuspendDelay.interval = 5000
            lidSuspendDelay.restart()
        }
    }
    function undockState() {
        return { lidShut: lidShut, docked: docked, onBattery: PowerService.onBattery, screenOff: screenOff }
    }
    Connections {
        target: PowerService
        enabled: root.lidUndockPending
        function onOnBatteryChanged() { if (LidLogic.undockSettles("battery", root.undockState())) root.undocked() }
    }
    Timer {
        id: undockCheck
        interval: 5000
        onTriggered: if (root.lidUndockPending && LidLogic.undockSettles("screens", root.undockState())) root.undocked()
    }
    Timer {
        id: lidSuspendDelay
        interval: 2000
        onTriggered: {
            const steps = root.lidSteps()
            if (steps.suspend) SessionService.run("suspend")
            else if (steps.panel) DisplayService.setLidClosed(true)
        }
    }

    // What a lid switch never says: that it was already shut when the session started
    // (`bindl` is an edge). Only the display half is applied from this, never the action: a
    // laptop booting docked and shut must not suspend or lock itself.
    Process {
        id: lidAtStart
        stderr: ErrorLog { label: "IdleService.lidAtStart" }
        running: root.realSession
        command: ["busctl", "--system", "--timeout=2", "get-property", "org.freedesktop.UPower",
                  "/org/freedesktop/UPower", "org.freedesktop.UPower", "LidIsClosed"]
        // The output may arrive before or after the exit; judged once both are in.
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        function finish() {
            if (!outputDone || exitCode < 0) return
            // Open, or no answer: DisplayService stops holding the laptop panel off for the
            // startup apply (DisplayService.lidKnown).
            if (LockLogic.parseLidClosed(output, exitCode)) {
                root.lidShut = true
                DisplayService.setLidClosed(true)
            } else {
                DisplayService.lidChecked()
            }
        }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        stdout: StdioCollector { onStreamFinished: { lidAtStart.output = text; lidAtStart.outputDone = true; lidAtStart.finish() } }
        onExited: code => { exitCode = code; finish() }
    }

    // A wake with the lid still shut (in a bag: USB, Bluetooth, the charger) has no lid edge,
    // and logind leaves the lid to the shell: the lid's sleep applies again once UPower says
    // the lid is still shut (LidLogic.resumeSleeps), after the usual 2 s, which a lid opened
    // right after the wake cancels.
    function resumed() {
        if (!lidShut || lidAfterResume.running) return
        lidAfterResume.running = true
    }
    Process {
        id: lidAfterResume
        stderr: ErrorLog { label: "IdleService.lidAfterResume" }
        command: ["busctl", "--system", "--timeout=2", "get-property", "org.freedesktop.UPower",
                  "/org/freedesktop/UPower", "org.freedesktop.UPower", "LidIsClosed"]
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        function finish() {
            if (!outputDone || exitCode < 0) return
            if (!LidLogic.resumeSleeps(root.lidShut, LockLogic.parseLidClosed(output, exitCode), root.lidSteps())) return
            lidSuspendDelay.interval = 2000
            lidSuspendDelay.restart()
        }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        stdout: StdioCollector { onStreamFinished: { lidAfterResume.output = text; lidAfterResume.outputDone = true; lidAfterResume.finish() } }
        onExited: code => { exitCode = code; finish() }
    }

    // Screen off and lock also run in nested test sessions, but never in the lock process:
    // the shell's own monitors keep working while it is locked.
    IdleMonitor {
        enabled: !root.lockProcess && !root.stayAwake && root.screenOffMinutes > 0
        timeout: Math.max(1, root.screenOffMinutes) * 60
        respectInhibitors: true
        onIsIdleChanged: root.setScreen(!isIdle)
    }

    IdleMonitor {
        id: dimMonitor
        enabled: root.dimAllowed
        timeout: Math.max(1, DimLogic.dimTimeout(root.screenOffMinutes))
        respectInhibitors: true
        onIsIdleChanged: {
            if (!isIdle) {
                dimDelay.stop()
                root.dimEvent("active")
                return
            }
            // Re-read the backlight first: the udev monitor sees an outside change only after
            // its debounce, and the dim starts from the value now.
            BrightnessService.refresh()
            dimDelay.restart()
        }
    }
    Timer {
        id: dimDelay
        interval: 250
        onTriggered: if (dimMonitor.isIdle && !root.screenOff) root.dimEvent("idle")
    }

    // Not while locked: a second lock request would only find the first.
    IdleMonitor {
        enabled: !root.lockProcess && !root.stayAwake && root.lockMinutes > 0 && !root.locked
        timeout: Math.max(1, root.lockMinutes) * 60
        respectInhibitors: true
        onIsIdleChanged: if (isIdle) SessionService.run("lock")
    }

    // The screen off soon after locking (0 is never, the default), so a locked laptop on the
    // charger with screen-off at "Never" does not stay lit. Counted from the lock: an idle
    // monitor starts counting when enabled, and this one is enabled while locked.
    readonly property int lockedScreenOffMinutes: Math.max(0, Number(PowerService.current("lockedScreenOffMinutes")) || 0)
    readonly property bool locked: LockStateService.locked
    property bool lockedOff: false
    IdleMonitor {
        enabled: !root.lockProcess && !root.stayAwake && root.locked && root.lockedScreenOffMinutes > 0
        timeout: Math.max(1, root.lockedScreenOffMinutes) * 60
        respectInhibitors: true
        onIsIdleChanged: {
            if (isIdle && !root.screenOff) {
                root.lockedOff = true
                root.setScreen(false)
            } else if (!isIdle && root.lockedOff) {
                root.lockedOff = false
                root.setScreen(true)
            }
        }
    }

    IdleMonitor {
        enabled: root.realSession && !root.stayAwake && root.suspendMinutes > 0
        timeout: Math.max(1, root.suspendMinutes) * 60
        respectInhibitors: true
        onIsIdleChanged: if (isIdle) SessionService.run("suspend")
    }

    // Lock before any suspend (menu, idle, lid, power key): swayidle holds a logind delay
    // inhibitor so the lock screen is up before the system sleeps. A crashed helper restarts
    // after a growing pause (toggling `paused` keeps the `running` binding intact), and a
    // minute's run counts as healthy again. swayidle runs its command through sh, hence the
    // quoted path.
    property bool beforeSleepPaused: false
    property int beforeSleepFailures: 0
    Process {
        id: beforeSleep
        stderr: ErrorLog { label: "IdleService.beforeSleep" }
        running: root.realSession && root.lockBeforeSleep && !root.beforeSleepPaused
        // After a resume every SystemClock is re-armed at once (WallClock.qml); without this
        // WallClock's own minute check finds the jump within a minute.
        command: Paths.bound(["swayidle", "-w", "before-sleep", "'" + Paths.script("session-action.sh").replace(/'/g, "'\\''") + "' lock",
                              "after-resume", "echo resumed"])
        stdout: SplitParser {
            onRead: data => {
                if (data.trim() !== "resumed") return
                WallClock.kick()
                root.resumed()
            }
        }
        onRunningChanged: {
            if (running) { beforeSleepHealthy.restart(); return }
            beforeSleepHealthy.stop()
            if (!root.realSession || !root.lockBeforeSleep || root.beforeSleepPaused) return
            root.beforeSleepFailures += 1
            if (root.beforeSleepFailures > 5) return
            root.beforeSleepPaused = true
            restartBeforeSleep.interval = 5000 * Math.pow(2, root.beforeSleepFailures - 1)
            restartBeforeSleep.restart()
        }
    }
    Timer {
        id: restartBeforeSleep
        onTriggered: root.beforeSleepPaused = false
    }
    Timer { id: beforeSleepHealthy; interval: 60000; onTriggered: root.beforeSleepFailures = 0 }

    // Keep logind's hands off the lid always: the shell handles every action itself. The
    // moment before the shell runs is covered only by /etc/systemd/logind.conf.d/
    // 50-buchhwin.conf (install/system-install.sh --lid). Taken again after a pause if it
    // ever ends (logind restarted, the inhibitor killed); the inner `sleep` is bound too. The
    // pause grows like the other watchers' (Watcher.restartDelay), but this one never gives
    // up: after the fifth end in a row it tries every five minutes.
    property bool lidInhibitPaused: false
    property int lidInhibitFailures: 0
    Process {
        stderr: ErrorLog { label: "IdleService.process" }
        running: root.realSession && !root.lidInhibitPaused
        command: Paths.bound(["systemd-inhibit", "--what=handle-lid-switch", "--who=buchhwin-shell",
                  "--why=Lid setting in buchhwin-shell", "--mode=block"].concat(Paths.bound(["sleep", "infinity"])))
        onRunningChanged: {
            if (running) { lidInhibitHealthy.restart(); return }
            lidInhibitHealthy.stop()
            if (!root.realSession || root.lidInhibitPaused) return
            root.lidInhibitFailures += 1
            const delay = Watcher.restartDelay(root.lidInhibitFailures)
            root.lidInhibitPaused = true
            lidInhibitRestart.interval = delay < 0 ? 300000 : delay
            lidInhibitRestart.restart()
        }
    }
    Timer { id: lidInhibitRestart; onTriggered: root.lidInhibitPaused = false }
    Timer { id: lidInhibitHealthy; interval: 60000; onTriggered: root.lidInhibitFailures = 0 }
}
