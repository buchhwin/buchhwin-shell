import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    id: page
    spacing: Metrics.pageGap

    SettingsSection {
        Layout.fillWidth: true
        title: "Do Not Disturb"
        description: NotificationService.dndActive ? NotificationService.dndLabel : "Off"
        SegmentedControl {
            Layout.fillWidth: true
            current: NotificationService.dndActive ? NotificationService.dndMode : "off"
            options: [{ value: "off", label: "Off" }, { value: "1h", label: "1 hour" }, { value: "manual", label: "On" }]
            onSelected: value => NotificationService.setDnd(value)
        }
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Mute in fullscreen"
            hint: "A Citrix desktop excepted; with another screen free, popups go there."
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
            hint: "When the app does not set its own duration. The volume and brightness displays have their own, much shorter one; this is only for notifications."
            SegmentedControl {
                Layout.fillWidth: true
                current: String(SettingsService.value("notifications.popupTimeoutMs"))
                options: [{ value: "2000", label: "2 s" }, { value: "4000", label: "4 s" },
                          { value: "6000", label: "6 s" }, { value: "10000", label: "10 s" }]
                onSelected: value => SettingsService.set("notifications.popupTimeoutMs", parseInt(value))
            }
        }
    }
}
