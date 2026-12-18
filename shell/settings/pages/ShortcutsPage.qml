import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Read-only: hypr/hyprland.lua sets the bindings.
ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap

    property string query: ""

    readonly property var groups: ShortcutService.grouped(query)
    // Keyed by strings, so a letter typed into the search rebuilds no row.
    readonly property var groupById: {
        const table = {}
        for (const group of root.groups) table[group.id] = group
        return table
    }

    // The binds were asked for: an empty answer after that is a read that failed, not one to wait for.
    property bool asked: false
    PageActivity { onFirstOpened: { root.asked = true; ShortcutService.refresh() } }
    readonly property bool waiting: ShortcutService.loading || !asked

    // What a remote desktop needs from this one's keys (PassthroughLogic.js).
    SettingsSection {
        Layout.fillWidth: true
        title: "Keyboard passthrough"
        hint: "Every key goes to the window in front until the same key again; volume, brightness, media keys and the lid stay here."

        SettingRow {
            label: "Key"
            description: "A click on the corner chip gives the keys back too"
            KeyChips { keys: ShortcutService.keyHintParts("SUPER + Escape") }
        }
        SettingToggle {
            path: "input.passthroughCitrix"
            label: "On by itself while Citrix is in full screen"
            description: "Back when it leaves full screen or loses the focus"
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "All shortcuts"
        hint: "Set in hypr/hyprland.lua."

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
            // A read that brought none (hyprctl failed): the warning sign alone.
            icon: ShortcutService.binds.length ? Icons.search : root.waiting ? Icons.busy : Icons.warning
            title: ShortcutService.binds.length ? "No shortcut matches" : root.waiting ? "Loading …" : ""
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
