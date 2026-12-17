import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The notch (round 26: the desktop mode and the pill bar went - the notch is
// the one surface at the top, SUPER+R grows it into a bar). Changes apply
// live. The page keeps its id "bar", so links to it still land here.
ColumnLayout {
    id: page
    spacing: Metrics.pageGap

    SettingsSection {
        Layout.fillWidth: true
        title: "Notch"
        // Which of the notch's displays wins is said once: the newer one,
        // because a key you just pressed must show what it did.
        hint: "Where panels open and the room the notch keeps."
            + "\n\nWhile the notch is open, what would show in it appears below it. When two ask at once the newer one wins."

        SettingRow {
            Layout.fillWidth: true
            label: "Panels open"
            hint: NotchService.panelsFromNotch ? "Out of the notch or the pill, which makes way for them"
                                               : "Below the notch or the pill"
            SegmentedControl {
                Layout.fillWidth: true
                current: SettingsService.value("notch.panelOrigin")
                options: [{ value: "below", label: "Below" }, { value: "notch", label: "Out of the notch" }]
                onSelected: value => SettingsService.set("notch.panelOrigin", value)
            }
        }
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Reserve space for windows"
            hint: "Windows start below the notch instead of behind it"
            ShellToggle { checked: SettingsService.value("notch.reserve"); onToggled: value => SettingsService.set("notch.reserve", value) }
        }
    }
}
