import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T

// SettingsService against the runner's sandboxed XDG_CONFIG_HOME: a change
// asked before settings.json is read lands on top of the user's file rather
// than defaults, what `set` refuses, two sets in one event-loop turn are one
// pending text and one write, the write lands, reading our own write back
// leaves `data` alone while an outside change lands. A value already set is
// no change (no new `data`, no write). Last, the file is
// the user's alone (0600).
ShellRoot {
    id: root
    property int tries: 0
    // 1: waiting for the early change in the file, 2: for the later two,
    // 3: for a change written from outside.
    property int phase: 0
    property int dataChanges: 0
    property var dataBefore: null
    property int changesBefore: 0

    // Not before phase 2: touching the singleton earlier would start its
    // read before the user's file is in place.
    Connections {
        target: root.phase >= 2 ? SettingsService : null
        function onDataChanged() { root.dataChanges += 1 }
    }

    FileView {
        id: written
        path: Paths.configDir + "/settings.json"
        blockLoading: true
        printErrors: false
    }
    // A watch of the test's own: it fires on the same change as the service's, so the
    // read-back check below knows when the service's watch has had its turn.
    property int watched: 0
    property int watchedBefore: 0
    property int readWaits: 0
    property int seenAt: 0
    FileView {
        path: Paths.configDir + "/settings.json"
        watchChanges: true
        printErrors: false
        onFileChanged: root.watched += 1
    }

    // The user's own file is in place before SettingsService is first
    // touched, so its read is still out when the early change is asked for.
    Process {
        id: seed
        running: true
        command: ["sh", "-c", "mkdir -p -- \"$1\" && printf '%s\\n' \"$2\" > \"$1/settings.json\"", "sh",
                  Paths.configDir, JSON.stringify({ appearance: { clockFormat: "12" } })]
        onExited: root.early()
    }

    function early() {
        T.eq(SettingsService.loaded, false, "the file is still being read")
        T.eq(SettingsService.set("wallpaper.intervalMinutes", 7), true, "a change before the file is read is taken")
        T.eq(SettingsService.value("wallpaper.intervalMinutes"), 7, "and live at once")
        T.eq(SettingsService.pendingText, "", "but nothing is written over a file not read yet")
        phase = 1
        settle.start()
    }

    function later() {
        T.eq(SettingsService.value("appearance.clockFormat"), "12", "the user's file was read")
        T.eq(SettingsService.value("wallpaper.intervalMinutes"), 7, "with the early change on top")

        T.eq(SettingsService.set("appearance.theme", 5), false, "a value of the wrong type is refused")
        T.eq(SettingsService.value("appearance.theme"), "dark", "and the setting keeps its default")
        T.eq(SettingsService.set("appearance.theme", "purple"), false, "a value outside the allowed list is refused")
        T.eq(SettingsService.value("appearance.theme"), "dark", "and the setting still keeps its default")
        T.eq(SettingsService.set("dock.visibility", "nowhere"), false, "a dock visibility it does not know is refused")
        T.eq([SettingsService.value("power.battery.lockedScreenOffMinutes"), SettingsService.value("power.ac.lockedScreenOffMinutes")],
             [0, 0], "and a locked screen stays on until the idle times say otherwise")
        T.eq(SettingsService.value("terminal.alacrittyDaemon"), true, "new Alacritty windows come from one Alacritty")
        // Settings of removed features are gone.
        T.eq(["notch.dockDuplicates", "dock.span", "dock.margin", "dock.activeClick", "launcher.pinned"].map(key => SettingsService.value(key)),
             [undefined, undefined, undefined, undefined, undefined], "no taskbar settings")
        const before = SettingsService.pendingText
        T.eq(SettingsService.set("nothing.here", 1), false, "an unknown key is refused")
        T.eq(SettingsService.pendingText, before, "nothing refused is written")

        root.watchedBefore = root.watched
        T.eq(SettingsService.set("appearance.theme", "light"), true, "an allowed value is taken")
        T.eq(SettingsService.set("wallpaper.intervalMinutes", 5), true, "and a second one in the same turn")
        const pending = JSON.parse(SettingsService.pendingText)
        T.eq(pending.appearance.theme, "light", "one pending text holds the first")
        T.eq(pending.wallpaper.intervalMinutes, 5, "and the second")
        T.eq(SettingsService.value("wallpaper.intervalMinutes"), 5, "the value is live before the write")
        phase = 2
        tries = 0
        settle.start()
    }

    // The write is a zero-interval Timer and an asynchronous file operation
    // away; the file is polled rather than waited for by a fixed delay.
    Timer {
        id: settle
        interval: 100
        repeat: true
        onTriggered: {
            root.tries += 1
            written.reload()
            let parsed = null
            try { parsed = JSON.parse(written.text()) } catch (error) { parsed = null }
            const count = root.phase === 1 ? 7 : 5
            const done = SettingsService.loaded && parsed !== null && parsed.wallpaper
                && parsed.wallpaper.intervalMinutes === count
            if (root.phase === 3) {
                if (SettingsService.value("wallpaper.intervalMinutes") !== 3 && root.tries < 50) return
                stop()
                root.outsideChange()
                return
            }
            if (!done && root.tries < 50) return
            stop()
            T.ok(parsed !== null, "settings.json was written in the sandbox (" + Paths.configDir + ")")
            if (parsed === null) {
                T.finish("SettingsService")
                return
            }
            if (root.phase === 1) {
                T.eq(parsed.wallpaper.intervalMinutes, 7, "the file holds the early change")
                T.eq(parsed.appearance.clockFormat, "12", "and still the user's own setting")
                root.later()
                return
            }
            T.eq(parsed.appearance.theme, "light", "the file holds the first key")
            T.eq(parsed.wallpaper.intervalMinutes, 5, "and the second")
            T.eq(parsed.appearance.clockFormat, "12", "and the user's own setting")
            root.dataBefore = SettingsService.data
            root.changesBefore = root.dataChanges
            readBack.start()
        }
    }

    // The watch reads every write of the service's own back. Once it has (a
    // moment after the test's own watch saw the write; 3 s where a watch misses
    // the atomic rename), and once more by hand, that read must not hand out a
    // new `data`: every value() binding in the shell would re-run on it.
    Timer {
        id: readBack
        interval: 50
        repeat: true
        onTriggered: {
            root.readWaits += 1
            if (!root.seenAt && root.watched > root.watchedBefore) root.seenAt = root.readWaits
            if (root.seenAt ? root.readWaits < root.seenAt + 3 : root.readWaits < 60) return
            stop()
            T.ok(SettingsService.data === root.dataBefore, "reading our own write back keeps data")
            T.eq(root.dataChanges, root.changesBefore, "and emits no dataChanged")
            SettingsService.load()
            T.ok(SettingsService.data === root.dataBefore, "a load of the same text keeps data")
            T.eq(root.dataChanges, root.changesBefore, "and emits nothing either")

            // What is set already, set again: the slider let go where it was,
            // an undo step holding every key, a switch writing what it holds.
            const pending = SettingsService.pendingText
            T.eq(SettingsService.set("wallpaper.intervalMinutes", 5), true, "a value that is set already is taken")
            T.eq(SettingsService.setAll({ "appearance.theme": "light", "appearance.clockFormat": "12" }), true,
                 "and so are several")
            T.ok(SettingsService.data === root.dataBefore, "but an unchanged set keeps data")
            T.eq(root.dataChanges, root.changesBefore, "fires no dataChanged")
            T.eq(SettingsService.pendingText, pending, "and queues no write")

            // A write copies only the group it changes; the old document stays as it
            // was, the other groups are shared.
            const before = SettingsService.data
            SettingsService.set("wallpaper.intervalMinutes", 6)
            T.ok(SettingsService.data !== before && SettingsService.data.wallpaper !== before.wallpaper,
                 "a write is a new document with a new group")
            T.eq(before.wallpaper.intervalMinutes, 5, "and leaves the old one as it was")
            T.ok(SettingsService.data.appearance === before.appearance, "the groups it does not touch are shared")
            T.eq(SettingsService.value("wallpaper.intervalMinutes"), 6, "the value is the new one")
            SettingsService.set("wallpaper.intervalMinutes", 5)
            root.dataBefore = SettingsService.data
            root.phase = 3
            outside.running = true
        }
    }

    // A hand edit of the file is still read, so the watch was there to read
    // the write above too.
    Process {
        id: outside
        command: ["sh", "-c", "printf '%s\\n' \"$2\" > \"$1/settings.json\"", "sh", Paths.configDir,
                  JSON.stringify({ appearance: { clockFormat: "12", theme: "light" }, wallpaper: { intervalMinutes: 3 } })]
        onExited: { root.tries = 0; settle.start() }
    }

    function outsideChange() {
        T.eq(SettingsService.value("wallpaper.intervalMinutes"), 3, "a change from outside is read")
        T.ok(root.dataChanges > root.changesBefore, "and hands out a new data")
        T.eq(SettingsService.value("appearance.theme"), "light", "with the rest of the file")
        fileMode.running = true
    }

    // The seed was written 0644; the service made it private and its atomic
    // writes keep that. The directories around it are the user's alone too.
    Process {
        id: fileMode
        command: ["stat", "-c", "%a", "--", Paths.configDir + "/settings.json", Paths.configDir, Paths.stateDir, Paths.cacheDir]
        stdout: StdioCollector { id: modeText }
        onExited: {
            const modes = modeText.text.trim().split("\n")
            T.eq(modes[0], "600", "settings.json is the user's alone")
            T.eq(modes.slice(1), ["700", "700", "700"], "and so are the shell's config, state and cache directories")
            // Last, as it writes: nothing reads the file after this.
            const data = root.dataChanges
            T.eq(SettingsService.setAll({ "appearance.theme": "light", "wallpaper.intervalMinutes": 6 }), true,
                 "one change among unchanged values")
            T.eq(root.dataChanges, data + 1, "is one new data")
            const queued = JSON.parse(SettingsService.pendingText)
            T.eq([queued.wallpaper.intervalMinutes, queued.appearance.theme], [6, "light"], "and one write, with the key that changed")
            T.finish("SettingsService")
        }
    }
}
