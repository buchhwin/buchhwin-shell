pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "LayoutLogic.js" as Logic
import "../config/migrations/Migrations.js" as Migrations

// The layout (layout.json, schema v6): the control center's tiles, the dashboard's cards, the
// notch's strip, the dock and the lock screen; each surface shows the stored list. A file of
// another version is read by config/migrations/Migrations.js (a v5 one moved on, an older one
// as none, a newer one read-only).
Singleton {
    id: root

    // A new object with every change, never changed in place.
    property var config: Migrations.emptyConfig()
    property bool loaded: false
    property bool readOnly: false
    property string readOnlyReason: ""
    // Why layout.json is there but could not be read (mode, owner, a directory), "" otherwise,
    // at the first read or any later one. Read-only then, so the next change is not written
    // over it; a later successful read ends it (as SettingsService does for settings.json).
    property string unreadableReason: ""
    // A write that fails says so once a start; why, until one goes through (Settings' sign).
    property bool saveFailedWarned: false
    property string saveFailedReason: ""
    readonly property string layoutPath: Paths.configDir + "/layout.json"

    // Collapsed notch per screen ({ x, y, width, height }, screen-relative),
    // reported by the notch: panels open centred below it.
    property var notchRects: ({})

    // ---- the dock's pins ------------------------------------------------------
    // The dock (shell/dock/Dock.qml) holds the apps alone; the pins are the user's, its
    // options are settings (dock.*).
    readonly property var dockLayout: config.dock || Logic.defaultDock()
    // False, with no write, when the operation changed nothing (a refused pin, a drag dropped
    // where it started).
    function changeDockLayout(operation) {
        if (readOnly) return false
        const args = Array.prototype.slice.call(arguments, 1)
        const before = Logic.copyDock(dockLayout)
        const after = Logic.copyDock(operation.apply(null, [Logic.copyDock(dockLayout)].concat(args)))
        if (JSON.stringify(after) === JSON.stringify(before)) return false
        config = Logic.withDock(config, after)
        save()
        return true
    }
    function dockPin(pin, index) { return changeDockLayout(Logic.dockPinAt, pin, index) }
    function dockUnpin(pin) { return changeDockLayout(Logic.dockUnpin, pin) }
    readonly property int dockPinLimit: Logic.DOCK_PIN_LIMIT
    readonly property bool dockPinsFull: (dockLayout.pins || []).length >= Logic.DOCK_PIN_LIMIT

    // ---- the notch ----------------------------------------------------------
    // The notch's strip: what the closed notch shows, in order. Outside settings.json, which
    // cannot hold a list (see LayoutLogic).
    readonly property var notchLayout: config.notch || Logic.defaultNotch()

    // The lock screen's grid. The lock screen is another process and only reads this file.
    readonly property var lockLayout: config.lock || Logic.defaultLock()

    // The control center's tiles and the dashboard's cards, read only. The control center's
    // width is a setting (desktop.quickWidth), the dashboard's its cards'.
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

    // How far the notch reaches into a screen from its own edge, or -1. `notchEdge` says which
    // edge: the top unless it was dragged to a side.
    function notchInset(screenName) {
        const rect = notchRect(screenName)
        // On a side it reaches in from that edge: the tab's depth.
        if (rect && NotchService.sideOn(screenName)) return rect.width
        return rect ? rect.y + rect.height : -1
    }

    function notchEdge(screenName) {
        return notchRect(screenName) ? NotchService.edgeOn(screenName) : "top"
    }

    // ---- persistence -------------------------------------------------------

    // What the watch does on a change, for a caller that cannot wait for it (a CI runner whose
    // watch missed a file renamed over this one).
    function reread() { layoutFile.reload() }

    function load() {
        const text = layoutFile.text()
        // The watch reads back every write of our own; that text is what `config` already
        // holds, and parsing it again would rerun every layout binding after every edit.
        if (loaded && text === fileText) { ownWrites = []; return }
        // An older write of ours read back late (see ownWrites): the newer one is on its way.
        if (loaded && ownWrites.indexOf(text) >= 0) return
        // A reload can catch the file mid-replace (empty, missing, half written): keep the
        // current layout rather than an empty one the next change would save. Read-only
        // stays too: an editor that empties the file before writing it must not end it.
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
        // A file of an older version is moved on or read as none, and one with profiles is
        // folded (LayoutLogic.foldProfiles): either is kept beside it (Migrations.backupName)
        // before it is written over.
        const folded = result.ok && Logic.hasProfiles(result.config)
        const migrated = result.ok && (folded || (result.changed && result.from >= 1))
        backupName = migrated ? Migrations.backupName(result.from, result.to) : ""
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
        // Trusted: read, writable and not the defaults of an unparsed file - no first start
        // on those.
        function onTrustedChanged() {
            if (SettingsService.trusted) root.noteSettings()
        }
    }
    // A shell whose settings were in before this service was made.
    Component.onCompleted: if (SettingsService.trusted) noteSettings()

    // ---- a first start --------------------------------------------------------
    // layout.json and settings.json were both missing or empty on their first read: the
    // shipped setup's settings are set once (LayoutLogic.FIRST_START_SETTINGS). A layout file
    // lost beside existing settings is not a new user. Decided once both have been read.
    property bool freshLayout: false
    property bool freshDecided: false
    // What the two first reads found. The settings are taken the moment they load, before
    // anything has written them, so their text is still the file's.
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

    // One write per turn, never from inside the load that is finishing (see
    // SettingsService.scheduleWrite). The text is taken when the write is asked for, so a
    // reload in between cannot put an older layout back on disk. `config` is always a sanitize
    // result here, so it is written as it is.
    property string pendingText: ""
    function save() {
        if (readOnly || !loaded) return false
        pendingText = JSON.stringify(config, null, 2) + "\n"
        writeTimer.restart()
        return true
    }
    // The file turned unreadable once loaded: the layout held stays, nothing is written.
    function refuseWrites() {
        if (!readOnly) console.warn("buchhwin-shell: layout is read-only:", unreadableReason)
        readOnly = true
        readOnlyReason = unreadableReason
        writeTimer.stop()
        pendingText = ""
    }
    // The file as last read or written; see SettingsService.fileText.
    property string fileText: ""
    // Our writes the watch has not read back yet, the last few (see SettingsService.ownWrites).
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
    // The copy kept of an older file it read, written the same way, since it is asked for from
    // `load()`.
    property string pendingBackup: ""
    Timer { id: backupTimer; interval: 0; onTriggered: backupFile.setText(root.pendingBackup) }

    // layout.json is the user's alone (0600), as settings.json is: it names their apps. Once at
    // the first read and once after the first write of a start; the atomic write keeps it.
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
        onLoaded: {
            // Read again after it could not be: read in full, also when its text is the one held.
            if (root.unreadableReason.length) root.fileText = ""
            root.unreadableReason = ""
            root.load()
            root.keepPrivate(false)
        }
        // Missing at startup means a fresh layout; later it is a replacement in progress. Any
        // other failure is a file that is there (unreadableReason), also one that turned
        // unreadable after the first read (a mode or owner changed).
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) {
                if (!root.loaded) root.load()
                return
            }
            root.unreadableReason = "layout.json cannot be read (" + FileViewError.toString(error) + ")"
            if (!root.loaded) root.load()
            else root.refuseWrites()
        }
        onFileChanged: reload()
        onSaved: { root.saveFailedReason = ""; root.keepPrivate(true) }
        onSaveFailed: error => {
            root.saveFailedReason = FileViewError.toString(error)
            if (root.saveFailedWarned) return
            root.saveFailedWarned = true
            console.warn("buchhwin-shell: layout.json could not be written (" + FileViewError.toString(error)
                         + "): changes are lost when the shell restarts")
        }
    }

    // The name the backup below is written under; "" while no older file was read, so nothing
    // is written.
    property string backupName: ""

    FileView {
        id: backupFile
        path: root.backupName.length ? Paths.configDir + "/" + root.backupName : ""
        printErrors: false
        // As private as the file it is a copy of.
        onSaved: Quickshell.execDetached(["chmod", "600", "--", path])
    }
}
