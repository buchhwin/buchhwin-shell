pragma Singleton
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import QtQuick
import qs.theme
import "bluetooth/BluetoothLogic.js" as Logic
import "lock/LockLogic.js" as LockLogic

// BlueZ adapter and devices. Discovery only runs while a page requests it.
Singleton {
    id: root
    readonly property var adapter: Bluetooth.defaultAdapter
    // `!!`, not `!== null`: without an adapter Quickshell hands over undefined as well.
    readonly property bool available: !!adapter
    readonly property bool enabled: available && adapter.enabled
    readonly property var devices: available ? adapter.devices.values : []
    readonly property var connected: devices.filter(device => device.connected)
    readonly property var paired: devices.filter(device => !device.connected && (device.paired || device.bonded))
    // Unnamed devices only advertise their address; they are noise in the list.
    readonly property var nearby: devices.filter(device => !device.connected && !device.paired && !device.bonded
        && device.name && device.name.length && !/^([0-9A-F]{2}[-:]){5}[0-9A-F]{2}$/i.test(device.name))
    readonly property bool discovering: available && adapter.discovering

    readonly property string summary: !available ? "Unavailable"
        : !enabled ? "Off"
        : connected.length === 1 ? connected[0].name
        : connected.length > 1 ? connected.length + " devices connected" : "On"

    readonly property string icon: !enabled ? disabledIcon : connected.length ? "󰂱" : enabledIcon
    readonly property string disabledIcon: "󰂲"
    readonly property string enabledIcon: "󰂯"

    // ---- pairing agent (scripts/bluetooth-agent.py) --------------------------
    // The agent answers BlueZ pairing requests through PairingDialog. Nested test sessions
    // and probes (a config home of their own, LockLogic.sessionIsReal) never register it, so
    // the host desktop keeps its own agent.
    readonly property bool agentAllowed: LockLogic.sessionIsReal(name => Quickshell.env(name))
    // Only while a pairing can come in or is under way (BluetoothLogic.agentWanted): a Python
    // process of about 11 MB that BlueZ asks nothing outside a pairing.
    readonly property bool agentWanted: agentAllowed && available && Logic.agentWanted({
        enabled: enabled, viewers: discoveryViewers, discoverable: enabled && adapter.discoverable,
        grace: pairingGrace.running, pairing: devices.some(device => device.pairing),
        untrusted: devices.some(device => (device.paired || device.bonded) && !device.trusted),
        // A preview (IPC, screenshots) answers nothing and needs no agent.
        asking: (request !== null && request.preview !== true) || queue.length > 0
            || (displayCode !== null && displayCode.preview !== true)
    })
    property bool agentReady: false
    // Crash restarts pause the process through this flag so the `running` binding survives;
    // after five failures the agent stays off.
    property bool agentPaused: false
    property int agentFailures: 0
    // The shell stopped the agent (agentWanted went false while it ran).
    property bool agentStopAsked: false
    onAgentWantedChanged: {
        if (!agentWanted && agentProc.running) agentStopAsked = true
        watchAgentStart()
    }
    // BlueZ refused to register the agent (its "error" line); a new run asks again.
    property bool agentRefused: false
    // Given up on (five crashes, BluetoothLogic.agentGaveUp) or refused: it is not starting.
    readonly property bool agentFailed: agentRefused || Logic.agentGaveUp(agentFailures)
    // Whether a view says "Pairing service is starting …": only once the agent has been
    // wanted and not ready for a while. It is usually ready a fraction of a second after a
    // view opens, and the caption would flicker. Not for an agent that has failed: it would
    // say so for good.
    readonly property bool agentStarting: agentAllowed && enabled && !agentReady && !agentFailed && agentSlow
    property bool agentSlow: false
    function watchAgentStart() {
        if (agentWanted && !agentReady) {
            if (!agentSlow && !agentSlowTimer.running) agentSlowTimer.start()
        } else {
            agentSlowTimer.stop()
            agentSlow = false
        }
    }
    onAgentReadyChanged: watchAgentStart()
    Component.onCompleted: watchAgentStart()
    Timer { id: agentSlowTimer; interval: 1500; onTriggered: root.agentSlow = true }
    property var request: null            // { id, kind, name, passkey, preview }
    property var queue: []
    property var displayCode: null        // { name, passkey, device, … } shown without an answer

    // The request, the queue and the code as the agent's line leaves them
    // (BluetoothLogic.agentLine).
    function handleAgentLine(line) {
        let message = null
        try { message = JSON.parse(line) } catch (error) { return }
        if (!message) return
        if (message.kind === "ready") { agentReady = true; agentRefused = false; agentFailures = 0; return }
        if (message.kind === "error") { agentReady = false; agentRefused = true; return }
        applyAgentStep(Logic.agentLine({ request: request, queue: queue, displayCode: displayCode }, message, pairingStates))
    }

    // Everything set before the dialog opens or closes: closing it declines what is still on
    // screen (PairingDialog).
    function applyAgentStep(step) {
        if (request !== step.request) request = step.request
        if (queue !== step.queue) queue = step.queue
        if (displayCode !== step.displayCode) displayCode = step.displayCode
        if (step.open) PanelService.openOver("pairing")
        else if (step.close) PanelService.close("pairing")
    }

    function showRequest(message) {
        request = message
        PanelService.openOver("pairing")
    }

    function respond(accept, value) {
        if (!request) return
        if (!request.preview && agentProc.running) {
            agentProc.write(JSON.stringify({ id: request.id, accept: accept, value: value || "" }) + "\n")
            // The agent stays for the rest of that pairing (pairingGrace): the answer leaves
            // only on the next turn, while a stop is a signal sent at once and would reach the
            // agent first, cancelling what was just accepted.
            pairingGrace.restart()
        }
        finishRequest()
    }

    function finishRequest() {
        applyAgentStep(Logic.nextRequest({ queue: queue, displayCode: displayCode }))
    }

    // Shows the dialog with sample data; answers never reach BlueZ.
    function previewPairing(kind) {
        const sample = { id: -1, kind: kind, name: "Example device", passkey: "482913", preview: true }
        if (kind === "display") {
            displayCode = { name: sample.name, passkey: sample.passkey, preview: true }
            PanelService.openOver("pairing")
        } else {
            showRequest(sample)
        }
    }

    Process {
        id: agentProc
        stderr: ErrorLog { label: "BluetoothService.agentProc" }
        running: root.agentWanted && !root.agentPaused
        command: [Paths.script("bluetooth-agent.py")]
        stdinEnabled: true
        stdout: SplitParser { onRead: data => root.handleAgentLine(data) }
        onRunningChanged: {
            if (running) { root.agentReady = false; root.agentRefused = false; return }
            root.agentReady = false
            if (root.request && !root.request.preview) root.finishRequest()
            // Switching Bluetooth off, or the last view closing, stops the agent too: that is
            // no crash and arms no backoff (BluetoothLogic.agentStopped).
            const asked = root.agentStopAsked
            root.agentStopAsked = false
            const stop = Logic.agentStopped(root.agentFailures, root.agentWanted, root.agentPaused, asked)
            if (!stop) return
            root.agentFailures = stop.failures
            if (stop.retryIn < 0) return
            root.agentPaused = true
            agentRestart.interval = Math.max(1, stop.retryIn)
            agentRestart.restart()
        }
    }
    Timer {
        id: agentRestart
        onTriggered: root.agentPaused = false
    }

    function setEnabled(value) { if (available) adapter.enabled = value }

    // ---- discovery ----------------------------------------------------------
    // Counted, not switched (BluetoothLogic.discoveryStep): every view that lists nearby
    // devices asks for discovery while on screen and lets go when it leaves, in pairs, so the
    // last one out cannot end another's search. Settings' "Stop searching" is a false of its
    // own.
    property int discoveryViewers: 0

    function setDiscovering(value) {
        const step = Logic.discoveryStep(discoveryViewers, value, enabled,
                                         available && adapter.discovering)
        discoveryViewers = step.viewers
        if (step.start !== null) adapter.discovering = step.start
    }

    // An adapter switched on, or appearing, while a view is open starts searching. Only ever a
    // start: one already searching for someone else (bluetoothctl) is not this shell's to stop.
    onEnabledChanged: if (enabled && discoveryViewers > 0 && !adapter.discovering) adapter.discovering = true

    function setDiscoverable(value) { if (enabled) adapter.discoverable = value }
    function toggleConnection(device) {
        if (!device) return
        if (device.connected) device.disconnect()
        else if (device.paired || device.bonded) device.connect()
        else {
            pairingStarted = Logic.startPairing(pairingStarted, device.address)
            pairingGrace.restart()
            device.pair()
        }
    }

    // ---- after a pairing ------------------------------------------------------
    // Every listed device's pairing state in one list, so one handler hears any change
    // (BluetoothLogic.afterPairing, displayStep).
    readonly property var pairingStates: devices.map(device => ({
        address: device.address, path: device.dbusPath, paired: device.paired || device.bonded,
        pairing: device.pairing, connected: device.connected, trusted: device.trusted
    }))
    // Pairings this shell started, by address, until they are over.
    property var pairingStarted: ({})
    onPairingStatesChanged: settlePairing(true)

    // A pairing this shell started is trusted and connected once paired; a code on screen goes
    // once its device has paired.
    function settlePairing(grace) {
        if (Object.keys(pairingStarted).length) {
            const step = Logic.afterPairing(pairingStarted, pairingStates, grace)
            pairingStarted = step.started
            for (const address of step.trust) {
                const device = devices.find(item => String(item.address || "").toUpperCase() === address)
                if (!device) continue
                if (!device.trusted) device.trusted = true
                if (!device.connected) device.connect()
            }
        }
        if (displayCode && displayCode.device) {
            const shown = Logic.displayStep(displayCode, pairingStates)
            if (shown.done) {
                displayCode = null
                if (!request) PanelService.close("pairing")
            } else if (shown.display !== displayCode) {
                displayCode = shown.display
            }
        }
    }

    // How long a pairing this shell started may take: the agent stays up for it, and a pairing
    // never seen is forgotten after. An answer to the agent (respond) starts it again.
    Timer {
        id: pairingGrace
        interval: 90000
        onTriggered: root.settlePairing(false)
    }
    function forget(device) { if (device) device.forget() }

    function deviceIcon(device) {
        const icon = device ? (device.icon || "") : ""
        if (icon.includes("headset") || icon.includes("headphone")) return "󰋋"
        if (icon.includes("audio")) return "󰓃"
        if (icon.includes("keyboard")) return "󰌌"
        if (icon.includes("mouse")) return "󰍽"
        if (icon.includes("phone")) return "󰄜"
        if (icon.includes("gaming") || icon.includes("joystick")) return "󰊴"
        if (icon.includes("computer")) return Icons.computer
        return "󰂯"
    }

    function deviceStatus(device) {
        if (!device) return ""
        if (device.pairing) return "Pairing …"
        const percent = device.batteryAvailable ? Math.round(device.battery * 100) : -1
        // A low one says so in words: the line is the same ink either way.
        const battery = percent < 0 ? "" : Logic.lowBattery(percent) ? " · Battery low, " + percent + "%" : " · " + percent + "%"
        if (device.connected) return "Connected" + battery
        if (device.paired || device.bonded) return "Paired"
        return "Nearby"
    }
}
