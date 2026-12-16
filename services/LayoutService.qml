pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "LayoutLogic.js" as Logic
import "../config/migrations/Migrations.js" as Migrations

// The layout (layout.json, schema v5): the control center's tiles, the
// dashboard's cards, the notch's strip, the dock and the lock screen. Nothing
// in the layout is arranged in the shell: each surface shows the stored
// list. A file of another version is read by config/migrations/Migrations.js
// (an older one as none, a newer one read-only).
Singleton {
    id: root

    // A new object with every change, never changed in place.
    property var config: Migrations.emptyConfig()
    property bool loaded: false
    property bool readOnly: false
    property string readOnlyReason: ""
    // Why layout.json is there but could not be read (its mode, a file root
    // owns, a directory in its place), "" otherwise. That is no fresh layout:
    // read-only like a file from a newer version, so the next change is not
    // written over it; the watch reading it later ends it (SettingsService
    // does the same for settings.json).
    property string unreadableReason: ""
    // A write that fails says so once a start.
    property bool saveFailedWarned: false
    readonly property string layoutPath: Paths.configDir + "/layout.json"

    // Collapsed notch per screen ({ x, y, width, height }, screen-relative),
    // reported by the notch: panels open centred below it.
    property var notchRects: ({})

    // ---- the dock's zones and pins -------------------------------------------
    // The dock (shell/dock/Dock.qml) is laid out as the pill bar was - zones
    // of pills of widgets. Its options are settings (dock.*). It holds the
    // apps alone; the pins are the user's.
    readonly property var dockLayout: config.dock || Logic.defaultDock()
    // False, with no write, when the operation changed nothing: a pin
    // refused (the limit, an id no entry can have), a drag dropped where it
    // started.
    function changeDockLayout(operation) {
        if (readOnly) return false
        const args = Array.prototype.slice.call(arguments, 1)
        const before = Logic.copyDock(dockLayout)
        const after = Logic.copyDock(operation.apply(null, [Logic.copyDock(dockLayout)].concat(args)))
        if (JSON.stringify(after) === JSON.stringify(before)) return false
        setDock(after)
        save()
        return true
    }
    function setDock(dock) {
        if (readOnly) return false
        config = Logic.withDock(config, dock)
        return true
    }
    function dockPin(pin, index) { return changeDockLayout(Logic.dockPinAt, pin, index) }
    function dockUnpin(pin) { return changeDockLayout(Logic.dockUnpin, pin) }
    // Whether the dock would take this id as a pin at all (LayoutLogic.
    // dockPinName): a menu offers "Pin to dock" switched off for one it would
    // refuse, rather than a row that does nothing.
    function dockPinnable(pin) { return Logic.dockPinName(pin).length > 0 }
    readonly property int dockPinLimit: Logic.DOCK_PIN_LIMIT
    readonly property bool dockPinsFull: (dockLayout.pins || []).length >= Logic.DOCK_PIN_LIMIT

    // ---- the notch ----------------------------------------------------------
    // The notch's strip: what the closed notch shows, in its order. Outside
    // settings.json, which cannot hold a list at all (see the note in
    // LayoutLogic).
    readonly property var notchLayout: config.notch || Logic.defaultNotch()

    // The lock screen's grid. The lock screen itself is another process and
    // only ever reads this file.
    readonly property var lockLayout: config.lock || Logic.defaultLock()
    readonly property var lockTypes: Logic.lockTypes(lockLayout)
    readonly property var lockItems: Logic.lockItems(lockLayout)

    // The control center's tiles and the dashboard's cards, read only. The
    // panels' widths stay what settings.json says (desktop.quickWidth,
    // desktop.dashboardWidth).
    readonly property var quick: config.quick || Logic.defaultQuick()
    readonly property var quickTypes: Logic.quickTypes(quick)
    readonly property var quickItems: Logic.quickItems(quick)

    readonly property var dashboard: config.dashboard || Logic.defaultDashboard()
    readonly property var dashboardTypes: Logic.dashboardTypes(dashboard)
    readonly property var dashboardItems: Logic.dashboardItems(dashboard)

    function reportNotchRect(screenName, rect) {
        const current = notchRects[screenName] || null
        if (JSON.stringify(current) === JSON.stringify(rect)) return
        const next = Object.assign({}, notchRects)
        next[screenName] = rect
        notchRects = next
    }

    function notchRect(screenName) {
        return notchRects[screenName] || null
    }

    // How far the notch reaches into a screen from its own edge, or -1.
    // `notchEdge` says which edge that is: the top unless it was dragged to
    // a side.
    function notchInset(screenName) {
        const rect = notchRect(screenName)
        // On a side (round 25) it reaches in from that edge: the tab's depth.
        if (rect && NotchService.sideOn(screenName)) return rect.width
        return rect ? rect.y + rect.height : -1
    }

    function notchEdge(screenName) {
        return notchRect(screenName) ? NotchService.edgeOn(screenName) : "top"
    }

    // ---- persistence -------------------------------------------------------

    // What the watch does on a change, for a caller that cannot wait for it:
    // a test on a runner whose watch missed a file renamed over this one
    // (the CI's container, test-arch 07.12. and 16.12.).
    function reread() { layoutFile.reload() }

    function load() {
        const text = layoutFile.text()
        // The watch reads back every write of our own, and that text is what
        // `config` already holds (the write timer keeps it as fileText).
        // Parsed and sanitized again, it bought a new config that re-ran
        // every binding on the layout, after every edit.
        if (loaded && text === fileText) { ownWrites = []; return }
        // An older write of ours read back late (see ownWrites): the newer
        // one is on its way.
        if (loaded && ownWrites.indexOf(text) >= 0) return
        // A reload can catch the file while it is being replaced (empty, missing
        // or half written): keep the current layout rather than resetting to an
        // empty one that the next change would save over the user's pills and
        // widgets. Read-only too: an editor that empties the file before it
        // writes it ended the read-only state on nothing.
        if (loaded && !text.trim().length) return
        const result = Migrations.migrate(text)
        if (loaded && !readOnly && !result.ok) {
            console.warn("buchhwin-shell: layout file unreadable, keeping current layout:", result.error)
            return
        }
        fileText = text
        ownWrites = []
        readOnly = result.readOnly || unreadableReason.length > 0
        readOnlyReason = unreadableReason.length ? unreadableReason : result.error || ""
        if (readOnly)
            console.warn("buchhwin-shell: layout is read-only:", readOnlyReason)
        // A file older than v5 is read as none, and one written while there
        // were profiles is folded (LayoutLogic.foldProfiles): either is kept
        // beside it (layout.v<N>.backup.json) before it is written over.
        const folded = result.ok && Logic.hasProfiles(result.config)
        const migrated = result.ok && (folded || (result.changed && result.from >= 1))
        backupVersion = migrated ? result.from : 0
        config = Logic.sanitize(result.config)
        if (!loaded) layoutWasEmpty = result.ok && result.blank === true && !unreadableReason.length
        loaded = true
        decideFresh()
        if (migrated) {
            pendingBackup = text
            backupTimer.restart()
            save()
        }
    }

    Connections {
        target: SettingsService
        // Trusted: read, writable and not the defaults of a file that did
        // not parse (SettingsService.trusted) - no first start on those.
        function onTrustedChanged() {
            if (SettingsService.trusted) root.noteSettings()
        }
    }
    // A shell whose settings were in before this service was made.
    Component.onCompleted: if (SettingsService.trusted) noteSettings()

    // ---- a first start --------------------------------------------------------
    // layout.json and settings.json were both missing or empty on their first
    // read: the shipped setup's settings are set once (LayoutLogic.
    // FIRST_START_SETTINGS). The layout alone is not enough - a layout file
    // lost beside the user's settings is not a new user. Decided once both
    // have been read, in whichever order they arrive.
    property bool freshLayout: false
    property bool freshDecided: false
    // What the two first reads found. The settings are taken the moment they
    // load, before anything has written them, so their text is still the
    // file's (SettingsService.fileText follows every write after that).
    property bool layoutWasEmpty: false
    property bool settingsSeen: false
    property bool settingsWereEmpty: false

    function noteSettings() {
        if (settingsSeen) return
        settingsSeen = true
        settingsWereEmpty = !SettingsService.fileText.trim().length
        decideFresh()
    }

    function decideFresh() {
        if (freshDecided || !loaded || !settingsSeen) return
        freshDecided = true
        freshLayout = layoutWasEmpty && settingsWereEmpty
        if (freshLayout) SettingsService.setAll(Logic.FIRST_START_SETTINGS)
    }

    // One write per turn of the event loop, and never from inside the load
    // that is finishing. `load()` runs from the file's own
    // `loaded` handler, and a `setText` from there wrote the file inside the
    // callback of the read being finished - the FileView drops that read and
    // Quickshell logs "got operation finished from dropped operation", which
    // the smoke test fails on (docs/testing.md > Pitfalls; SettingsService
    // writes the same way). The text is taken when the write is asked for,
    // not when it runs, so a reload that lands in between cannot put an
    // older layout back on disk.
    // `config` is a sanitize result whenever it is set here (load, every
    // pin), so it is written as it is: checking it
    // a second time was a third of every edit's cost.
    property string pendingText: ""
    function save() {
        if (readOnly || !loaded) return false
        pendingText = JSON.stringify(config, null, 2) + "\n"
        writeTimer.restart()
        return true
    }
    // The file as last read or written; see SettingsService.fileText.
    property string fileText: ""
    // Our writes the watch has not read back yet, the last few
    // (SettingsService.ownWrites says why).
    property var ownWrites: []
    Timer {
        id: writeTimer
        interval: 0
        onTriggered: {
            layoutFile.setText(root.pendingText)
            root.fileText = root.pendingText
            root.ownWrites = root.ownWrites.concat([root.pendingText]).slice(-4)
        }
    }
    // The copy kept of an older file it read, written the same way and for
    // the same reason: it is asked for from `load()`.
    property string pendingBackup: ""
    Timer { id: backupTimer; interval: 0; onTriggered: backupFile.setText(root.pendingBackup) }

    // layout.json is the user's alone (0600), as settings.json is (see
    // SettingsService.keepPrivate): it names their apps. Once at the first read and once after the
    // first write of a start; the atomic write keeps the mode after that.
    property bool privateRead: false
    property bool privateWritten: false
    function keepPrivate(written) {
        if (written ? privateWritten : privateRead) return
        if (written) privateWritten = true
        else privateRead = true
        Quickshell.execDetached(["chmod", "600", "--", layoutPath])
    }

    FileView {
        id: layoutFile
        path: root.layoutPath
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onLoaded: { root.unreadableReason = ""; root.load(); root.keepPrivate(false) }
        // Missing at startup means a fresh layout; later it is a replacement in
        // progress. Any other failure is a file that is there (unreadableReason).
        onLoadFailed: error => {
            if (root.loaded) return
            if (error !== FileViewError.FileNotFound)
                root.unreadableReason = "layout.json cannot be read (" + FileViewError.toString(error) + ")"
            root.load()
        }
        onFileChanged: reload()
        onSaved: root.keepPrivate(true)
        onSaveFailed: error => {
            if (root.saveFailedWarned) return
            root.saveFailedWarned = true
            console.warn("buchhwin-shell: layout.json could not be written (" + FileViewError.toString(error)
                         + "): changes are lost when the shell restarts")
        }
    }

    // The version the backup below is of. 0 while no older file was read,
    // so the FileView has a path but writes nothing.
    property int backupVersion: 0

    FileView {
        id: backupFile
        path: Paths.configDir + "/layout.v" + Math.max(1, root.backupVersion) + ".backup.json"
        printErrors: false
        // As private as the file it is a copy of.
        onSaved: Quickshell.execDetached(["chmod", "600", "--", path])
    }
}
