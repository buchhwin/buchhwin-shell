import QtQuick
import qs.services

// One on/off key; a toggle that does more than set it stays a SettingRow.
SettingRow {
    id: row
    required property string path
    property bool enabledState: true
    ShellToggle {
        enabledState: row.enabledState
        checked: SettingsService.value(row.path) === true
        onToggled: value => SettingsService.set(row.path, value)
    }
}
