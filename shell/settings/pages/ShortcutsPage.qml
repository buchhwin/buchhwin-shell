import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Settings > Shortcuts: the keyboard passthrough and a searchable list of
// every binding Hyprland knows, read-only (hypr/hyprland.lua sets them).
ColumnLayout {
    id: root
    spacing: Metrics.pageGap

    property string query: ""

    readonly property var groups: ShortcutService.grouped(query)
    // The list is keyed by strings - the groups by id, the rows by
    // ShortcutService.rowKeys - and each one reads its data from here. A
    // Repeater on the groups themselves built every group and every row still
    // shown again on each letter typed into the search (about 120 ms for 60
    // rows), and on every fresh read of the binds when the page opens.
    readonly property var groupById: {
        const table = {}
        for (const group of root.groups) table[group.id] = group
        return table
    }

    PageActivity { onOpened: ShortcutService.refresh() }

    // The keyboard passthrough (hypr/, services/hypr/PassthroughLogic.js):
    // what a remote desktop needs from the keys of this one.
    SettingsSection {
        Layout.fillWidth: true
        title: "Keyboard passthrough"
        hint: "Every key goes to the window in front - Alt+Tab, the Windows key and " + ShortcutService.keyHint("SUPER + L", true)
            + " reach a Citrix session or a virtual machine - until the same key again. Volume, brightness, media keys and the lid stay here; a chip in the corner says the keys are away."

        // The key caps at the right, where every key cap of the list above
        // stands.
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Key"
            hint: "In and out again. A click on the chip, or another window taking the focus, gives the keys back too."
            KeyChips { keys: ShortcutService.keyHintParts("SUPER + Escape") }
        }
        SettingToggle {
            Layout.fillWidth: true
            path: "input.passthroughCitrix"
            label: "On by itself while Citrix is in full screen"
            hint: "Hand the keys over by itself while a Citrix session in full screen has the focus, and take them back when it leaves full screen or another window is in front."
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "All shortcuts"
        hint: "Every key binding Hyprland currently knows. They are set in hypr/hyprland.lua."

        ShellTextField {
            // A search: text left in it keeps no page loaded (pendingEdits).
            property bool scratch: true
            Layout.fillWidth: true
            icon: Icons.search
            placeholder: "Search shortcuts …"
            busy: ShortcutService.loading
            onTextChanged: root.query = text
        }
        EmptyState {
            Layout.fillWidth: true
            visible: root.groups.length === 0
            row: true
            icon: ShortcutService.binds.length ? Icons.search : Icons.busy
            title: ShortcutService.binds.length ? "No shortcut matches" : "Loading …"
        }

        Repeater {
            model: ScriptModel { values: root.groups.map(group => group.id) }
            ColumnLayout {
                id: groupColumn
                required property string modelData
                // Gone in the same turn as its column: an empty one until then.
                readonly property var group: root.groupById[modelData] || ({ id: modelData, title: "", rows: [] })
                readonly property var keys: ShortcutService.rowKeys(group.rows)
                readonly property var rowByKey: {
                    const table = {}
                    keys.forEach((key, at) => table[key] = group.rows[at])
                    return table
                }
                Layout.fillWidth: true
                Layout.topMargin: Metrics.spaceXs
                spacing: Metrics.spaceXs

                SectionLabel { text: groupColumn.group.title }
                Repeater {
                    model: ScriptModel { values: groupColumn.keys }
                    RowLayout {
                        id: bindRow
                        required property string modelData
                        readonly property var entry: groupColumn.rowByKey[modelData]
                            || ({ modmask: 0, key: "", keys: [], combo: "", title: "", raw: false })
                        Layout.fillWidth: true
                        Layout.minimumHeight: Metrics.controlHeight
                        spacing: Metrics.spaceMd
                        ShellText {
                            Layout.fillWidth: true
                            text: bindRow.entry.title
                            font.family: bindRow.entry.raw ? Typography.monoFamily : Typography.family
                            color: bindRow.entry.raw ? Colors.mutedText : Colors.text
                        }
                        KeyChips {
                            Layout.alignment: Qt.AlignVCenter
                            keys: bindRow.entry.keys
                        }
                    }
                }
            }
        }
    }
}
