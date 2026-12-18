pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "color/ColorLogic.js" as Logic

// Picking a colour off the screen (Super+Shift+C).
// The screen is frozen once into `$XDG_RUNTIME_DIR` and the overlay shows those frames: a live
// screen and a sampled capture drift apart as soon as anything animates. `scripts/
// color-picker.py` holds the frames open and answers a coordinate with a hex colour, one
// process for all samples. The frames are screenshots, so the helper removes them as it ends
// (`close()` stops it), and a quick reopen waits for that (`startQueued`).
// The history is a comma string in settings.json: SettingsService turns a stored array into
// {"0": ...} on the next write.
Singleton {
    id: root

    readonly property string captureDir: Paths.runtimeDir + "/color-picker"
    property bool active: false
    property bool ready: false
    // [{ name, x, y, width, height, file }] - the frozen frames, in global compositor
    // coordinates.
    property var frames: []
    // The colour under the pointer right now, and the point it was read at.
    property string hovered: ""
    property real pointerX: 0
    property real pointerY: 0
    // Points asked and not answered yet, and a pick waiting for the last answer: a click or
    // Enter samples and picks in one turn, and the answer for that point comes later.
    property int unanswered: 0
    property bool pickPending: false
    // Counts the opens, so each session's frames are new images to Qt's cache (the files keep
    // their names).
    property int session: 0

    readonly property var history: Logic.parseHistory(SettingsService.value("colorPicker.history"))

    // A close() and a quick open() meet the last helper still going down: `running = true`
    // does nothing then, and that run's exit would close the new session, so the start waits.
    property bool startQueued: false

    function open() {
        if (active) return
        hovered = ""
        frames = []
        ready = false
        unanswered = 0
        pickPending = false
        session += 1
        active = true
        if (helper.running) startQueued = true
        else helper.running = true
    }

    function close() {
        active = false
        startQueued = false
        ready = false
        frames = []
        hovered = ""
        unanswered = 0
        pickPending = false
        helper.running = false
    }

    // Where the pointer is, in global compositor coordinates; the helper answers on its own
    // line.
    function sample(x, y) {
        pointerX = x
        pointerY = y
        if (!ready || !helper.running) return
        unanswered += 1
        helper.write(Math.round(x) + " " + Math.round(y) + "\n")
    }

    // Take the colour under the pointer: to the clipboard and the front of the history, and
    // the overlay closes.
    function pick() {
        if (unanswered > 0) {
            pickPending = true
            return
        }
        pickPending = false
        const colour = hovered
        if (!colour.length) return
        Quickshell.execDetached(["wl-copy", "--", colour])
        SettingsService.set("colorPicker.history", Logic.addToHistory(history, colour))
        close()
    }

    function clearHistory() { SettingsService.set("colorPicker.history", "") }
    function copy(colour) {
        if (Logic.isColour(colour)) Quickshell.execDetached(["wl-copy", "--", colour])
    }

    Process {
        id: helper
        command: [Paths.script("color-picker.py"), "capture", root.captureDir]
        // The coordinates go in on stdin; without it the helper reads EOF right after the
        // frames and exits, and the overlay with it.
        stdinEnabled: true
        stderr: ErrorLog { label: "ColorPickerService.helper" }
        stdout: SplitParser {
            onRead: data => {
                // Lines from a run that is going down belong to no session.
                if (!root.active || root.startQueued) return
                const line = String(data)
                if (!root.ready) {
                    // The first line is the frames it froze.
                    try { root.frames = JSON.parse(line) } catch (error) {
                        console.warn("buchhwin-shell: colour picker sent no frames:", error)
                        root.close()
                        return
                    }
                    root.ready = root.frames.length > 0
                    if (!root.ready) root.close()
                    else root.sample(root.pointerX, root.pointerY)
                    return
                }
                root.hovered = Logic.isColour(line.trim()) ? line.trim() : ""
                root.unanswered = Math.max(0, root.unanswered - 1)
                if (root.pickPending && root.unanswered === 0) root.pick()
            }
        }
        // The helper dying is the overlay's cue to go: it has nothing left to sample. The exit
        // of the run before a queued start is not this session's.
        onRunningChanged: {
            if (running) return
            if (root.startQueued) {
                root.startQueued = false
                Qt.callLater(() => { if (root.active && !helper.running) helper.running = true })
                return
            }
            if (root.active) root.close()
        }
    }
}
