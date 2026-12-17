import QtQuick
import qs.services

// A row that is one on/off setting: `path` names the key, the row reads it
// and writes it. A toggle that does more than set its key - starts a
// service, writes a second key, asks first - stays a SettingRow of its own.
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
