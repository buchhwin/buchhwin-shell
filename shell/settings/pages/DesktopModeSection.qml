import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The one desktop mode selector, on the Bar page. At most one surface is
// active, and the desktop widgets show beside it; switching back restores
// the pills or the notch that were set up before.
SettingsSection {
    id: section
    title: "Desktop mode"
    hint: "One at a time: a bar along one edge, a notch at the top center, or neither. "
        + ShortcutService.keyHint("SUPER + ALT + E", true) + " edits them by hand."

    SegmentedControl {
        Layout.fillWidth: true
        current: LayoutService.desktopMode
        options: [{ value: "pills", label: "Bar", icon: "󰘔" },
                  { value: "notch", label: "Notch", icon: "󱂩" },
                  { value: "none", label: "None", icon: Icons.arrange }]
        onSelected: value => LayoutService.setDesktopMode(value)
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Metrics.spaceSm
        ShellButton {
            icon: Icons.arrange; text: "Edit layout"; variant: "accent"
            onClicked: { PanelService.close(); LayoutService.editMode = true }
        }
        ShellButton { icon: Icons.undo; text: "Undo"; enabledState: LayoutService.undoStack.length > 0; onClicked: LayoutService.undo() }
    }
    ShellText {
        visible: LayoutService.readOnly
        Layout.fillWidth: true
        text: "Layout is read-only: " + LayoutService.readOnlyReason
        color: Colors.warning
        wrapMode: Text.Wrap
    }
}
