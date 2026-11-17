import QtQuick
import qs.services

// A row that is one on/off setting: `path` names the key, the row reads it
// and writes it, and the label and the hint are all that differ from row to
// row. Fifty-nine rows used to spell out the same SettingRow, ShellToggle and
// value/set pair - some reading `=== true`, some `!== false`, for the one
// meaning (SettingsService.value hands back the default when nothing is set).
// A toggle that does more than set its key - starts a service, writes a
// second key, asks first - stays a SettingRow of its own.
SettingRow {
    id: row
    required property string path
    property bool enabledState: true
    labelFills: true
    ShellToggle {
        focusOnTab: true
        enabledState: row.enabledState
        checked: SettingsService.value(row.path) === true
        onToggled: value => SettingsService.set(row.path, value)
    }
}
