pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs.theme
import "clipboard/ClipboardLogic.js" as Logic

// Clipboard history through cliphist with its own database in the shell's cache directory.
// Text and images are recorded while the setting is on; entries password managers mark as
// sensitive are skipped by cliphist. Database and previews are the user's alone (0600/0700,
// clipboard/ClipboardLogic.js): the recorders set both as they start.
Singleton {
    id: root

    readonly property bool enabled: SettingsService.value("clipboard.history")
    // The one cap: cliphist keeps the newest 200 (-max-items), the panel lists them, and the
    // previews follow what is kept.
    readonly property int maxItems: 200
    readonly property string dbPath: Paths.cacheDir + "/cliphist.db"
    // Next to the database, so nested sessions and wiped histories (cliphist restarts its ids
    // at 1) never show another history's images.
    readonly property string thumbDir: Paths.cacheDir + "/clipboard-previews"
    property var entries: []           // [{ id, text, image, size }]
    property bool loading: false

    function refresh() {
        if (!listProc.running) {
            loading = true
            listProc.running = true
        }
    }

    function parse(text) {
        return text.split("\n").filter(line => line.length).map(line => {
            const tab = line.indexOf("\t")
            const id = line.slice(0, tab)
            const preview = line.slice(tab + 1)
            const image = /^\[\[ binary data (.+?) (png|jpe?g|webp|gif|bmp) (\d+x\d+) \]\]$/.exec(preview)
            const format = image ? (image[2] === "jpg" ? "jpeg" : image[2]) : ""
            return { id: id, text: image ? "Image · " + image[3] + " · " + image[1] : preview, image: image !== null,
                     format: format,
                     // File name includes size and dimensions as a second guard against reused ids.
                     thumb: image ? id + "-" + image[3] + "-" + image[1].replace(/[^0-9A-Za-z]/g, "") + "." + format : "" }
        }).filter(entry => /^\d+$/.test(entry.id))
    }

    // Preview path once it has been decoded, otherwise "".
    function thumbnail(entry) {
        if (!entry.image || !readyThumbs[entry.thumb]) return ""
        return "file://" + thumbDir + "/" + entry.thumb
    }

    function copy(entry) {
        Quickshell.execDetached(["sh", "-c", "cliphist -db-path \"$1\" decode \"$2\" | wl-copy", "sh", dbPath, entry.id])
    }

    function remove(entry) {
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$2\" | cliphist -db-path \"$1\" delete", "sh", dbPath, entry.id])
        entries = entries.filter(item => item.id !== entry.id)
        if (entry.image) Quickshell.execDetached(["rm", "-f", "--", thumbDir + "/" + entry.thumb])
    }

    function wipe() {
        // A wipe creates the database when there is none yet, and the recorders set its mode
        // only as they start.
        Quickshell.execDetached(Logic.privately(dbPath, ["cliphist", "-db-path", dbPath, "wipe"]))
        Quickshell.execDetached(["rm", "-rf", "--", thumbDir])
        entries = []
        readyThumbs = ({})
    }

    Process {
        id: listProc
        stderr: ErrorLog { label: "ClipboardService.listProc" }
        // The preview is what the search reads: wide enough for a word further into a long
        // copy (the row elides it anyway).
        command: ["cliphist", "-db-path", root.dbPath, "-preview-width", "500", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = root.parse(text)
                root.entries = list.slice(0, root.maxItems)
                root.pruneThumbnails(list)
                root.loading = false
                // Decode image previews for the first entries.
                root.decodeThumbnails()
            }
        }
        // Not `exited`: a cliphist that cannot start ends without it (TerminalJob).
        onRunningChanged: if (!running) root.loading = false
    }

    // Entries cliphist drops at `max-items` would leave their preview file and mark behind:
    // each read keeps what its entries need and deletes the rest. Files from before this
    // session are found by one look into the directory at the first read; only files directly
    // in the preview directory are deleted. An empty read prunes nothing: a cliphist that
    // failed to open its database is no reason to throw the cache away.
    property bool thumbsSwept: false
    function pruneThumbnails(list) {
        if (!list.length) return
        const wanted = {}
        for (const entry of list) if (entry.image) wanted[entry.thumb] = true
        const kept = {}
        const gone = []
        for (const name of Object.keys(readyThumbs)) {
            if (wanted[name]) kept[name] = true
            else gone.push(name)
        }
        if (gone.length) readyThumbs = kept
        if (!thumbsSwept) {
            thumbsSwept = true
            Quickshell.execDetached(["sh", "-c",
                "dir=\"$1\"; shift; [ -d \"$dir\" ] || exit 0; for f in \"$dir\"/*; do [ -f \"$f\" ] || continue; name=${f##*/}; for k in \"$@\"; do [ \"$k\" = \"$name\" ] && continue 2; done; rm -f -- \"$f\"; done",
                "sh", thumbDir].concat(Object.keys(wanted)))
        } else if (gone.length) {
            Quickshell.execDetached(["rm", "-f", "--"].concat(gone.map(name => thumbDir + "/" + name)))
        }
    }

    // Decodes previews of the first images; a run in progress finishes first and a new run
    // follows, each with its own list.
    property bool thumbsQueued: false
    function decodeThumbnails() {
        if (thumbProc.running) { thumbsQueued = true; return }
        const images = entries.filter(entry => entry.image && !readyThumbs[entry.thumb]).slice(0, 24)
        if (!images.length) return
        thumbProc.pending = images.map(entry => entry.thumb)
        // Made small to the size the panel's rows decode them at (ClipboardPanel).
        thumbProc.command = Logic.previewsCommand(thumbDir, dbPath, images.map(entry => [entry.id, entry.thumb]),
                                                  Math.ceil(Metrics.clipboardThumbWidth * 2), Math.ceil(Metrics.coverSize * 2))
        thumbProc.running = true
    }

    Process {
        id: thumbProc
        stderr: ErrorLog { label: "ClipboardService.thumbProc" }
        property var pending: []
        // Only files that came out non-empty are ready; a failed decode is tried again next
        // time. The list is read once both output and exit are in.
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        function finish() {
            if (!outputDone || exitCode < 0) return
            const next = Object.assign({}, root.readyThumbs)
            const made = output.split("\n")
            for (const name of pending) if (made.indexOf(name) >= 0) next[name] = true
            root.readyThumbs = next
            if (root.thumbsQueued) {
                root.thumbsQueued = false
                Qt.callLater(root.decodeThumbnails)
            }
        }
        stdout: StdioCollector { onStreamFinished: { thumbProc.output = text; thumbProc.outputDone = true; thumbProc.finish() } }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        onExited: code => { exitCode = code; finish() }
    }
    property var readyThumbs: ({})

    // Recorders: one for text, one for images. One that ends on its own (out of memory, a
    // crash) restarts both after a growing pause (ClipboardLogic.bridgeRestartDelay: 5 s
    // doubling, not forever; a minute up resets the count). The pause stopping the other one
    // is no failure of its own.
    property bool recordersPaused: false
    property int recorderFailures: 0
    function recorderRunning(running) {
        if (running) { recorderHealthy.restart(); return }
        recorderHealthy.stop()
        if (!root.enabled || root.recordersPaused) return
        root.recorderFailures += 1
        const delay = Logic.bridgeRestartDelay(root.recorderFailures)
        if (delay < 0) return
        root.recordersPaused = true
        recorderRetry.interval = delay
        recorderRetry.restart()
    }
    Timer { id: recorderRetry; onTriggered: root.recordersPaused = false }
    Timer { id: recorderHealthy; interval: 60000; onTriggered: root.recorderFailures = 0 }
    Process {
        stderr: ErrorLog { label: "ClipboardService.process" }
        running: root.enabled && !root.recordersPaused
        command: Paths.bound(Logic.privately(root.dbPath, ["wl-paste", "--type", "text", "--watch", "cliphist", "-db-path", root.dbPath, "-max-items", String(root.maxItems), "store"], root.thumbDir))
        onRunningChanged: root.recorderRunning(running)
    }
    Process {
        stderr: ErrorLog { label: "ClipboardService.process" }
        running: root.enabled && !root.recordersPaused
        command: Paths.bound(Logic.privately(root.dbPath, ["wl-paste", "--type", "image", "--watch", "cliphist", "-db-path", root.dbPath, "-max-items", String(root.maxItems), "store"], root.thumbDir))
        onRunningChanged: root.recorderRunning(running)
    }

    // Text and pictures an X11 program copies (not what a password manager marks as secret)
    // handed on to the Wayland clipboard (scripts/x11-clipboard-bridge.py): Hyprland mirrors an
    // X11 clipboard only while an X11 window has the focus, and Citrix sets it as its window
    // loses the focus. Not tied to the history. Started with the session's first X11 window and
    // kept (ClipboardLogic.bridgeWanted); restarted after a growing pause, five times at most.
    readonly property string x11Display: Quickshell.env("DISPLAY") || ""
    property bool bridgePaused: false
    property int bridgeFailures: 0
    // An X11 window has been there this session. Only Hyprland's IPC objects say so, which
    // refreshToplevels() fills (one socket request): asked once at the start and after every
    // window that opens, until the first X11 one; then nothing here looks at windows any more.
    property bool sawX11: false
    readonly property bool x11WindowOpen: !sawX11 && x11Display.length > 0
        && Logic.anyX11(Hyprland.toplevels.values.map(toplevel => toplevel.lastIpcObject))
    // Noted a turn later: setting sawX11 inside the change of x11WindowOpen, which depends on
    // it, is a binding loop.
    function noteX11() { sawX11 = true }
    onX11WindowOpenChanged: if (x11WindowOpen) Qt.callLater(root.noteX11)
    Connections {
        target: root.x11Display.length > 0 ? Hyprland : null
        enabled: !root.sawX11
        function onRawEvent(event) { if (event.name === "openwindow") x11Look.restart() }
    }
    Timer { id: x11Look; interval: 100; onTriggered: Hyprland.refreshToplevels() }
    Component.onCompleted: if (x11Display.length > 0) Hyprland.refreshToplevels()

    Process {
        stderr: ErrorLog { label: "ClipboardService.x11Bridge" }
        running: Logic.bridgeWanted(root.x11Display, root.sawX11, root.bridgePaused)
        command: Paths.bound(["python3", "-I", Paths.script("x11-clipboard-bridge.py"), "--display", root.x11Display])
        onRunningChanged: {
            if (running) { bridgeHealthy.restart(); return }
            bridgeHealthy.stop()
            if (!Logic.bridgeWanted(root.x11Display, root.sawX11, root.bridgePaused)) return
            root.bridgeFailures += 1
            const delay = Logic.bridgeRestartDelay(root.bridgeFailures)
            if (delay < 0) return
            root.bridgePaused = true
            bridgeRestart.interval = delay
            bridgeRestart.restart()
        }
    }
    Timer { id: bridgeRestart; onTriggered: root.bridgePaused = false }
    Timer { id: bridgeHealthy; interval: 60000; onTriggered: root.bridgeFailures = 0 }
}
