import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/dock/DockLogic.js" as Logic

// An app's menu on the dock: its windows (to the front), a new window and the entry's own
// actions (a browser's private window, a web app's "New message"), where it opens and its
// window kept on top, pin or unpin, close. Opened by a right click or the menu key on an
// icon, beside it on the dock's screen (DockService.openMenu); it does not dim the screen,
// and a click anywhere else closes it.
// Built on the first open (shell.qml's LazyLoader) and let go with the dock; the body only
// while it is open, so the dock's service is not asked anything while the dock is off.
// Opened by the menu key while the dock has the keyboard, it holds the keys for the dock
// (DockService.keysWithMenu), and an Escape gives them back.
ShellPanel {
    id: root
    panelId: "dockMenu"
    placement: "top-right"
    cardWidth: Metrics.dockMenuWidth
    scrimColor: "transparent"
    followClock: false
    outOfNotch: false
    keyNavigation: true
    onEscapePressed: DockService.noteMenuEscape()

    Loader {
        id: body
        width: parent.width
        active: root.shown
        sourceComponent: Component {
            ColumnLayout {
                id: column
                spacing: Metrics.spaceXs
                readonly property string key: String(root.openArgs.key || "")
                // Its windows on every screen.
                readonly property var app: DockService.itemFor(key)
                readonly property var entry: DockService.entryOf(app)
                readonly property var rows: Logic.menuRows(app, entry ? entry.actions : [], LayoutService.dockPinsFull,
                                                           Metrics.dockMenuWindows, entry ? entry.command : [])
                // The app went (its last window closed, it was unpinned).
                onAppChanged: if (root.wanted && app === null) PanelService.close("dockMenu")

                // The name alone: the rows below show its windows and whether it is pinned.
                PanelHeader {
                    Layout.fillWidth: true
                    title: column.app ? column.app.name : ""
                    role: "title"
                }

                // The rows, with the launcher's gliding card under the one
                // the pointer or the keys are on.
                Item {
                    id: rowsBox
                    Layout.fillWidth: true
                    implicitHeight: rowsColumn.implicitHeight
                    // The row last pointed at or walked to, while it still is.
                    property Item pointed: null
                    readonly property Item marked: pointed && (pointed.pointerOver || pointed.activeFocus) ? pointed : null
                    GlideHighlight { target: rowsBox.marked }
                    ColumnLayout {
                        id: rowsColumn
                        width: parent.width
                        spacing: column.spacing
                        Repeater {
                            model: column.rows
                            ListRow {
                                id: row
                                required property int index
                                required property var modelData
                                Layout.fillWidth: true
                                compact: true
                                // The windows' titles are the windows' own strings:
                                // ListRow draws them as plain text.
                                readonly property string windowTitle: modelData.kind === "window" ? DockService.titleOf(modelData.address) : ""
                                icon: modelData.kind === "window" ? Icons.window
                                    : modelData.kind === "new" ? Icons.add
                                    : modelData.kind === "action" ? Icons.forward
                                    : modelData.kind === "pin" ? Icons.pin
                                    : modelData.kind === "unpin" ? Icons.unpin
                                    : modelData.kind === "close" ? Icons.close : ""
                                title: modelData.kind === "window" ? (row.windowTitle.length ? row.windowTitle : "Window")
                                    : modelData.kind === "more" ? modelData.count + " more"
                                    : modelData.kind === "new" ? "New window"
                                    : modelData.kind === "action" ? modelData.name
                                    : modelData.kind === "pin" ? "Pin to dock"
                                    : modelData.kind === "unpin" ? "Unpin"
                                    : modelData.kind === "close" ? (modelData.count > 1 ? "Close " + modelData.count + " windows" : "Close window")
                                    : ""
                                subtitle: modelData.kind === "window" ? Logic.workspaceLabel(modelData.workspace, modelData.workspaceName,
                                                                                             modelData.monitor, HyprlandService.blockOrder)
                                    : modelData.kind === "pin" && modelData.reason === "hidden" ? "Not shown in the app list"
                                    : modelData.kind === "pin" && modelData.enabled === false ? Logic.pinLimitText(LayoutService.dockPinLimit) : ""
                                // The glide stands on the row under the pointer or
                                // the keys; no row draws a fill of its own, so a
                                // row the pointer rests on while the keys walk
                                // on is not a second card.
                                glided: true
                                onPointerOverChanged: if (pointerOver) rowsBox.pointed = row
                                onActiveFocusChanged: if (activeFocus) rowsBox.pointed = row
                                transform: Entrance { item: row; index: row.index; since: root.openedAt }
                                interactive: !(modelData.kind === "pin" && modelData.enabled === false)
                                onClicked: root.run(modelData, column.entry)
                            }
                        }
                    }
                }
            }
        }
    }

    function run(row, entry) {
        const key = String(openArgs.key || "")
        switch (row.kind) {
        case "window": DockService.focusWindow(row.address); break
        case "new": DockService.newWindow(key); break
        case "action": DockService.runAction(key, row.id); break
        case "pin": case "unpin": DockService.togglePin(key); break
        case "close": DockService.closeWindows(key); break
        case "more": {
            // The windows past the menu's: the app's strip of all of them, which scrolls,
            // under its icon once the menu is gone (a preview waits for no panel).
            const name = String(openArgs.onScreen || "")
            const rect = { x: openArgs.originX, y: openArgs.originY, width: openArgs.originWidth, height: openArgs.originHeight }
            PanelService.close("dockMenu")
            if (DockService.showPreview(name, key, rect)) DockService.releasePreview(name)
            return
        }
        }
        if (row.kind !== "window") PanelService.close("dockMenu")
    }
}
