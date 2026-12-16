import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// LayoutService itself, against the runner's sandboxed XDG_CONFIG_HOME: a
// missing layout.json loads as an empty, writable layout; two edits in one
// turn of the event loop (two apps pinned to the dock - the one edit left
// beside the profile level since the layout editor went in round 26) are one
// pending text and one write; and the write lands in layout.json with both.
// The load is asynchronous (the file is missing, and `loadFailed` is what
// loads the empty layout), so it is polled for rather than assumed - and so
// is the write, which is a zero-interval Timer and an asynchronous file
// operation away. Its own write, read back by the file's watch, is not
// loaded again. Then the places the dock's items report. Then the dock: a
// preset undone with its options, a change that changes nothing takes no
// step. Then the cost of an edit: what is written is the config as it is, an
// edit tells only what it changed (the tiles, the notch and the lock screen
// hear nothing of a dock edit), an appearance setting is no layout edit at
// all, the profile in use asked for again is no step, and a step is the dock
// alone, not the whole layout. Then undo and the appearance: an unrelated
// Ctrl+Z keeps the gaps set since, and a Reset of a profile goes back to the
// factory desktop and takes no step. Last, layout.json is the user's alone
// (0600).
ShellRoot {
    id: root
    property int waits: 0
    property int tries: 0
    property int dockRectSignals: 0
    // What each LayoutService surface announced, by name.
    property var heard: ({})
    property var settingPaths: []
    // The two apps the first edits pin.
    property var pinned: ["org.example.First", "org.example.Second"]

    function hear(name) {
        const next = Object.assign({}, heard)
        next[name] = (next[name] || 0) + 1
        heard = next
    }
    function listen() {
        heard = ({})
        settingPaths = []
    }

    Connections {
        target: LayoutService
        function onDockItemRectsChanged() { root.dockRectSignals += 1 }
        function onNotchLayoutChanged() { root.hear("notch") }
        function onDockLayoutChanged() { root.hear("dock") }
        function onLockLayoutChanged() { root.hear("lock") }
        function onQuickChanged() { root.hear("quick") }
    }
    Connections {
        target: SettingsService
        function onSettingChanged(path, value) { root.settingPaths = root.settingPaths.concat([path]) }
    }

    FileView {
        id: written
        path: Paths.configDir + "/layout.json"
        blockLoading: true
        printErrors: false
    }

    function pinsOf(document) {
        return document.dock && Array.isArray(document.dock.pins) ? document.dock.pins : null
    }
    // A dock pin moved to the front: changes something every time, and takes
    // one undo step.
    function movePin() {
        const pins = LayoutService.dockLayout.pins
        return LayoutService.dockPin(pins[pins.length - 1], 0)
    }

    Timer {
        id: ready
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            // Settled too: a first start applies the shipped Default, and
            // its writes would land in the middle of the ones below.
            const there = LayoutService.loaded && LayoutService.stateSettled && !LayoutService.builtinApplying.length
            if (!there && root.waits < 250) return
            stop()
            T.ok(LayoutService.loaded, "the layout loads in the sandbox (" + Paths.configDir + ")")
            T.eq(LayoutService.readOnly, false, "a missing file is an empty layout, not a read-only one")
            T.eq(LayoutService.dockPin(root.pinned[0]), true, "an app pinned is taken")
            T.eq(LayoutService.dockPin(root.pinned[1]), true, "and a second one in the same turn")
            const pending = root.pinsOf(JSON.parse(LayoutService.pendingText))
            T.ok(pending.indexOf(root.pinned[0]) >= 0, "one pending text holds the first")
            T.ok(pending.indexOf(root.pinned[1]) >= 0, "and the second")
            T.ok(root.pinned.every(pin => LayoutService.dockLayout.pins.indexOf(pin) >= 0), "the value is live before the write")
            settle.start()
        }
    }

    Timer {
        id: settle
        interval: 100
        repeat: true
        onTriggered: {
            root.tries += 1
            written.reload()
            let parsed = null
            try { parsed = JSON.parse(written.text()) } catch (error) { parsed = null }
            const pins = parsed ? root.pinsOf(parsed) : null
            const there = pin => pins !== null && pins.indexOf(pin) >= 0
            if (!(there(root.pinned[0]) && there(root.pinned[1])) && root.tries < 50) return
            stop()
            T.ok(parsed !== null, "layout.json was written in the sandbox")
            T.ok(there(root.pinned[0]), "the file holds the first edit")
            T.ok(there(root.pinned[1]), "and the second")
            readBack.start()
        }
    }

    // The watch reads that write back; by now it has. The text is what the
    // service holds already, so it is not parsed again, and no new config
    // re-runs every binding on the layout.
    Timer {
        id: readBack
        interval: 300
        onTriggered: {
            written.reload()
            T.eq(LayoutService.fileText, written.text(), "the service knows the file as it wrote it")
            const config = LayoutService.config
            LayoutService.load()
            T.ok(LayoutService.config === config, "reading its own write back changes nothing")
            // Two writes of ours, A then B, and the watch reads A late: an
            // older own write is not loaded over the newer one.
            root.newer = LayoutService.fileText
            root.older = JSON.stringify(JSON.parse(root.newer)) + "\n"
            LayoutService.ownWrites = [root.older, root.newer]
            root.configBefore = LayoutService.config
            putBack.command = ["sh", "-c", "umask 077; printf '%s' \"$2\" > \"$1.tmp\" && mv -f -- \"$1.tmp\" \"$1\"", "sh", Paths.configDir + "/layout.json", root.older]
            putBack.running = true
        }
    }
    property string newer: ""
    property string older: ""
    property var configBefore: null
    property int putBacks: 0
    Process {
        id: putBack
        onExited: lateRead.start()
    }
    Timer {
        id: lateRead
        interval: 300
        onTriggered: {
            root.putBacks += 1
            if (root.putBacks === 1) {
                T.eq([LayoutService.fileText === root.newer, LayoutService.config === root.configBefore], [true, true],
                     "a late read of an older own write is not loaded")
                putBack.command = ["sh", "-c", "umask 077; printf '%s' \"$2\" > \"$1.tmp\" && mv -f -- \"$1.tmp\" \"$1\"", "sh", Paths.configDir + "/layout.json", root.newer]
                putBack.running = true
                return
            }
            // The watch reads the newest write back in its own time: a slow
            // runner (CI) takes longer than 300 ms, so wait for it, 6 s at most.
            if (LayoutService.ownWrites.length > 0 && root.putBacks < 22)
                return lateRead.start()
            // Never heard by then (the CI's container: the watch missed the
            // file renamed over the watched one): read it as the watch would.
            if (LayoutService.ownWrites.length > 0 && root.putBacks === 22) {
                LayoutService.reread()
                return lateRead.start()
            }
            T.eq([LayoutService.ownWrites.length, LayoutService.config === root.configBefore], [0, true],
                 "the newest read back ends the list, and loads nothing either")
            placementReports.start()
        }
    }

    // Its own turn, after the write above has landed, like the phase below.
    Timer {
        id: placementReports
        interval: 50
        onTriggered: {
            // The dock's items report where they are (Pill.reportRects) for
            // the start menu and the panels a key opens out of them.
            root.dockRectSignals = 0
            const start = { x: 0, y: 1040, width: 40, height: 40 }
            LayoutService.reportDockItemRect("screen-a", "start", start)
            T.eq([root.dockRectSignals, LayoutService.dockItemRect("screen-a", "start")], [1, start], "a dock item's place is kept")
            LayoutService.reportDockItemRect("screen-a", "start", { x: 0, y: 1040, width: 40, height: 40 })
            T.eq(root.dockRectSignals, 1, "the same place again announces nothing")
            T.eq(LayoutService.dockItemRect("screen-b", "start"), null, "by screen")
            LayoutService.reportDockItemRect("screen-a", "start", null)
            T.eq([root.dockRectSignals, LayoutService.dockItemRect("screen-a", "start")], [2, null], "null takes it away")
            LayoutService.reportDockItemRect("screen-a", "clock", null)
            T.eq(root.dockRectSignals, 2, "and taking away what is not there announces nothing")
            T.eq(["org.example.App", "Citrix_subscribed_XenApp 7.x.RDS-Sample $S101-255", "@files", "bad/id", "-x", "", "@nothing"]
                     .map(id => LayoutService.dockPinnable(id)),
                 [true, true, true, false, false, false, false], "which ids the dock would take as a pin")
            dockSteps.start()
        }
    }

    function dockTypes() {
        const dock = LayoutService.dockLayout
        return ["left", "center", "right"].map(zone => dock[zone].map(pill => pill.items.map(item => item.type).join("+")).join(" "))
    }

    // A dock preset is one step, the layout and the dock.* settings
    // together: undone, the zones came back and the taskbar's options
    // stayed. The step carries them itself, so an unrelated Ctrl+Z leaves
    // what Settings > Dock set alone. The user's own pins stay through a
    // preset. A pin or a move that changes nothing takes no step.
    Timer {
        id: dockSteps
        interval: 50
        onTriggered: {
            T.ok(LayoutService.dockPreset("taskbar") !== null, "the taskbar preset is read")
            const before = { "dock.visibility": "intellihide", "dock.span": "fit", "dock.iconSize": 48, "dock.margin": 8,
                             "dock.enabled": false }
            SettingsService.setAll(before)
            T.eq(LayoutService.dockPin("org.example.Mine"), true, "an app of the user's pinned")
            const pins = LayoutService.dockLayout.pins.slice()
            const zones = dockTypes()
            const depth = LayoutService.undoStack.length
            T.eq(LayoutService.applyDockPreset("taskbar", true), true, "the taskbar applied, the dock switched on with it")
            T.eq([SettingsService.value("dock.span"), SettingsService.value("dock.visibility"), SettingsService.value("dock.enabled")],
                 ["full", "always", true], "with its options")
            T.ok(LayoutService.dockHasStart, "and its start button")
            T.eq(LayoutService.dockLayout.pins, pins, "the user's pins are kept")
            T.eq(LayoutService.undoStack.length, depth + 1, "one step")
            LayoutService.undo()
            for (const key of Object.keys(before))
                T.eq(SettingsService.value(key), before[key], "undo brings " + key + " back")
            T.eq(dockTypes(), zones, "and the zones")
            T.eq(LayoutService.undoStack.length, depth, "the step is gone")

            SettingsService.set("dock.span", "full")
            T.eq(root.movePin(), true, "an unrelated edit")
            LayoutService.undo()
            T.eq(SettingsService.value("dock.span"), "full", "its undo leaves the dock's options as Settings > Dock set them")

            const steps = LayoutService.undoStack.length
            T.eq(LayoutService.dockPin(LayoutService.dockLayout.pins[0], 0), false, "a pin moved to where it is changes nothing")
            T.eq(LayoutService.dockPin("bad/id"), false, "an id no entry can have is refused")
            T.eq(LayoutService.undoStack.length, steps, "and neither takes a step")
            const citrix = "Citrix_subscribed_XenApp 7.x.RDS-Sample $S101-255"
            T.eq(LayoutService.dockPin(citrix), true, "a Citrix app is pinned")
            T.ok(LayoutService.dockLayout.pins.indexOf(citrix) >= 0, "and is on the dock")
            T.ok(L.dockHasType(LayoutService.dockLayout, "apps"), "the dock has its apps")
            editCost.start()
        }
    }

    // What an edit costs and whom it tells.
    Timer {
        id: editCost
        interval: 50
        onTriggered: {
            T.eq(root.movePin(), true, "a dock edit")
            T.eq(LayoutService.pendingText, JSON.stringify(L.sanitize(LayoutService.config), null, 2) + "\n",
                 "the text written is the config as it is, checked once")
            const step = JSON.parse(LayoutService.undoStack[LayoutService.undoStack.length - 1])
            T.eq(Object.keys(step), ["dock"], "its undo step holds the dock alone, not the whole layout")

            root.listen()
            T.eq(root.movePin(), true, "another")
            T.eq([root.heard.quick || 0, root.heard.notch || 0, root.heard.dock || 0, root.heard.lock || 0],
                 [0, 0, 1, 0], "a dock edit tells the dock, and not the tiles, the notch or the lock screen")

            // The blur, the gaps and the animations were a mode's until round
            // 20 and every change of them an edit of the layout. They are
            // ordinary settings now.
            root.listen()
            const blur = SettingsService.value("appearance.blurStrength") === 0.25 ? 0.35 : 0.25
            const config = LayoutService.config
            const text = LayoutService.pendingText
            SettingsService.set("appearance.blurStrength", blur)
            T.eq([LayoutService.config === config, LayoutService.pendingText === text], [true, true],
                 "an appearance setting is no layout edit and no layout write")
            T.eq([root.heard.quick || 0, root.heard.notch || 0, root.heard.dock || 0, root.heard.lock || 0],
                 [0, 0, 0, 0], "and tells no surface")

            const depth = LayoutService.undoStack.length
            root.listen()
            T.eq(LayoutService.setActiveProfile(LayoutService.activeProfile), true, "the profile in use asked for again")
            T.eq([LayoutService.undoStack.length, root.settingPaths.length, LayoutService.config === config], [depth, 0, true],
                 "takes no step, writes no setting and changes nothing")
            appearanceUndo.start()
        }
    }

    // An appearance setting takes no step, and an unrelated Ctrl+Z leaves it
    // as it was set since. A Reset of a profile goes back to the factory
    // desktop and takes no step (until round 26 one the editor's Ctrl+Z
    // could take back).
    Timer {
        id: appearanceUndo
        interval: 50
        onTriggered: {
            SettingsService.set("appearance.gapsOut", 5)
            T.eq(root.movePin(), true, "an edit")
            SettingsService.set("appearance.gapsOut", 13)
            LayoutService.undo()
            T.eq(SettingsService.value("appearance.gapsOut"), 13, "undoing it keeps the gaps set since")

            // A profile of the user's, not in use: its Reset is the
            // factory desktop, and starts no shipped setup.
            const name = LayoutService.addProfile("Studio")
            T.eq(name, "studio", "a profile of the user's")
            const factory = L.quickTypes(L.defaultQuick())
            T.eq(L.quickTypes(L.desktopOf(LayoutService.config, name).quick), factory, "made with the factory desktop")
            const changed = JSON.parse(JSON.stringify(LayoutService.config))
            changed.profiles[name].quick = { quick: [{ id: "quick-zoom", items: [{ type: "zoom" }] }] }
            LayoutService.config = L.sanitize(changed)
            T.eq(L.quickTypes(L.desktopOf(LayoutService.config, name).quick), ["zoom"], "changed")
            const steps = LayoutService.undoStack.length
            T.eq(LayoutService.resetProfile(name), true, "Reset")
            T.eq(L.quickTypes(L.desktopOf(LayoutService.config, name).quick), factory, "back to the factory desktop")
            T.eq(SettingsService.value("appearance.gapsOut"), 13, "and the settings in use stay")
            T.eq(LayoutService.undoStack.length, steps, "with no undo step")
            fileMode.running = true
        }
    }

    Process {
        id: fileMode
        command: ["stat", "-c", "%a", "--", Paths.configDir + "/layout.json"]
        stdout: StdioCollector { id: modeText }
        onExited: {
            T.eq(modeText.text.trim(), "600", "layout.json is the user's alone")
            T.finish("LayoutService")
        }
    }
}
