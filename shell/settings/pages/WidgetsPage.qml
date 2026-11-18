import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../editor/EditLogic.js" as EditLogic

// The widgets on the wallpaper: one list per display with style, visibility
// and removal. They show beside the bar or the notch, whichever the desktop
// mode is (Settings > Bar & notch). Positions, scale and groups are dragged in
// the editor (Super + Alt + E); every change is undoable like a layout edit.
ColumnLayout {
    id: page
    spacing: Metrics.pageGap

    readonly property int revision: LayoutService.revision
    readonly property var typeOptions: WidgetRegistry.availableTypes()
        .map(entry => ({ value: entry.name, label: entry.label }))
        .sort((a, b) => a.label.localeCompare(b.label))

    function label(entry) {
        if (entry.members !== undefined)
            return LayoutService.members(entry.id)
                .map(member => (WidgetRegistry.type(member.type) || { label: member.type }).label).join(" · ")
        return (WidgetRegistry.type(entry.type) || { label: entry.type }).label
    }

    function icon(entry) {
        if (entry.members !== undefined) return "󰕸"
        return (WidgetRegistry.type(entry.type) || { icon: Icons.arrange }).icon
    }

    // Every change here is one undo step and reaches layout.json, the way the
    // editor's own changes do (EditLogic.change) - and one that changes
    // nothing, the style or the visibility a widget has already, takes
    // neither. Remove, the switch and the style used to change the layout in
    // memory only: the desktop followed at once, and the next restart brought
    // the old state back, with no undo.
    function change(callback) { EditLogic.change(LayoutService, callback) }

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
                onClicked: { PanelService.close(); LayoutService.editTarget = "widgets"; LayoutService.editMode = true }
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

    Repeater {
        model: Quickshell.screens

        SettingsSection {
            id: screenSection
            required property var modelData
            readonly property string screenName: modelData.name
            readonly property var ids: page.revision >= 0 ? LayoutService.placementIds(screenName, true) : []
            property string addType: "clock"
            Layout.fillWidth: true
            title: Quickshell.screens.length > 1 ? "Widgets on " + screenName : "Widgets"

            EmptyState {
                Layout.fillWidth: true
                visible: screenSection.ids.length === 0
                row: true
                icon: Icons.arrange
                title: "No widgets on this display yet"
            }
            Repeater {
                model: screenSection.ids

                ColumnLayout {
                    id: row
                    required property string modelData
                    readonly property var entry: LayoutService.item(modelData)
                    Layout.fillWidth: true
                    spacing: Metrics.spaceXs
                    visible: entry !== null

                    ListRow {
                        focusOnTab: false
                        interactive: false
                        Layout.fillWidth: true
                        icon: row.entry ? page.icon(row.entry) : ""
                        title: row.entry ? page.label(row.entry) : ""
                        subtitle: row.entry && row.entry.members !== undefined ? "Group" : ""
                        RowLayout {
                            spacing: Metrics.spaceSm
                            ShellToggle {
                                checked: row.entry ? row.entry.visible : true
                                onToggled: value => page.change(() => LayoutService.updateItem(row.modelData, { visible: value }))
                            }
                            // Asks first, like the removes on the other
                            // Settings pages; Undo at the top brings it back.
                            ShellButton {
                                icon: Icons.remove; variant: "ghost"; compact: true; toolTip: "Remove"
                                confirm: true; confirmText: "Remove?"
                                onClicked: page.change(() => LayoutService.removeItem(row.modelData))
                            }
                        }
                    }
                    SegmentedControl {
                        Layout.fillWidth: true
                        current: row.entry ? row.entry.style : "minimal"
                        options: [{ value: "minimal", label: "Minimal" }, { value: "capsule", label: "Capsule" }, { value: "card", label: "Card" }]
                        onSelected: value => {
                            // The style it already has is no undo step.
                            if (row.entry && row.entry.style !== value)
                                page.change(() => LayoutService.updateItem(row.modelData, { style: value }))
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                ShellSelect {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    options: page.typeOptions
                    current: screenSection.addType
                    onSelected: value => screenSection.addType = value
                }
                ShellButton {
                    Layout.alignment: Qt.AlignTop
                    icon: Icons.add; text: "Add widget"
                    onClicked: page.change(() => LayoutService.addWidget(screenSection.screenName, screenSection.addType))
                }
            }
        }
    }

    // The three command widgets, wherever they are placed (bar, notch,
    // desktop, dashboard): set up here, offered in every picker.
    CommandWidgetsSection { Layout.fillWidth: true }
}
