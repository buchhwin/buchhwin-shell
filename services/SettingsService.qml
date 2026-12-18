pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "settings/RemovedLogic.js" as Removed
import "lock/LockLogic.js" as LockLogic

// User preferences in ~/.config/buchhwin-shell/settings.json. Missing keys fall
// back to defaults; only known primitive values are written back.
Singleton {
    id: root

    readonly property var defaults: ({
        "configVersion": 1,
        "appearance": {
            "theme": "dark",
            "fontFamily": "Inter Medium",
            "monoFontFamily": "JetBrains Mono",
            "accent": "#5095e2", // style: the default the user can change, not a look
            "animationMode": "full",
            "fontScale": 1,
            "cursorTheme": "breeze_cursors",
            "cursorSize": 24,
            "accentFromWallpaper": false,
            // The accent is the text's ink (white on dark, black on light): the Ink swatch.
            "accentInk": false,
            // The battery in the notch: its symbol with the number beside it, or alone.
            "batteryNumber": true,
            "panelOpacity": 1,
            // Whether the rest of the screen dims while a panel is open: one scrim for all
            // of them (shell/components/ScrimLayer.qml).
            "panelScrim": true,
            "panelColor": "#000000", // style: the default the user can change, not a look
            "blurStrength": 0.5,
            // The character of the motion (AnimationLogic.PRESETS) and how windows and
            // workspaces come and go (Hyprland's style names: AnimationLogic.WINDOW_STYLES,
            // WORKSPACE_STYLES).
            "animationPreset": "balanced",
            "windowAnimation": "gnomed",
            "workspaceAnimation": "slide",
            "windowRadius": 16,
            "shellRadius": 20,
            // Rounds the screen's own corners like a laptop bezel, at the window radius.
            "screenCorners": true,
            "borderEnabled": false,
            "borderSize": 1,
            "gapsIn": 4,
            "gapsOut": 8,
            "locale": "en_GB",
            // "locale" follows the language above; "24" and "12" override it.
            "clockFormat": "locale"
        },
        "desktop": {
            // The on-screen display: volume, brightness and the keys' answers (shell/osd).
            "osd": true,
            // The control center's width (its height follows its content).
            "quickWidth": 590,
            // Settings' own size as the window was last closed (Hyprland sizes it).
            "settingsWidth": 1349,
            "settingsHeight": 970
        },
        // The notch (shell/notch): its exclusive zone, where panels open, where it stands
        // and its band.
        "notch": {
            // Windows keep out of the notch's band (an exclusive zone).
            "reserve": true,
            // Where a panel opens: below the notch, or out of it with the notch gone while
            // it is open (ShellPanel `fromNotch`).
            "panelOrigin": "notch",
            // Where the notch stands on each monitor, dragged there with ALT and the left button: a
            // JSON object as text, "" for the top centre everywhere (NotchLogic.parsePlaces).
            "places": "",
            // The monitors whose notch is grown into a band across the top (SUPER+R): a
            // JSON object as text, "" for none (NotchLogic.parseBars).
            "bars": ""
        },
        "wallpaper": {
            "path": "",
            // Empty: "Desktop" in the pictures directory of user-dirs.dirs. The last few
            // folders are kept in recentFolders, a comma string like colorPicker.history.
            "folder": "",
            "recentFolders": "",
            "slideshow": false,
            "intervalMinutes": 15
        },
        "notifications": {
            "popupTimeoutMs": 6000,
            "suppressFullscreen": true
        },
        "emoji": {
            "tone": 0
        },
        // Whether X11 applications draw in real pixels.
        "display": {
            "xwaylandSharp": false
        },
        "launcher": {
            "fileSearch": true,
            "searchEngine": "duckduckgo",
            // What a typed search lists besides apps and commands (LauncherService): open
            // windows, recently used files and conversions through qalc.
            "windows": true,
            "recentFiles": true,
            "conversions": true,
            // Currency conversions use qalc's rates; on, it fetches the day's (ECB, over the
            // network) once a day before one. Off by default: nothing goes out on its own.
            "exchangeRates": false
        },
        // The dock (shell/dock/Dock.qml), off until switched on (a first start does:
        // LayoutLogic.FIRST_START_SETTINGS). Its pins are layout.json's `dock`.
        "dock": {
            "enabled": false,
            "visibility": "intellihide"
        },
        "lock": {
            // Fingerprint unlock: auto (not while the lid is closed) | on | off.
            "fingerprint": "auto",
            // Security key unlock (pam_u2f, set up by scripts/security-key.py): auto
            // (asked first while one is plugged in) | off.
            "securityKey": "auto"
        },
        "terminal": {
            // A new Alacritty window comes from one running `alacritty --daemon` rather
            // than a process of its own. scripts/launch-alacritty.sh reads it with jq.
            "alacrittyDaemon": true
        },
        // The colours picked off the screen, newest first. A comma string, because
        // `sanitizedNode` turns a stored array into {"0": ...} on the next write.
        "colorPicker": {
            "history": ""
        },
        "clipboard": {
            "history": true
        },
        "weather": {
            "enabled": true,
            "locationName": "",
            "lat": 0,
            "lon": 0,
            "unit": "celsius"
        },
        "input": {
            // "" is the system's (InputService.systemKeyboard), so a fresh system's lock
            // screen takes its password. A stored one stays.
            "kbLayout": "",
            "kbVariant": "",
            "repeatRate": 25,
            "repeatDelay": 600,
            "sensitivity": 0,
            "mouseNaturalScroll": false,
            "touchpadNaturalScroll": true,
            "touchpadScrollFactor": 1.0,
            "tapToClick": true,
            "disableWhileTyping": true,
            // Every key to a Citrix session in full screen while it has the focus, back when
            // it leaves full screen or loses the focus (HyprlandService). Off: Super+Esc.
            "passthroughCitrix": false
        },
        "power": {
            "lockBeforeSleep": true,
            "lowBatteryWarning": true,
            "lowBatteryLevel": 20,
            // How a quick Stay awake ends (IdleService): "1h", "unplug" or "manual".
            "stayAwakeLimit": "1h",
            // Per power source (services/power/PowerSourceLogic.js).
            "battery": {
                "screenOffMinutes": 5,
                "lockMinutes": 0,
                // The screen off this many minutes after locking (IdleService); 0 never.
                "lockedScreenOffMinutes": 0,
                "suspendMinutes": 15,
                "dimBeforeScreenOff": true,
                "lidAction": "suspend",
                "profile": "powerSaver"
            },
            "ac": {
                "screenOffMinutes": 10,
                "lockMinutes": 0,
                "lockedScreenOffMinutes": 0,
                "suspendMinutes": 0,
                "dimBeforeScreenOff": true,
                "lidAction": "suspend",
                "profile": "balanced"
            }
        },
        "calendar": {
            "hiddenCalendars": "",
            // Collection id last used for a new event.
            "newEventCalendar": ""
        },
        "updates": {
            "notify": true
        }
    })

    property var data: defaults
    property bool loaded: false

    readonly property string theme: value("appearance.theme")
    readonly property string accent: value("appearance.accent")
    readonly property string fontFamily: value("appearance.fontFamily")
    readonly property string monoFontFamily: value("appearance.monoFontFamily")
    readonly property string animationMode: value("appearance.animationMode")
    readonly property string animationPreset: value("appearance.animationPreset")
    readonly property string windowAnimation: value("appearance.windowAnimation")
    readonly property string workspaceAnimation: value("appearance.workspaceAnimation")
    // Named here rather than read through `value()`, because `AppearanceService` pushes
    // Hyprland's options on these properties' change signals.
    readonly property bool xwaylandSharp: value("display.xwaylandSharp") === true
    readonly property string cursorTheme: value("appearance.cursorTheme")
    readonly property int cursorSize: value("appearance.cursorSize")
    readonly property real panelOpacity: Math.max(0.4, Math.min(1, value("appearance.panelOpacity")))
    readonly property real blurStrength: Math.max(0, Math.min(1, value("appearance.blurStrength")))
    readonly property int windowRadius: Math.max(0, Math.min(32, value("appearance.windowRadius")))
    readonly property bool borderEnabled: value("appearance.borderEnabled")
    readonly property int borderSize: Math.max(1, Math.min(8, value("appearance.borderSize")))
    readonly property int gapsIn: Math.max(0, Math.min(30, value("appearance.gapsIn")))
    readonly property int gapsOut: Math.max(0, Math.min(60, value("appearance.gapsOut")))
    readonly property string localeName: value("appearance.locale")
    readonly property var locale: Qt.locale(localeName === "system" ? Qt.locale().name : localeName)
    // Whether a time is shown as "6:52 PM" or "18:52". "locale" asks the language: a 12-hour
    // format carries "A"/"AP". Everything that draws a time passes this to `TimeFormat`.
    readonly property bool twelveHourClock: {
        const mode = value("appearance.clockFormat")
        if (mode === "12") return true
        if (mode === "24") return false
        return /a/i.test(locale.timeFormat(Locale.ShortFormat))
    }

    readonly property var allowed: ({
        "appearance.theme": ["dark", "light"],
        "appearance.clockFormat": ["locale", "24", "12"],
        "appearance.animationMode": ["full", "reduced", "off"],
        "appearance.animationPreset": ["balanced", "snappy", "bouncy", "smooth"],
        "appearance.windowAnimation": ["popin", "slide", "gnomed", "bouncy"],
        "appearance.workspaceAnimation": ["slide", "slidefade", "fade", "bouncy"],
        "dock.visibility": ["always", "intellihide", "hidden"],
        "notch.panelOrigin": ["below", "notch"],
        "weather.unit": ["celsius", "fahrenheit"],
        "lock.fingerprint": ["auto", "on", "off"],
        "lock.securityKey": ["auto", "off"],
        "power.battery.lidAction": ["suspend", "lock", "screenOff", "nothing"],
        "power.ac.lidAction": ["suspend", "lock", "screenOff", "nothing"],
        "power.battery.profile": ["keep", "powerSaver", "balanced", "performance"],
        "power.ac.profile": ["keep", "powerSaver", "balanced", "performance"],
        "power.stayAwakeLimit": ["1h", "unplug", "manual"],
        "power.lowBatteryLevel": [10, 15, 20, 25],
        "appearance.fontScale": [0.9, 1, 1.1, 1.25],
        "launcher.searchEngine": ["duckduckgo", "google", "startpage", "wikipedia"]
    })

    function expandHome(path) {
        return path.startsWith("~/") ? Quickshell.env("HOME") + path.slice(1) : path
    }

    // An index loop rather than for…of, like put() below: value() runs in every binding
    // that reads a setting, and the iterator protocol was half a call's cost.
    function lookup(source, path) {
        const parts = path.split(".")
        let node = source
        for (let i = 0; i < parts.length; ++i) {
            if (node === null || node === undefined || typeof node !== "object") return undefined
            node = node[parts[i]]
        }
        return node
    }

    function value(path) {
        const stored = lookup(data, path)
        const fallback = lookup(defaults, path)
        if (stored === undefined || stored === null || typeof stored !== typeof fallback) return fallback
        const choices = allowed[path]
        if (choices && choices.indexOf(stored) < 0) return fallback
        return stored
    }

    // The value a setting starts at.
    function defaultOf(path) {
        return lookup(defaults, path)
    }

    function set(path, newValue) {
        const fallback = lookup(defaults, path)
        if (fallback === undefined || typeof newValue !== typeof fallback) {
            console.warn("buchhwin-shell: rejected setting", path)
            return false
        }
        const choices = allowed[path]
        if (choices && choices.indexOf(newValue) < 0) return false
        if (unchanged(path, newValue)) return true
        const next = nextDocument([path])
        put(next, path, newValue)
        data = next
        if (loaded) scheduleWrite(next)
        else keepEarly(path, newValue)
        return true
    }

    // A value already set is no change: no new `data` (which reruns every value() binding),
    // no write. Before the file is in it still counts: an early value is
    // laid over the file once read, and the file may hold another.
    function unchanged(path, newValue) {
        return loaded && value(path) === newValue
    }

    function put(doc, path, newValue) {
        const parts = path.split(".")
        let node = doc
        for (let i = 0; i < parts.length - 1; ++i) node = node[parts[i]]
        node[parts[parts.length - 1]] = newValue
    }

    // Changes asked for before settings.json has been read (IPC, a key at login) are live at
    // once and kept here, then put on top of the file once it is in - not written as the
    // defaults plus one change over the whole file.
    property var earlyValues: ({})
    function keepEarly(path, newValue) {
        const next = Object.assign({}, earlyValues)
        next[path] = newValue
        earlyValues = next
    }
    // From the load, so the write goes through the timer.
    function applyEarly() {
        const paths = Object.keys(earlyValues)
        if (!paths.length) return
        const next = sanitized()
        for (const path of paths) put(next, path, earlyValues[path])
        earlyValues = ({})
        data = next
        dataSanitized = true
        scheduleWrite(next)
    }

    // One write per turn of the event loop, never from inside the load that is finishing:
    // two writes in a turn or a write during a read get dropped ("got operation finished from
    // dropped operation", which fails the smoke test). The text is taken when the write is
    // asked for, so a reload in between cannot put older settings back on disk.
    property string pendingText: ""
    function scheduleWrite(next) {
        if (readOnly) return
        pendingText = JSON.stringify(next, null, 2) + "\n"
        writeTimer.restart()
    }

    // settings.json is there but could not be read (wrong mode, owned by root, a directory):
    // the defaults run, but nothing is written over the unread file, and the log says why
    // once. A read that works later ends it.
    property bool readOnly: false
    property string readOnlyReason: ""
    // The file did not parse at the first read, so what is set is the defaults.
    property bool defaultsOnly: false
    // What is set is the user's: LayoutService decides a first start only then.
    readonly property bool trusted: loaded && !readOnly && !defaultsOnly
    function refuseWrites(reason) {
        if (!readOnly)
            console.warn("buchhwin-shell: settings.json is not readable (" + reason
                         + "): running on what is set, and changes are not saved until it is")
        readOnly = true
        readOnlyReason = reason
        // A write asked for before the read failed goes with the rest.
        writeTimer.stop()
        pendingText = ""
    }
    // A failed write (readable but not replaceable) says so once per start; the change is
    // live until the shell restarts.
    property bool saveFailedWarned: false
    // Why the last write failed, "" once one went through: Settings shows a sign for it.
    property string saveFailedReason: ""
    function noteSaveFailed(reason) {
        saveFailedReason = String(reason || "error")
        if (saveFailedWarned) return
        saveFailedWarned = true
        console.warn("buchhwin-shell: settings.json could not be written (" + reason
                     + "): changes are lost when the shell restarts")
    }
    // The file as last read or written, unknown keys included; "" while there is none
    // (LayoutService's first start). Kept here: the FileView's text() stays empty for a file
    // that did not exist at its first read.
    property string fileText: ""
    // The last few writes of ours the watch has not read back yet: a read of an older one
    // must not put it back over a newer one.
    property var ownWrites: []
    Timer {
        id: writeTimer
        interval: 0
        onTriggered: {
            if (unreadableBackup.running || root.readOnly) return
            settingsFile.setText(root.pendingText)
            root.fileText = root.pendingText
            root.ownWrites = root.ownWrites.concat([root.pendingText]).slice(-4)
        }
    }
    // The copy is as private as the file (see keepPrivate). Without the copy nothing is
    // written over the file, the only copy then, until it reads (load).
    readonly property string noBackup: "its copy settings.json.bad could not be made"
    Process {
        id: unreadableBackup
        command: ["sh", "-c", "cp -f -- \"$1\" \"$2\" && chmod 600 -- \"$2\"", "sh",
                  settingsFile.path, settingsFile.path + ".bad"]
        stderr: ErrorLog { label: "SettingsService.unreadableBackup" }
        onExited: code => {
            if (code !== 0) root.refuseWrites(root.noBackup)
            else if (root.pendingText.length) writeTimer.restart()
        }
    }

    // Several keys in one write. True when any key was taken,
    // even if every one was set already (see unchanged).
    function setAll(values) {
        const written = []
        let taken = false
        for (const path of Object.keys(values || {})) {
            const newValue = values[path]
            const fallback = lookup(defaults, path)
            if (fallback === undefined || typeof newValue !== typeof fallback) {
                console.warn("buchhwin-shell: rejected setting", path)
                continue
            }
            const choices = allowed[path]
            if (choices && choices.indexOf(newValue) < 0) continue
            taken = true
            if (!unchanged(path, newValue)) written.push(path)
        }
        if (!written.length) return taken
        const next = nextDocument(written)
        for (const path of written) put(next, path, values[path])
        data = next
        if (loaded) scheduleWrite(next)
        else written.forEach(path => keepEarly(path, lookup(next, path)))
        return true
    }

    // The document a write starts from. The first write after a load rebuilds it from the
    // defaults (unknown keys go); later ones copy only the groups on the way to the changed
    // keys and share the rest. `data` is never changed in place: a binding holding an old
    // group keeps it as it was.
    property bool dataSanitized: false
    function nextDocument(paths) {
        if (!dataSanitized) {
            dataSanitized = true
            return sanitized()
        }
        const next = Object.assign({}, data)
        for (const path of paths) {
            const parts = path.split(".")
            let node = next
            let old = data
            for (let i = 0; i < parts.length - 1; ++i) {
                old = old ? old[parts[i]] : undefined
                // A group copied once per write, even for two keys in it.
                if (node[parts[i]] === old) node[parts[i]] = Object.assign({}, old)
                node = node[parts[i]]
            }
        }
        return next
    }

    // Rebuild the document from defaults so unknown or malformed keys are dropped.
    function sanitized() {
        const result = {}
        for (const section of Object.keys(defaults)) {
            result[section] = typeof defaults[section] === "object"
                ? sanitizedNode(defaults[section], section) : defaults[section]
        }
        return result
    }

    // Nested groups (such as power.battery) are rebuilt the same way.
    function sanitizedNode(node, prefix) {
        const result = {}
        for (const key of Object.keys(node)) {
            const path = prefix + "." + key
            result[key] = node[key] !== null && typeof node[key] === "object" ? sanitizedNode(node[key], path) : value(path)
        }
        return result
    }

    // A reload can catch the file while it is being replaced (empty, missing or
    // half written). Once loaded, such reads keep the current settings instead
    // of falling back to defaults, which the next change would write to disk.
    function load() {
        const text = settingsFile.text()
        if (loaded && !text.trim().length) return
        // A read that works ends a refusal (refuseWrites), also when the text is unchanged;
        // not the same unparsed text read again while it has no copy.
        if (!(readOnlyReason === noBackup && text === fileText)) {
            readOnly = false
            readOnlyReason = ""
        }
        // The watch reads back every write of our own; that text is what `data` already
        // holds, and a fresh `data` would rerun every value() binding for nothing.
        if (loaded && text === fileText) { ownWrites = []; return }
        if (loaded && ownWrites.indexOf(text) >= 0) return
        fileText = text
        ownWrites = []
        try {
            data = text.trim().length ? Removed.migrate(JSON.parse(text)) : defaults
            dataSanitized = false
            defaultsOnly = false
        } catch (error) {
            if (loaded) {
                console.warn("buchhwin-shell: settings file unreadable, keeping current settings:", error.message)
                return
            }
            // A file that never parsed (a hand-edit typo) is still the user's: copied aside
            // first, so the next change does not overwrite the only copy.
            // The message alone: the QML test runner fails on a logged "SyntaxError".
            console.warn("buchhwin-shell: settings unreadable, using defaults (kept as settings.json.bad):", error.message)
            unreadableBackup.running = true
            data = defaults
            dataSanitized = false
            defaultsOnly = true
        }
        applyEarly()
        loaded = true
    }

    // settings.json is the user's alone (0600): it holds the weather place's coordinates,
    // and a home that is not 0700 shows every file. The atomic write keeps the mode, so this
    // runs once at the first read and once after the first write of a start. Not from the
    // lock process, which only reads.
    property bool privateRead: false
    property bool privateWritten: false
    function keepPrivate(written) {
        if (LockLogic.lockProcess(Quickshell) || (written ? privateWritten : privateRead)) return
        if (written) privateWritten = true
        else privateRead = true
        Quickshell.execDetached(["chmod", "600", "--", settingsFile.path])
    }

    // The shell's three directories are the user's alone too, once a start (`install -d`
    // makes a missing one at 0700 and sets an existing one). Not from the lock process.
    Component.onCompleted: {
        if (LockLogic.lockProcess(Quickshell)) return
        Quickshell.execDetached(["install", "-d", "-m", "700", "--", Paths.configDir, Paths.stateDir, Paths.cacheDir])
    }

    FileView {
        id: settingsFile
        path: Paths.configDir + "/settings.json"
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onLoaded: { root.load(); root.keepPrivate(false) }
        // Only a missing file is a first start; any other failure is a file that must not be
        // replaced (refuseWrites). A refused file deleted leaves nothing to write over: the
        // next change makes it anew.
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) root.refuseWrites(FileViewError.toString(error))
            else {
                root.readOnly = false
                root.readOnlyReason = ""
            }
            root.applyEarly()
            root.loaded = true
        }
        onFileChanged: reload()
        onSaved: { root.saveFailedReason = ""; root.keepPrivate(true) }
        onSaveFailed: error => root.noteSaveFailed(FileViewError.toString(error))
    }
}
