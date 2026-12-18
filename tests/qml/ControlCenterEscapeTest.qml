import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/quick/QuickLogic.js" as Quick

// Escape in the control center: on a detail page it goes back to the overview
// and the panel stays, after the page's own steps (an open menu); on the
// overview it closes the panel. `onEscapePressed` would run before the close,
// never instead of it. ShellPanel needs a PanelWindow backend, so its Escape
// sequence (escapeKey, requestClose) is a stand-in against the real
// PanelService; the decision is ControlCenter's own (QuickLogic.escapeStep),
// and the panel's file is read for the handler calling it.
ShellRoot {
    id: root

    // The panel's own file, since the panel cannot be built here: it has to
    // take Escape through `escapeHandler` with the steps below, not through
    // `onEscapePressed`.
    FileView {
        id: panelFile
        path: Quickshell.shellPath("shell/controlcenter/ControlCenter.qml")
        blockLoading: true
    }

    // A page with a step of its own, as TrayPage has: an app's menu, with
    // one submenu open in it.
    QtObject {
        id: trayPage
        property bool menuOpen: true
        property var stack: ["submenu"]
        function stepBack() {
            if (!menuOpen) return false
            if (stack.length) stack = stack.slice(0, -1)
            else menuOpen = false
            return true
        }
    }

    QtObject {
        id: panel
        property string panelId: "controlCenter"
        property string page: ""
        property var shownPage: null
        property int beforeClose: 0
        // ControlCenter.escapeHandler, with `shownPage` for its detail Loader.
        property var escapeHandler: () => {
            const next = Quick.escapeStep(panel.page, panel.shownPage)
            if (next === null) return false
            panel.page = next
            return true
        }
        signal escapePressed()
        onEscapePressed: beforeClose += 1
        function requestClose() { PanelService.close(panelId) }
        // ShellPanel.escapeKey without its arrange-drag branch: the handler
        // first, and only when it did not take the key the close.
        function escapeKey() {
            if (typeof escapeHandler === "function" && escapeHandler() === true) return
            escapePressed()
            requestClose()
        }
    }

    property int step: 0
    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            switch (root.step++) {
            case 0:
                T.eq(PanelService.open("controlCenter", { page: "network" }), true, "the control center opens")
                panel.page = PanelService.args.page
                T.eq([PanelService.active, panel.page], ["controlCenter", "network"], "on its network page")
                panel.escapeKey()
                T.eq([PanelService.active, panel.page], ["controlCenter", ""], "Escape goes back to the overview and keeps the panel")
                T.eq(panel.beforeClose, 0, "nothing on the way to a close ran")
                break
            case 1:
                T.eq(PanelService.active, "controlCenter", "still open a turn later")
                panel.escapeKey()
                T.eq(PanelService.active, "", "Escape on the overview closes it")
                T.eq(panel.beforeClose, 1, "through the close")
                break
            case 2:
                PanelService.open("controlCenter", { page: "tray" })
                panel.page = PanelService.args.page
                panel.shownPage = trayPage
                panel.escapeKey()
                T.eq([PanelService.active, panel.page, trayPage.stack.length, trayPage.menuOpen],
                     ["controlCenter", "tray", 0, true], "Escape in an app's submenu goes back to its menu")
                panel.escapeKey()
                T.eq([PanelService.active, panel.page, trayPage.menuOpen], ["controlCenter", "tray", false],
                     "then out of the menu, on the page")
                panel.escapeKey()
                T.eq([PanelService.active, panel.page], ["controlCenter", ""], "then back to the overview")
                panel.shownPage = null
                panel.escapeKey()
                T.eq(PanelService.active, "", "and closed")

                const source = panelFile.text()
                T.ok(/^\s*escapeHandler\s*:/m.test(source), "ControlCenter.qml takes Escape through escapeHandler")
                T.ok(!/^\s*onEscapePressed\s*:/m.test(source), "and not through onEscapePressed")
                T.ok(/const next = Quick\.escapeStep\(root\.page, detailLoader\.item, handsBack\)\s*\n\s*if \(next === null\) return false\s*\n\s*root\.page = next/.test(source),
                     "with QuickLogic.escapeStep deciding, over the page shown in its detail Loader")
                // The order inside escapeStep: the page's own step first, then the overview.
                const opened = { stepBack: () => true }
                const done = { stepBack: () => false }
                T.eq([Quick.escapeStep("tray", opened), Quick.escapeStep("tray", done), Quick.escapeStep("tray", null),
                      Quick.escapeStep("", done), Quick.escapeStep("", opened)], ["tray", "", "", null, ""],
                     "a page's own step keeps it, then the overview, then the close")
                T.eq([Quick.escapeStep("dnd", opened, true), Quick.escapeStep("dnd", done, true), Quick.escapeStep("dnd", null, true)],
                     ["dnd", null, null], "opened over another panel: past the page's own step it closes and hands back")
                stop()
                T.finish("ControlCenterEscapeTest")
                break
            }
        }
    }
}
