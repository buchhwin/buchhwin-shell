import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../editor/EditLogic.js" as EditLogic
import "../../../services/LayoutLogic.js" as LayoutLogic

// The widgets on the wallpaper: one list per display with style, visibility
// and removal. They show beside the bar or the notch, whichever the desktop
// mode is (Settings > Bar & notch). Positions, scale and groups are dragged in
// the editor (Super + Alt + E); every change is undoable like a layout edit.
ColumnLayout {
    id: page
    spacing: Metrics.pageGap

    // Every change here is one undo step and reaches layout.json, the way the
    // editor's own changes do (EditLogic.change) - and one that changes
    // nothing, the style or the visibility a widget has already, takes
    // neither. Remove, the switch and the style used to change the layout in
    // memory only: the desktop followed at once, and the next restart brought
    // the old state back, with no undo.
    function change(callback) { EditLogic.change(LayoutService, callback) }
    // Undo here undoes a widget change only (round 22, as on the notch's and
    // the bar's previews, LayoutLogic.undoesOnly): it popped whatever was on
    // the shared stack, a control center or lock screen edit made elsewhere.
    property bool undoable: false
    function readUndo() {
        undoable = LayoutLogic.undoesOnly(LayoutService.undoStack, "widgets", LayoutService.config,
                                          LayoutService.activeProfile, LayoutService.notchSnapshot(), key => SettingsService.value(key))
    }
    Connections {
        target: LayoutService
        function onUndoStackChanged() { Qt.callLater(page.readUndo) }
        function onRevisionChanged() { Qt.callLater(page.readUndo) }
    }
    Component.onCompleted: readUndo()
    // The widgets switched off, on every display.
    readonly property var hiddenIds: {
        const ids = []
        for (const screen of Quickshell.screens) {
            const shown = LayoutService.placementIds(screen.name, false)
            for (const id of LayoutService.placementIds(screen.name, true))
                if (shown.indexOf(id) < 0 && ids.indexOf(id) < 0) ids.push(id)
        }
        return ids
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Desktop widgets"
        hint: "On the wallpaper, beside the bar or the notch. None are there until you add one. "
            + ShortcutService.keyHint("SUPER + ALT + E", true) + " arranges them by hand."
        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            ShellButton {
                icon: Icons.arrange; text: "Edit layout"; variant: "accent"
                onClicked: { PanelService.close("settings"); LayoutService.editTarget = "widgets"; LayoutService.editMode = true }
            }
            ShellButton {
                icon: Icons.undo; text: "Undo"
                enabledState: page.undoable && !LayoutService.readOnly
                onClicked: if (page.undoable) LayoutService.undo()
            }
        }
        // No list per display here (round 20: it did not help the page):
        // the widgets are arranged on the desktop. What is switched off - an
        // update kept the widgets a bar or notch desktop used to hide, off -
        // comes back with one click.
        RowLayout {
            Layout.fillWidth: true
            visible: page.hiddenIds.length > 0
            spacing: Metrics.spaceSm
            ShellText {
                Layout.fillWidth: true
                text: page.hiddenIds.length === 1 ? "1 widget is switched off" : page.hiddenIds.length + " widgets are switched off"
                role: "small"; muted: true; wrapMode: Text.Wrap
            }
            ShellButton {
                text: "Show all"; compact: true
                enabledState: !LayoutService.readOnly
                onClicked: page.change(() => page.hiddenIds.forEach(id => LayoutService.updateItem(id, { visible: true })))
            }
        }
    }

}
