import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// LayoutService against the runner's sandboxed XDG_CONFIG_HOME: a missing
// layout.json loads as an empty, writable layout; two edits in one event-loop
// turn (two apps pinned to the dock) are one pending text and one write, which
// lands with both. Load and write are asynchronous, so they are polled for;
// its own write read back by the watch is not loaded again. Then the dock
// items' places, the dock's apps (a no-op change is no edit), the cost of an
// edit (only what changed is told; an appearance setting is no layout edit),
// and layout.json being the user's alone (0600).
ShellRoot {
    id: root
    property int waits: 0
    property int tries: 0
    // What each LayoutService surface announced, by name.
    property var heard: ({})
    // The two apps the first edits pin.
    property var pinned: ["org.example.First", "org.example.Second"]

    function hear(name) {
        const next = Object.assign({}, heard)
        next[name] = (next[name] || 0) + 1
        heard = next
    }
    function listen() {
        heard = ({})
    }

    Connections {
        target: LayoutService
        function onNotchLayoutChanged() { root.hear("notch") }
        function onDockLayoutChanged() { root.hear("dock") }
        function onLockLayoutChanged() { root.hear("lock") }
        function onQuickChanged() { root.hear("quick") }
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
    // A dock pin moved to the front: changes something every time.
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
            const there = LayoutService.loaded && LayoutService.freshDecided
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
        onExited: {
            if (root.putBacks > 0) return lateRead.start()
            // The older write is read for certain, not only if the watch was quick:
            // read as the watch would, then checked once the test's own watch saw the
            // change (3 s at most where a watch misses the rename).
            root.watchedBefore = root.watched
            root.olderWaits = 0
            root.seenAt = 0
            LayoutService.reread()
            olderRead.start()
        }
    }
    // A watch of the test's own on the same file.
    property int watched: 0
    property int watchedBefore: 0
    property int olderWaits: 0
    property int seenAt: 0
    FileView {
        path: Paths.configDir + "/layout.json"
        watchChanges: true
        printErrors: false
        onFileChanged: root.watched += 1
    }
    Timer {
        id: olderRead
        interval: 50
        repeat: true
        onTriggered: {
            root.olderWaits += 1
            if (!root.seenAt && root.watched > root.watchedBefore) root.seenAt = root.olderWaits
            if (root.seenAt ? root.olderWaits < root.seenAt + 4 : root.olderWaits < 60) return
            stop()
            root.putBacks = 1
            // Without the guard the older text would be loaded and the list cleared.
            T.eq([LayoutService.fileText === root.newer, LayoutService.config === root.configBefore,
                  LayoutService.ownWrites.indexOf(root.newer) >= 0], [true, true, true],
                 "a late read of an older own write is not loaded, and the newer one is still awaited")
            putBack.command = ["sh", "-c", "umask 077; printf '%s' \"$2\" > \"$1.tmp\" && mv -f -- \"$1.tmp\" \"$1\"", "sh", Paths.configDir + "/layout.json", root.newer]
            putBack.running = true
        }
    }
    Timer {
        id: lateRead
        interval: 300
        onTriggered: {
            root.putBacks += 1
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
            T.eq(["org.example.App", "Citrix_subscribed_XenApp 7.x.RDS-Sample $S101-255", "@files", "bad/id", "-x", "", "@nothing"]
                     .map(id => L.dockPinName(id).length > 0),
                 [true, true, true, false, false, false, false], "which ids the dock would take as a pin")
            dockSteps.start()
        }
    }

    function dockTypes() {
        const dock = LayoutService.dockLayout
        return ["left", "center", "right"].map(zone => dock[zone].map(pill => pill.items.map(item => item.type).join("+")).join(" "))
    }

    // The dock is its apps alone, and only its pins change. A pin or a move that
    // changes nothing is no edit.
    Timer {
        id: dockSteps
        interval: 50
        onTriggered: {
            T.eq(dockTypes(), ["", "apps", ""], "the dock is its apps, in the middle")
            T.eq(LayoutService.dockPin("org.example.Mine"), true, "an app of the user's pinned")
            const config = LayoutService.config
            const text = LayoutService.pendingText
            T.eq(LayoutService.dockPin(LayoutService.dockLayout.pins[0], 0), false, "a pin moved to where it is changes nothing")
            T.eq(LayoutService.dockPin("bad/id"), false, "an id no entry can have is refused")
            T.eq([LayoutService.config === config, LayoutService.pendingText === text], [true, true], "and neither is an edit")
            const citrix = "Citrix_subscribed_XenApp 7.x.RDS-Sample $S101-255"
            T.eq(LayoutService.dockPin(citrix), true, "a Citrix app is pinned")
            T.ok(LayoutService.dockLayout.pins.indexOf(citrix) >= 0, "and is on the dock")
            T.eq(dockTypes(), ["", "apps", ""], "the dock still has its apps alone")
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

            root.listen()
            T.eq(root.movePin(), true, "another")
            T.eq([root.heard.quick || 0, root.heard.notch || 0, root.heard.dock || 0, root.heard.lock || 0],
                 [0, 0, 1, 0], "a dock edit tells the dock, and not the tiles, the notch or the lock screen")

            // Blur, gaps and animations are ordinary settings, not layout edits.
            root.listen()
            const blur = SettingsService.value("appearance.blurStrength") === 0.25 ? 0.35 : 0.25
            const config = LayoutService.config
            const text = LayoutService.pendingText
            SettingsService.set("appearance.blurStrength", blur)
            T.eq([LayoutService.config === config, LayoutService.pendingText === text], [true, true],
                 "an appearance setting is no layout edit and no layout write")
            T.eq([root.heard.quick || 0, root.heard.notch || 0, root.heard.dock || 0, root.heard.lock || 0],
                 [0, 0, 0, 0], "and tells no surface")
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
