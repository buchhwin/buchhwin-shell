import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    id: page
    spacing: Metrics.settingsGroupGap

    SettingsSection {
        Layout.fillWidth: true
        title: "Do Not Disturb"
        description: NotificationService.dndActive ? NotificationService.dndLabel : ""
        SettingRow {
            label: "Do Not Disturb"
            SegmentedControl {
                current: NotificationService.dndActive ? NotificationService.dndMode : "off"
                options: [{ value: "off", label: "Off" }, { value: "1h", label: "1 hour" }, { value: "manual", label: "On" }]
                onSelected: value => NotificationService.setDnd(value)
            }
        }
        SettingRow {
            label: "Mute in fullscreen"
            description: "Not for a Citrix desktop; popups go to a free screen"
            ShellToggle {
                checked: SettingsService.value("notifications.suppressFullscreen") === true
                onToggled: value => SettingsService.set("notifications.suppressFullscreen", value)
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Popups"
        SettingRow {
            label: "Duration"
            description: "When the app sets none"
            ShellSelect {
                current: String(SettingsService.value("notifications.popupTimeoutMs"))
                options: [{ value: "2000", label: "2 s" }, { value: "4000", label: "4 s" },
                          { value: "6000", label: "6 s" }, { value: "10000", label: "10 s" }]
                onSelected: value => SettingsService.set("notifications.popupTimeoutMs", parseInt(value))
            }
        }
    }
}
