import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    id: page
    spacing: Metrics.settingsGroupGap
    // A value set by hand in settings.json stays offered.
    readonly property var localeOptions: {
        const base = [{ value: "en_GB", label: "English (United Kingdom)" },
                      { value: "en_US", label: "English (United States)" },
                      { value: "system", label: "System (" + Qt.locale().name + ")" }]
        const current = SettingsService.localeName
        return base.some(option => option.value === current) ? base : base.concat([{ value: current, label: current }])
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Notch"

        SettingRow {
            label: "Panels open"
            ShellSelect {
                current: SettingsService.value("notch.panelOrigin")
                options: [{ value: "below", label: "Below" }, { value: "notch", label: "Out of the notch" }]
                onSelected: value => SettingsService.set("notch.panelOrigin", value)
            }
        }
        SettingToggle {
            path: "notch.reserve"
            label: "Reserve space for windows"
            description: "Windows start below the notch"
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Clock"
        SettingRow {
            label: "Time format"
            SegmentedControl {
                current: SettingsService.value("appearance.clockFormat")
                options: [{ value: "locale", label: "Automatic" },
                          { value: "24", label: "24 hours" },
                          { value: "12", label: "12 hours" }]
                onSelected: value => SettingsService.set("appearance.clockFormat", value)
            }
        }
        SettingRow {
            label: "Formats"
            description: "Day and month names and their order"
            ShellSelect {
                options: page.localeOptions
                current: SettingsService.localeName
                onSelected: value => SettingsService.set("appearance.locale", value)
            }
        }
        SettingToggle {
            path: "desktop.clockIndicators"
            label: "Hints next to the clock"
            description: "Sharing, events, microphone, charging, low battery"
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Screen corner"
        SettingToggle {
            path: "desktop.hotCorner"
            label: "Control center in the bottom right corner"
            description: "Rest the pointer there for a moment"
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Messages on screen"
        SettingToggle {
            path: "desktop.osd"
            label: "Volume and brightness indicator"
            description: "At the bottom edge"
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Clipboard"
        hint: ShortcutService.keyHint("SUPER + V", true) + " opens the newest 200 entries."
        actions: [
            ShellButton { icon: Icons.copy; text: "Open"; compact: true; onClicked: PanelService.open("clipboard") },
            // Everything at once, without a question.
            ShellButton { icon: Icons.remove; text: "Clear"; compact: true; variant: "ghost"; onClicked: ClipboardService.wipe() }
        ]
        SettingRow {
            label: "Save history"
            description: "Not what password managers mark sensitive"
            ShellToggle { checked: SettingsService.value("clipboard.history"); onToggled: value => SettingsService.set("clipboard.history", value) }
        }
    }
}
