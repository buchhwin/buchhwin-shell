pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import "hypr/HyprCommands.js" as Commands

// Runs Hyprland actions in the syntax of the active configuration: legacy `dispatch`/
// `keyword` for a legacy config, Lua `dispatch`/`eval` for hyprland.lua (Hyprland 0.57+). The
// dialect is detected at startup with `hyprctl eval`, which only the Lua config manager
// accepts; commands issued before that are queued.
// A failed probe is not an answer: guessing "legacy" for a compositor that is merely not
// reachable yet would silently drop every option for the whole session. So only a reachable
// compositor settles the question; an unreachable one is asked again.
Singleton {
    id: root

    property bool detected: false
    property bool lua: false
    property var queue: []
    // For session-check.sh: which dialect the shell settled on, or that it never managed to
    // ask.
    readonly property string dialect: !detected ? "unknown" : lua ? "lua" : "legacy"
    property int probes: 0
    // Enough to cover a compositor slow to come up, few enough that an absent Hyprland stops
    // being asked. Everything for the compositor is queued until then anyway.
    readonly property int maxProbes: 10

    readonly property var commands: ({
        options: Commands.options, monitor: Commands.monitor, combine: Commands.combine,
        workspace: Commands.workspace, focusMonitor: Commands.focusMonitor, focusWindow: Commands.focusWindow, moveWindowSilent: Commands.moveWindowSilent,
        moveActiveSilent: Commands.moveActiveSilent, workspaceRule: Commands.workspaceRule,
        withDispatches: Commands.withDispatches,
        moveWorkspaceToMonitor: Commands.moveWorkspaceToMonitor,
        moveActive: Commands.moveActive, toggleFloating: Commands.toggleFloating,
        resizeExact: Commands.resizeExact, moveExact: Commands.moveExact,
        submap: Commands.submap,
        closeWindow: Commands.closeWindow, dpms: Commands.dpms
    })

    function run(kind, command) {
        if (!detected) {
            queue = queue.concat([{ kind: kind, command: command }])
            return
        }
        if (kind === "dispatch") Quickshell.execDetached(["hyprctl", "dispatch", lua ? command.lua : command.legacy])
        else if (lua) Quickshell.execDetached(["hyprctl", "eval", command.lua])
        else {
            // Empty values go after the batch as real empty arguments.
            const empty = (command.legacyEmpty || []).map(key => "hyprctl keyword " + key + " ''").join(" && ")
            const script = (command.legacy.length ? "hyprctl --batch \"$1\" >/dev/null" : "true") + (empty.length ? " && " + empty : "")
            Quickshell.execDetached(["sh", "-c", script, "sh", command.legacy])
        }
    }

    // A dispatcher from `commands` (workspace, focusWindow, …).
    function dispatch(command) { run("dispatch", command) }
    // Several, one after the other in one request (Commands.dispatchBatch): separate `hyprctl`
    // runs are not promised to arrive in order, and a `sh` loop costs ~10 ms of CPU per step.
    function dispatchInOrder(list) {
        if (!list.length) return
        // Queued as one: steps queued one by one would run as separate hyprctl runs, in no
        // promised order.
        if (!detected) { queue = queue.concat([{ kind: "batch", command: list.slice() }]); return }
        const batch = Commands.dispatchBatch(list)
        if (lua) Quickshell.execDetached(["hyprctl", "eval", batch.lua])
        else Quickshell.execDetached(["hyprctl", "--batch", batch.legacy])
    }
    // Configuration changes (options, monitor, env or a combination).
    function configure(command) { run("config", command) }
    function setOptions(map) { configure(Commands.options(map)) }

    // The legacy dialect was a guess (the compositor never answered): the first event from it
    // asks again, and a Lua answer switches over. Services hear it as a config reload
    // (HyprlandService), since what they sent in the wrong dialect went nowhere.
    property bool guessed: false
    function settle(answer) {
        if (root.detected) {
            if (root.guessed && answer !== "unreachable") {
                root.guessed = false
                if (answer === "ok") {
                    console.warn("HyprCompat: Hyprland answered after all; using the Lua dialect")
                    root.lua = true
                }
            }
            return
        }
        // "unreachable" is the probe saying it could not ask, not Hyprland saying no.
        if (answer === "unreachable") {
            if (root.probes < root.maxProbes) { retry.restart(); return }
            console.warn("HyprCompat: Hyprland never answered after " + root.probes
                         + " probes; falling back to the legacy dialect")
            root.guessed = true
        }
        root.lua = answer === "ok"
        root.detected = true
        const pending = root.queue
        root.queue = []
        for (const item of pending) {
            if (item.kind === "batch") root.dispatchInOrder(item.command)
            else root.run(item.kind, item.command)
        }
    }

    Connections {
        target: root.guessed ? Hyprland : null
        function onRawEvent(event) { if (!probe.running) probe.running = true }
    }

    Timer {
        id: retry
        interval: 200
        onTriggered: probe.running = true
    }

    Process {
        id: probe
        stderr: ErrorLog { label: "HyprCompat.process" }
        running: true
        // Three answers: "unreachable" when hyprctl cannot reach the compositor, "ok" from a
        // Lua config manager, anything else from a legacy one (which rejects `eval`).
        command: ["sh", "-c",
                  "hyprctl version >/dev/null 2>&1 || { echo unreachable; exit 0; }; hyprctl eval 'return 1' 2>/dev/null"]
        onRunningChanged: if (running) root.probes += 1
        stdout: StdioCollector {
            onStreamFinished: root.settle(text.trim())
        }
    }
}
