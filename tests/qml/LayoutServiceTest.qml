import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// LayoutService itself, against the runner's sandboxed XDG_CONFIG_HOME: a
// missing layout.json loads as an empty, writable layout; two edits in one
// turn of the event loop are one pending text and one write; and the write
// lands in layout.json with both. The load is asynchronous (the file is
// missing, and `loadFailed` is what loads the empty layout), so it is polled
// for rather than assumed - and so is the write, which is a zero-interval
// Timer and an asynchronous file operation away. Then the placement reports:
// a widget window reports its rectangle on every change of its geometry, and
// the same rectangle twice must not announce itself twice. Then the notch
// options: settings, but changed where an undo is within reach (the editor,
// Bar & notch), so `changeNotch` takes an undo step and `undo` brings them
// back. And its own write, read back by the file's watch, is not loaded again.
// Then a desktop mode undone. Then the dock: a preset undone with its
// options, a change that changes nothing takes no step, and the dock's own
// pieces stay on the dock, once. Then the cost of an edit: what is written is
// the config as it is, an edit tells only what it changed (the notch, the
// dock and the lock screen hear nothing of a bar edit), an appearance setting
// is no layout edit at all since the modes went, the profile in use asked
// for again is no step, and a step is the one desktop, not the whole layout.
// Then undo and the appearance: an unrelated Ctrl+Z keeps the gaps set
// since, and a Reset undone brings the profile's desktop back. Last,
// layout.json is the user's alone (0600).
ShellRoot {
    id: root
    property int waits: 0
    property int tries: 0
    property int rectSignals: 0
    property int dockRectSignals: 0
    // What each LayoutService surface announced, by name.
    property var heard: ({})
    property var settingPaths: []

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
        function onPlacementRectsChanged() { root.rectSignals += 1 }
        function onDockItemRectsChanged() { root.dockRectSignals += 1 }
        function onNotchLayoutChanged() { root.hear("notch") }
        function onDockLayoutChanged() { root.hear("dock") }
        function onLockLayoutChanged() { root.hear("lock") }
        function onBarChanged() { root.hear("bar") }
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

    function activeBar(document) {
        return document.profiles[LayoutService.activeProfile].bar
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
            T.eq(LayoutService.setBarOption("edge", "bottom"), true, "a bar option is taken")
            T.eq(LayoutService.setBarOption("style", "bar"), true, "and a second one in the same turn")
            const pending = root.activeBar(JSON.parse(LayoutService.pendingText))
            T.eq(pending.edge, "bottom", "one pending text holds the first")
            T.eq(pending.style, "bar", "and the second")
            T.eq(LayoutService.bar.edge, "bottom", "the value is live before the write")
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
            const bar = parsed ? root.activeBar(parsed) : null
            if ((!bar || bar.edge !== "bottom" || bar.style !== "bar") && root.tries < 50) return
            stop()
            T.ok(parsed !== null, "layout.json was written in the sandbox")
            T.ok(bar !== null && bar.edge === "bottom", "the file holds the first option")
            T.ok(bar !== null && bar.style === "bar", "and the second")
            readBack.start()
        }
    }

    // The watch reads that write back; by now it has. The text is what the
    // service holds already, so it is not parsed again, and no revision
    // re-runs every binding on the layout.
    Timer {
        id: readBack
        interval: 300
        onTriggered: {
            written.reload()
            T.eq(LayoutService.fileText, written.text(), "the service knows the file as it wrote it")
            const revision = LayoutService.revision
            LayoutService.load()
            T.eq(LayoutService.revision, revision, "reading its own write back changes nothing")
            // Two writes of ours, A then B, and the watch reads A late: an
            // older own write is not loaded over the newer one.
            root.newer = LayoutService.fileText
            root.older = JSON.stringify(JSON.parse(root.newer)) + "\n"
            LayoutService.ownWrites = [root.older, root.newer]
            root.revisionBefore = LayoutService.revision
            putBack.command = ["sh", "-c", "umask 077; printf '%s' \"$2\" > \"$1.tmp\" && mv -f -- \"$1.tmp\" \"$1\"", "sh", Paths.configDir + "/layout.json", root.older]
            putBack.running = true
        }
    }
    property string newer: ""
    property string older: ""
    property int revisionBefore: 0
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
                T.eq([LayoutService.fileText === root.newer, LayoutService.revision], [true, root.revisionBefore],
                     "a late read of an older own write is not loaded")
                putBack.command = ["sh", "-c", "umask 077; printf '%s' \"$2\" > \"$1.tmp\" && mv -f -- \"$1.tmp\" \"$1\"", "sh", Paths.configDir + "/layout.json", root.newer]
                putBack.running = true
                return
            }
            // The watch reads the newest write back in its own time: a slow
            // runner (CI) takes longer than 300 ms, so wait for it, 6 s at most.
            if (LayoutService.ownWrites.length > 0 && root.putBacks < 22)
                return lateRead.start()
            T.eq([LayoutService.ownWrites.length, LayoutService.revision], [0, root.revisionBefore],
                 "the newest read back ends the list, and loads nothing either")
            placementReports.start()
        }
    }

    // Its own turn, after the write above has landed, like the phase below.
    Timer {
        id: placementReports
        interval: 50
        onTriggered: {
            const rect = { x: 10, y: 20, width: 300, height: 40 }
            root.rectSignals = 0
            LayoutService.reportRect("screen-a", "widget-1", rect)
            T.eq(root.rectSignals, 1, "a placement report announces itself")
            T.eq(LayoutService.placementRects["screen-a/widget-1"].width, 300, "and is kept")
            LayoutService.reportRect("screen-a", "widget-1", { x: 10, y: 20, width: 300, height: 40 })
            T.eq(root.rectSignals, 1, "the same rectangle again does not announce itself a second time")
            LayoutService.reportRect("screen-a", "widget-1", { x: 10, y: 20, width: 300, height: 48 })
            T.eq(root.rectSignals, 2, "a rectangle with one side changed does")
            LayoutService.reportRect("screen-b", "widget-1", { x: 10, y: 20, width: 300, height: 48 })
            T.eq(root.rectSignals, 3, "and so does the same rectangle on another screen")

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
            notchOptions.start()
        }
    }

    // Its own turn of the event loop, after the layout write above has landed:
    // one FileView write per turn (docs/testing.md, Pitfalls).
    Timer {
        id: notchOptions
        interval: 50
        onTriggered: {
            const cases = [
                ["notch.reserve", !SettingsService.value("notch.reserve")],
                // The Shape row on Settings > Bar & notch.
                ["notch.shape", SettingsService.value("notch.shape") === "pill" ? "notch" : "pill"],
                ["notch.size", SettingsService.value("notch.size") === "large" ? "small" : "large"],
                ["notch.fullscreen", SettingsService.value("notch.fullscreen") === "show" ? "hide" : "show"]
            ]
            for (let i = 0; i < cases.length; i++) {
                const key = cases[i][0]
                const next = cases[i][1]
                const before = SettingsService.value(key)
                const depth = LayoutService.undoStack.length
                T.eq(LayoutService.changeNotch(key, next), true, key + " is a notch option")
                T.eq(SettingsService.value(key), next, key + " is set")
                T.eq(LayoutService.undoStack.length, depth + 1, key + " took one undo step")
                LayoutService.undo()
                T.eq(SettingsService.value(key), before, key + " comes back with undo")
                T.eq(LayoutService.undoStack.length, depth, key + " and the step is gone")
            }
            T.eq(LayoutService.changeNotch("notch.screens", "DP-1"), false,
                 "a notch setting that is not a layout option is refused")
            // The value an option has already, as the editor's segments
            // re-emit it: no undo step that undoes nothing.
            const same = LayoutService.undoStack.length
            T.eq(LayoutService.changeNotch("notch.hoverMode", SettingsService.value("notch.hoverMode")), true, "a notch option set to its own value")
            T.eq(LayoutService.setBarOption("scale", LayoutService.bar.scale), true, "a bar option set to its own value")
            T.eq(LayoutService.undoStack.length, same, "take no undo step")
            desktopUndo.start()
        }
    }

    // The desktop mode is a layout edit like the rest: one step, and undo
    // brings the surface back. The widgets show beside any of the three.
    Timer {
        id: desktopUndo
        interval: 50
        onTriggered: {
            const first = LayoutService.desktopMode
            const other = first === "none" ? "pills" : "none"
            const depth = LayoutService.undoStack.length
            T.eq(LayoutService.setDesktopMode(other), true, "another desktop mode")
            T.eq([LayoutService.desktopMode, LayoutService.undoStack.length], [other, depth + 1], "is set, in one step")
            T.eq(L.desktopOf(LayoutService.config, LayoutService.activeProfile).desktopMode, other, "on the profile in use")
            T.eq(LayoutService.shows.widgets, true, "and the widgets show with it")
            T.eq(LayoutService.setDesktopMode("widgets"), false, "the old \"widgets\" is no desktop mode to set")
            LayoutService.undo()
            T.eq([LayoutService.desktopMode, LayoutService.undoStack.length], [first, depth], "undo brings the first back")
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
    // preset. A pin or a move that changes nothing takes no step, and the
    // dock's own pieces stay on the dock, once.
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
            T.eq(LayoutService.setBarOption("scale", LayoutService.bar.scale === 1.15 ? 1.2 : 1.15), true, "an unrelated edit")
            LayoutService.undo()
            T.eq(SettingsService.value("dock.span"), "full", "its undo leaves the dock's options as Settings > Dock set them")

            const steps = LayoutService.undoStack.length
            T.eq(LayoutService.dockPin(LayoutService.dockLayout.pins[0], 0), false, "a pin moved to where it is changes nothing")
            T.eq(LayoutService.dockPin("bad/id"), false, "an id no entry can have is refused")
            T.eq(LayoutService.undoStack.length, steps, "and neither takes a step")
            const citrix = "Citrix_subscribed_XenApp 7.x.RDS-Sample $S101-255"
            T.eq(LayoutService.dockPin(citrix), true, "a Citrix app is pinned")
            T.ok(LayoutService.dockLayout.pins.indexOf(citrix) >= 0, "and is on the dock")

            T.eq(LayoutService.pillAdd("bar", "center", "apps", ""), false, "the dock's apps are not put on the bar")
            T.eq(LayoutService.barAddPill("center", "start", ""), false, "nor its start button")
            T.eq(LayoutService.addWidget("", "apps"), "", "nor on the desktop")
            T.eq([LayoutService.quickAdd("start"), LayoutService.dashboardAdd("apps"), LayoutService.notchAdd("apps", "expanded")],
                 [false, false, false], "nor in the control center, the dashboard or the notch")
            T.ok(L.dockHasType(LayoutService.dockLayout, "apps"), "the dock has its apps")
            T.eq(LayoutService.pillAdd("dock", "left", "apps", ""), false, "and gets no second one")
            T.eq(LayoutService.pillAdd("dock", "left", "start", ""), true, "a start button is added")
            T.eq(LayoutService.pillAddItem("dock", LayoutService.dockLayout.left[0].id, "start", ""), false, "once")
            editCost.start()
        }
    }

    // What an edit costs and whom it tells.
    Timer {
        id: editCost
        interval: 50
        onTriggered: {
            T.eq(LayoutService.setBarOption("scale", 1.3), true, "a bar edit")
            T.eq(LayoutService.pendingText, JSON.stringify(L.sanitize(LayoutService.config), null, 2) + "\n",
                 "the text written is the config as it is, checked once")
            const step = JSON.parse(LayoutService.undoStack[LayoutService.undoStack.length - 1])
            T.eq([("profiles" in step.config), step.desktop.profile, step.desktop.value.desktopMode],
                 [false, LayoutService.activeProfile, LayoutService.desktopMode],
                 "its undo step holds the desktop in use, not the whole layout")
            T.ok(LayoutService.undoStack[LayoutService.undoStack.length - 1].length < JSON.stringify(LayoutService.undoConfig()).length,
                 "and is smaller than the whole layout")

            root.listen()
            T.eq(LayoutService.setBarOption("scale", 1.15), true, "another")
            T.eq([root.heard.bar || 0, root.heard.notch || 0, root.heard.dock || 0, root.heard.lock || 0, root.heard.quick || 0],
                 [1, 0, 0, 0, 0], "a bar edit tells the bar, and not the notch, the dock, the lock screen or the tiles")

            // The blur, the gaps and the animations were a mode's until round
            // 20 and every change of them an edit of the layout. They are
            // ordinary settings now.
            root.listen()
            const blur = SettingsService.value("appearance.blurStrength") === 0.25 ? 0.35 : 0.25
            const revision = LayoutService.revision
            const text = LayoutService.pendingText
            SettingsService.set("appearance.blurStrength", blur)
            T.eq([LayoutService.revision, LayoutService.pendingText === text], [revision, true],
                 "an appearance setting is no layout edit and no layout write")
            T.eq([root.heard.bar || 0, root.heard.notch || 0, root.heard.dock || 0, root.heard.lock || 0],
                 [0, 0, 0, 0], "and tells no surface")

            const depth = LayoutService.undoStack.length
            root.listen()
            T.eq(LayoutService.setActiveProfile(LayoutService.activeProfile), true, "the profile in use asked for again")
            T.eq([LayoutService.undoStack.length, root.settingPaths.length, LayoutService.revision], [depth, 0, revision],
                 "takes no step, writes no setting and changes nothing")

            // Several widgets removed at once (the editor's selection): one edit.
            const screen = Quickshell.screens.length ? Quickshell.screens[0].name : "screen-a"
            const first = LayoutService.addWidget(screen, "clock")
            const second = LayoutService.addWidget(screen, "date")
            const revisionBefore = LayoutService.revision
            T.eq(LayoutService.removeItems([first, second]), true, "two widgets removed")
            T.eq([LayoutService.widget(first), LayoutService.widget(second), LayoutService.revision - revisionBefore],
                 [null, null, 1], "in one edit")
            appearanceUndo.start()
        }
    }

    // An appearance setting takes no step, and an unrelated Ctrl+Z leaves it
    // as it was set since. A Reset of a profile is a step of the profile
    // level, and undone it brings the profile's desktop back.
    Timer {
        id: appearanceUndo
        interval: 50
        onTriggered: {
            SettingsService.set("appearance.gapsOut", 5)
            // An edge the bar is not at: one it has already takes no step.
            T.eq(LayoutService.setBarOption("edge", LayoutService.bar.edge === "top" ? "bottom" : "top"), true, "an edit")
            SettingsService.set("appearance.gapsOut", 13)
            LayoutService.undo()
            T.eq(SettingsService.value("appearance.gapsOut"), 13, "undoing it keeps the gaps set since")

            // A profile of the user's, not in use: its Reset is the
            // template's desktop, and starts no shipped setup.
            const name = LayoutService.addProfile("Studio")
            T.eq(name, "studio", "a profile of the user's")
            T.eq(L.desktopOf(LayoutService.config, name).desktopMode, "notch", "made from the template: the notch")
            LayoutService.config = L.edit(LayoutService.config, name, desktop => { desktop.desktopMode = "pills" })
            T.eq(L.desktopOf(LayoutService.config, name).desktopMode, "pills", "changed")
            T.eq(LayoutService.resetProfile(name), true, "Reset")
            T.eq(L.desktopOf(LayoutService.config, name).desktopMode, "notch", "back to the template's desktop")
            T.eq(SettingsService.value("appearance.gapsOut"), 13, "and the settings in use stay")
            LayoutService.undo()
            T.eq(L.desktopOf(LayoutService.config, name).desktopMode, "pills", "undone, its desktop is back")
            T.eq(LayoutService.desktopSummary(name), "Bar", "as the line under its card says")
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
