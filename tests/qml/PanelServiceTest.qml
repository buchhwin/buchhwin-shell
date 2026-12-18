import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T

// PanelService's lazy panels and hand-backs: a panel built on its first open
// (`demanded`, the open waiting in `pending`), no scrim for a panel that is
// not there, a dialog's hand-back to a panel that went meanwhile, `onScreen`
// by name. A stand-in reports in as a ShellPanel does from its LazyLoader;
// no command runs. And shell.qml as it is: every `demanded` loader is a lazy
// panel, every lazy panel has its loader, each builds the panel of its id
// (or its open would wait forever), and a panel closed for a while is let go
// and built again on its next open.
ShellRoot {
    id: root
    // The dock menu's feature: the dock it opens from.
    property bool feature: true
    onFeatureChanged: if (!feature) PanelService.release("dockMenu")
    property int built: 0
    property int builtBefore: 0
    property int settingsBuilt: 0

    LazyLoader {
        active: root.feature && PanelService.demanded.dockMenu === true
        QtObject {
            Component.onCompleted: { root.built += 1; PanelService.reportPresent("dockMenu", true) }
            Component.onDestruction: PanelService.reportPresent("dockMenu", false)
        }
    }
    // A panel with no feature around it, as Settings is in shell.qml.
    LazyLoader {
        active: PanelService.demanded.settings === true
        QtObject {
            Component.onCompleted: { root.settingsBuilt += 1; PanelService.reportPresent("settings", true) }
            Component.onDestruction: PanelService.reportPresent("settings", false)
        }
    }

    // The runner copies the whole tree beside the test. A FileView per file: one
    // whose path changes can hand back the text it read before.
    Component { id: fileReader; FileView { blockLoading: true; printErrors: false } }
    function read(path) {
        const view = fileReader.createObject(root, { path: Quickshell.shellPath(path) })
        const text = view.text()
        view.destroy()
        return text
    }
    // Each `LazyLoader { ... }` of a file, to its closing brace.
    function loaderBlocks(text) {
        const blocks = []
        let from = text.indexOf("LazyLoader {")
        while (from >= 0) {
            let depth = 0
            let end = from
            for (; end < text.length; end++) {
                if (text[end] === "{") depth += 1
                else if (text[end] === "}" && --depth === 0) break
            }
            blocks.push(text.slice(from, end + 1))
            from = text.indexOf("LazyLoader {", end)
        }
        return blocks
    }
    function shellLoaders() {
        const text = read("shell.qml")
        const demanded = []
        for (const match of text.match(/PanelService\.demanded\.\w+/g) || []) {
            const id = match.split(".").pop()
            if (demanded.indexOf(id) < 0) demanded.push(id)
        }
        T.eq(demanded.filter(id => PanelService.lazyPanels.indexOf(id) < 0), [],
             "every loader on demanded is a lazy panel (pitfall 110: an open while it is not there)")
        T.eq(PanelService.lazyPanels.filter(id => demanded.indexOf(id) < 0), [], "and every lazy panel has its loader")
        // `LazyLoader { ... demanded.<id> ... "<file>" ... }`, up to the file:
        // shell.qml names each lazy panel by its file, so that nothing of it is
        // compiled before its first open.
        const built = {}
        const typed = []
        for (const block of loaderBlocks(text)) {
            const id = (block.match(/PanelService\.demanded\.(\w+)/) || [])[1]
            const file = (block.match(/"(shell\/[\w\/]+\.qml)"/) || [])[1]
            const panel = (block.match(/[{;\n]\s*([A-Z]\w+) \{\s*\}/) || [])[1]
            if (id && file) built[id] = file
            if (panel) typed.push(panel)
        }
        T.eq(Object.keys(built).sort(), PanelService.lazyPanels.slice().sort(), "each loader names its panel's file")
        T.eq(typed, [], "and none names a type, which would be compiled at the start")
        const wrong = Object.keys(built).filter(id => read(built[id]).indexOf('panelId: "' + id + '"') < 0)
        T.eq(wrong, [], "and builds the panel of that id")
    }

    function state() { return [PanelService.active, PanelService.scrimWanted] }

    // panel id -> fromNotch: the panels that report their scrim as a
    // ShellPanel does, from inside PanelService's `active = panelId`.
    property var reports: ({})
    Connections {
        target: PanelService
        function onActiveChanged() {
            const id = PanelService.active
            if (id.length && root.reports[id] !== undefined) PanelService.reportScrim(id, "black", root.reports[id])
        }
    }

    // What the scrim's surface was told in the instant a handover clears
    // `active` on its way to the next panel (it is mapped only while
    // `scrimHeld`, and a gap would be a remap in the middle).
    property var heldInGap: []
    // And which screen the panels were on in that instant.
    property var screenAtClose: []
    Connections {
        target: PanelService
        function onActiveChanged() {
            if (PanelService.active !== "") return
            root.heldInGap.push(PanelService.scrimHeld)
            root.screenAtClose.push(PanelService.screenName)
        }
    }

    // Each step runs a turn after the one before: the open of a panel built
    // on demand waits for the panel (Qt.callLater), as it does in the shell.
    property int step: 0
    property var cardSignals: []
    Connections {
        target: PanelService
        function onCardTaken(id) { root.cardSignals = root.cardSignals.concat(["taken " + id]) }
        function onCardReleased(id) { root.cardSignals = root.cardSignals.concat(["released " + id]) }
    }
    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            switch (root.step++) {
            case 0:
                root.shellLoaders()
                T.eq([PanelService.isPresent("dockMenu"), root.built], [false, 0], "not built at the start")
                T.ok(!PanelService.canOpen("dockMenu") && PanelService.canOpen("launcher"), "a lazy panel cannot open while it is not there")
                T.eq(PanelService.open("dockMenu", { entryId: "firefox" }), true, "opening it asks for it")
                T.eq([PanelService.isPresent("dockMenu"), root.built], [true, 1], "and it is built at once")
                T.eq(root.state(), ["", false], "but nothing opens, and no scrim, before it has reported in")
                break
            case 1:
                T.eq(root.state(), ["dockMenu", true], "it opens a turn later")
                T.eq(PanelService.args.entryId, "firefox", "with its arguments")
                PanelService.close("dockMenu")
                T.eq(root.state(), ["", false], "closed")
                T.eq(PanelService.open("dockMenu"), true, "a second open")
                T.eq([root.state(), root.built], [["dockMenu", true], 1], "opens at once: it is still there")

                // ---- the hand-back to a panel that went ---------------------------------
                // A popup stands in for the dialog: it is built at the start, the dialogs are not.
                PanelService.openOver("networkPopup", {})
                T.eq([PanelService.active, PanelService.args.returnTo.panel], ["networkPopup", "dockMenu"], "a dialog over the dock menu")
                // The dock switched off meanwhile (the item goes at the end
                // of the turn).
                root.feature = false
                break
            case 2:
                T.eq(PanelService.isPresent("dockMenu"), false, "the dock menu is unloaded")
                T.eq(PanelService.active, "networkPopup", "the dialog stays")
                PanelService.close("networkPopup")
                T.eq(root.state(), ["", false], "no scrim left over nothing after the dialog")
                T.eq(PanelService.pending, null, "and nothing waiting")

                // A feature that is off builds nothing, and nothing opens later.
                T.eq(PanelService.open("dockMenu"), true, "asked for with its feature off")
                T.eq(root.state(), ["", false], "nothing opens")
                break
            case 3:
                T.eq([PanelService.pending, root.built, root.state()], [null, 1, ["", false]], "the open was dropped")
                root.feature = true
                T.eq(root.built, 2, "the demand stood: back on, it is built")
                break
            case 4:
                T.eq(root.state(), ["", false], "but the dropped open does not come back with it")

                // ---- the hand-back to a panel that is there --------------------------------
                PanelService.open("dockMenu", { anchorX: 40 })
                PanelService.openOver("networkPopup", {})
                PanelService.close("networkPopup")
                T.eq([root.state(), PanelService.args.anchorX], [["dockMenu", true], 40], "a dialog hands back with the arguments")
                PanelService.close("dockMenu")

                // ---- another open or a close first -----------------------------------------
                root.feature = false
                root.feature = true
                PanelService.open("dockMenu")
                PanelService.open("launcher")
                T.eq([PanelService.pending, PanelService.active], [null, "launcher"], "another panel opened first: the wait is dropped")
                PanelService.close()
                break
            case 5:
                T.eq(root.state(), ["", false], "and the dock menu did not open over it")
                T.eq([PanelService.isPresent("dockMenu"), PanelService.present.dockMenu], [true, 1],
                     "switched off and on in one turn: the new one counts, the old one's goodbye does not take it along")
                root.feature = false
                root.feature = true
                PanelService.open("dockMenu")
                PanelService.close("dockMenu")
                T.eq(PanelService.pending, null, "closed while it waited")
                break
            case 6:
                T.eq(root.state(), ["", false], "stays closed")

                // ---- onScreen -------------------------------------------------------------
                const screens = Quickshell.screens
                T.ok(screens.length > 0, "an offscreen screen to open on")
                const last = screens[screens.length - 1].name
                PanelService.open("launcher", { onScreen: last })
                T.eq(PanelService.screenName, last, "onScreen by name")
                PanelService.open("launcher", { onScreen: "NO-SUCH-OUTPUT" })
                const focused = PanelService.focusedScreen()
                T.eq(PanelService.screenName, focused ? focused.name : "", "an unknown name: the focused screen")
                T.ok(PanelService.screen !== null, "a screen either way")
                PanelService.close()

                // ---- Settings, a window of its own ----------------------------------
                T.eq([PanelService.isPresent("settings"), root.settingsBuilt], [false, 0], "Settings is not built at the start")
                T.eq(PanelService.open("settings", { page: "about" }), true, "opening it asks for it")
                T.eq([root.settingsBuilt, PanelService.settingsOpen, PanelService.settingsArgs.page, root.state()], [1, true, "about", ["", false]],
                     "built at once and open on its page, with no panel and no scrim")
                PanelService.open("controlCenter")
                T.eq([PanelService.settingsOpen, PanelService.active], [true, "controlCenter"], "a panel opens beside it and closes nothing")
                PanelService.close()
                T.eq(PanelService.settingsOpen, true, "closing the panels leaves it open")
                break
            case 7:
                const serial = PanelService.settingsSerial
                PanelService.open("settings", { page: "network" })
                T.eq([root.settingsBuilt, PanelService.settingsArgs.page, PanelService.settingsSerial], [1, "network", serial + 1],
                     "open again: the page it asks for, with no second build")
                T.eq([PanelService.isOpen("settings"), PanelService.toggle("settings"), PanelService.isOpen("settings")], [true, undefined, false],
                     "toggle and isOpen know it")
                PanelService.close()
                // A panel that opens Settings goes, or its scrim and keyboard grab would
                // stay over the new window.
                PanelService.open("controlCenter")
                PanelService.open("settings", { page: "about" })
                T.eq([PanelService.active, PanelService.settingsOpen, PanelService.settingsArgs.page], ["", true, "about"],
                     "opened from a panel: the panel closes")
                PanelService.close("settings")
                T.eq([PanelService.active, PanelService.settingsOpen], ["", false], "and does not come back on its own")
                // Opened over one, Settings
                // hands back to it as it closes.
                PanelService.open("controlCenter", { page: "audio" })
                PanelService.openOver("settings", { page: "calendar" }, { step: 2 })
                T.eq([PanelService.active, PanelService.settingsOpen, PanelService.settingsArgs.returnTo], ["", true, undefined],
                     "openOver: the panel steps aside, Settings gets no returnTo of its own")
                PanelService.close("settings")
                T.eq([PanelService.active, PanelService.args.page, PanelService.args.step, PanelService.settingsOpen],
                     ["controlCenter", "audio", 2, false], "closing Settings reopens the panel with its arguments")
                PanelService.close("settings")
                T.eq(PanelService.active, "controlCenter", "a second close of a closed Settings changes nothing")
                PanelService.close()
                // A dialog about to open: the panel and the Settings window both go out of
                // its way (stepAside).
                PanelService.open("settings", { page: "about" })
                PanelService.open("controlCenter")
                PanelService.stepAside()
                T.eq([PanelService.active, PanelService.settingsOpen], ["", false], "stepAside: the panel and Settings go")
                // Settings opened over a panel does not bring that panel back over the
                // dialog it steps aside for.
                PanelService.open("controlCenter", { page: "audio" })
                PanelService.openOver("settings", { page: "calendar" })
                PanelService.stepAside()
                T.eq([PanelService.active, PanelService.settingsOpen, PanelService.settingsReturnTo], ["", false, null],
                     "stepAside over a returnTo: nothing comes back")

                // ---- out of the notch ------------------------------------------
                // root.reports stands in for ShellPanel: it reports from inside the open,
                // and the first frame sets overNotchDrawn.
                const notch = () => [PanelService.overNotch, PanelService.overNotchDrawn]
                root.reports = { controlCenter: true, dashboard: true, launcher: false }
                PanelService.open("controlCenter")
                T.eq(notch(), [true, false], "out of the notch: over it, not drawn yet")
                PanelService.overNotchDrawn = true
                PanelService.open("switcher")
                T.eq(notch(), [false, false], "the switcher (no ShellPanel) does not inherit them")
                PanelService.close()
                PanelService.open("controlCenter")
                PanelService.overNotchDrawn = true
                PanelService.open("controlCenter")
                T.eq(notch(), [true, true], "the same panel again: unchanged, nothing reports")
                PanelService.open("dashboard")
                T.eq(notch(), [true, true], "a handover to another panel out of the notch keeps it drawn")
                PanelService.openOver("launcher", {})
                T.eq(notch(), [false, false], "one that is not out of the notch clears it")
                PanelService.overNotchDrawn = false
                PanelService.close("launcher")
                T.eq([PanelService.active, notch()], ["dashboard", [true, false]], "closing back to one that is: not drawn yet")
                PanelService.overNotchDrawn = true
                PanelService.openOver("controlCenter", {})
                PanelService.close("controlCenter")
                T.eq([PanelService.active, notch()], ["dashboard", [true, true]], "a hand-back between two out of the notch keeps it")
                PanelService.close()
                T.eq(notch(), [false, false], "closed with nothing behind: cleared")
                root.reports = ({})

                // ---- the scrim's surface, held only while a panel is up --------
                // The dimming is whatever its default is; the click beside a panel holds
                // the surface either way.
                T.eq(PanelService.scrimHeld, false, "nothing open: the scrim is not held")
                PanelService.open("launcher")
                T.eq(PanelService.scrimHeld, true, "a panel open: held")
                root.heldInGap = []
                PanelService.open("dashboard")
                T.eq([root.heldInGap, PanelService.scrimHeld], [[true], true], "a handover holds it through the gap in active")
                PanelService.openOver("networkPopup", {})
                root.heldInGap = []
                PanelService.close("networkPopup")
                T.eq([PanelService.active, root.heldInGap, PanelService.scrimHeld], ["dashboard", [true], true],
                     "and so does a dialog's hand-back")
                PanelService.close()
                T.eq(PanelService.scrimHeld, false, "the last close lets it go")
                PanelService.open("switcher")
                T.eq([PanelService.scrimWanted, PanelService.scrimHeld], [true, false], "not for the switcher, which dims on its own surface")
                PanelService.close()
                T.eq(PanelService.scrimHeld, false, "closed again")

                // ---- a long-closed panel is let go ---------------------------
                // The stand-in reports idle as a ShellPanel does once closed.
                root.feature = true
                PanelService.demand("dockMenu")
                T.ok(PanelService.isPresent("dockMenu"), "the dock menu is built")
                PanelService.reportIdle("launcher", true)
                PanelService.reportIdle("settings", true)
                T.eq(Object.keys(PanelService.idleSince), [], "a panel built at the start and Settings (its own release) are not counted")
                PanelService.reportIdle("dockMenu", true)
                T.eq(Object.keys(PanelService.idleSince), ["dockMenu"], "a closed lazy panel waits")
                PanelService.releaseIdle()
                T.eq([PanelService.demanded.dockMenu, Object.keys(PanelService.idleSince)], [true, ["dockMenu"]], "not before its time")
                PanelService.reportIdle("dockMenu", false)
                T.eq(Object.keys(PanelService.idleSince), [], "opened again (or holding a draft): it waits no more")
                // Closed an hour "from now" (the wall clock set back since):
                // its wait starts anew from now instead of an hour on.
                PanelService.reportIdle("dockMenu", true)
                const ahead = Date.now() + 3600000
                PanelService.idleSince = { dockMenu: ahead }
                PanelService.releaseIdle()
                T.ok(PanelService.demanded.dockMenu === true && PanelService.idleSince.dockMenu < ahead - 3000000,
                     "the wall clock set back: its wait starts again from now")
                PanelService.idleSince = { dockMenu: Date.now() - PanelService.releaseAfterMs - 1 }
                PanelService.releaseIdle()
                T.eq([PanelService.demanded.dockMenu, Object.keys(PanelService.idleSince)], [undefined, []], "its time up: let go")
                root.builtBefore = root.built
                break
            case 8:
                T.eq([PanelService.isPresent("dockMenu"), root.built], [false, root.builtBefore], "and unloaded")
                PanelService.open("dockMenu")
                break
            case 9:
                T.eq([PanelService.active, root.built], ["dockMenu", root.builtBefore + 1], "the next open builds it again and opens it")
                // One a dialog over it will hand back to stays, and waits anew.
                PanelService.openOver("networkPopup", {})
                PanelService.reportIdle("dockMenu", true)
                const longAgo = Date.now() - PanelService.releaseAfterMs - 1
                PanelService.idleSince = { dockMenu: longAgo }
                PanelService.releaseIdle()
                T.ok(PanelService.demanded.dockMenu === true && PanelService.idleSince.dockMenu > longAgo,
                     "a panel a dialog returns to is kept, its wait started anew")
                PanelService.close("networkPopup")
                T.eq(PanelService.active, "dockMenu", "and the dialog hands back to it")
                PanelService.reportIdle("dockMenu", false)
                PanelService.close()
                // A handover out of the notch: the card left is taken by the next panel on
                // the same screen (the old one holds it, ShellPanel.holdingCard) and let go
                // once it has drawn (`cardReleased`).
                root.cardSignals = []
                PanelService.leaveCard("overview", "DP-1", { x: 10, y: 0, width: 800, height: 400 })
                T.eq(PanelService.takeCard("overview", "DP-1"), null, "a panel does not take its own card")
                PanelService.leaveCard("overview", "DP-1", { x: 10, y: 0, width: 800, height: 400 })
                T.eq(PanelService.takeCard("wallpaperPicker", "DP-2"), null, "nor one on another screen")
                PanelService.leaveCard("overview", "DP-1", { x: 10, y: 0, width: 800, height: 400 })
                T.eq(PanelService.takeCard("wallpaperPicker", "DP-1"), { x: 10, y: 0, width: 800, height: 400 }, "the next one takes it")
                T.eq(PanelService.lastTakenFrom, "overview", "and knows whose it was")
                T.eq(PanelService.takeCard("launcher", "DP-1"), null, "taken once")
                PanelService.releaseCard(PanelService.lastTakenFrom)
                T.eq(root.cardSignals, ["taken overview", "released overview"], "held, then let go")

                // ---- ping-pong: each key hands over to its panel ----------------
                // The card a handover held goes away and Hyprland clears the new panel's
                // focus grab with it: the panel stays and grabs again.
                const pingPong = (a, b, keys) => {
                    const seen = []
                    for (let i = 0; i < keys; i++) {
                        const id = i % 2 ? b : a
                        PanelService.toggle(id)
                        PanelService.reportHidden()
                        const kept = PanelService.grabCleared(id)
                        seen.push(PanelService.active + (kept ? "" : " closed"))
                    }
                    PanelService.close()
                    return seen
                }
                T.ok(PanelService.isPresent("dockMenu"), "the lazy dock menu is there for the pairs")
                for (const pair of [["controlCenter", "overview"], ["overview", "controlCenter"], ["controlCenter", "dashboard"],
                                    ["launcher", "dockMenu"], ["dockMenu", "overview"]]) {
                    T.eq(pingPong(pair[0], pair[1], 4), [pair[0], pair[1], pair[0], pair[1]], pair.join(" / ") + ": A, B, A, B")
                    T.eq(pingPong(pair[0], pair[1], 5), [pair[0], pair[1], pair[0], pair[1], pair[0]], pair.join(" / ") + ": and A again")
                }
                // A grab cleared with no surface gone is a press beside the panel.
                PanelService.open("controlCenter")
                PanelService.hiddenAt = Date.now() - PanelService.grabSettleMs - 1
                T.eq([PanelService.grabCleared("controlCenter"), PanelService.active], [false, ""], "a press beside it still closes it")
                PanelService.open("controlCenter")
                T.eq([PanelService.grabCleared("overview"), PanelService.active], [false, "controlCenter"],
                     "a grab of a panel that is not the open one closes nothing")
                PanelService.reportHidden()
                T.eq(PanelService.grabCleared("controlCenter", PanelService.hiddenAt + PanelService.grabSettleMs + 1), false,
                     "nor is one cleared well after a surface went kept")
                T.eq(PanelService.active, "", "it closes")

                // ---- screens ------------------------------------------------------
                // Switching panels across screens: the old one is closed while the screen is
                // still its own, so its close and the card it leaves stay there.
                const here = PanelService.focusedScreen()
                T.ok(here !== null, "a screen to open on")
                PanelService.open("controlCenter")
                PanelService.screenName = "elsewhere"
                root.screenAtClose = []
                PanelService.open("dashboard")
                T.eq([root.screenAtClose, PanelService.screenName, PanelService.active], [["elsewhere"], here.name, "dashboard"],
                     "the old panel goes on its screen, then the new one opens on the focused one")
                // Its screen unplugged: the panel there has no surface left and is closed,
                // with no hand-back to the panel underneath.
                PanelService.openOver("networkPopup", {})
                PanelService.leaveGoneScreen()
                T.eq(PanelService.active, "networkPopup", "a panel on a screen that is there stays")
                PanelService.screenName = "unplugged"
                PanelService.leaveGoneScreen()
                T.eq([PanelService.active, PanelService.scrimWanted], ["", false], "one on a screen that went is closed, nothing handed back")
                T.finish("PanelServiceTest")
                running = false
                break
            }
        }
    }
}
