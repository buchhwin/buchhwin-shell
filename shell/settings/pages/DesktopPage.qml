import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    id: page
    spacing: Metrics.pageGap
    // Formats: English in its two date orders and the system's own; a value
    // set by hand in settings.json stays offered.
    readonly property var localeOptions: {
        const base = [{ value: "en_GB", label: "English (United Kingdom)" },
                      { value: "en_US", label: "English (United States)" },
                      { value: "system", label: "System (" + Qt.locale().name + ")" }]
        const current = SettingsService.localeName
        return base.some(option => option.value === current) ? base : base.concat([{ value: current, label: current }])
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Clock"
        SettingRow {
            Layout.fillWidth: true
            label: "Time format"
            hint: "Automatic follows Formats below. Applies to the clock, the notch, the dashboard, the lock screen and the weather."
            SegmentedControl {
                Layout.fillWidth: true
                current: SettingsService.value("appearance.clockFormat")
                options: [{ value: "locale", label: "Automatic" },
                          { value: "24", label: "24 hours" },
                          { value: "12", label: "12 hours" }]
                onSelected: value => SettingsService.set("appearance.clockFormat", value)
            }
        }
        SettingRow {
            Layout.fillWidth: true
            label: "Formats"
            hint: "The names of days and months, the order of day and month, and what Automatic means for the time format."
            ShellSelect {
                Layout.fillWidth: true
                options: page.localeOptions
                current: SettingsService.localeName
                onSelected: value => SettingsService.set("appearance.locale", value)
            }
        }
        SettingToggle {
            Layout.fillWidth: true
            path: "desktop.clockIndicators"
            label: "Hints next to the clock"
            // The battery's level is the one Settings > Power warns at.
            hint: "Only when needed: screen sharing, upcoming event, microphone in use, unread notifications or Do Not Disturb, charging, battery at or below " + PowerService.lowBatteryLevel + "%"
        }
    }

    // The hot corner (round 21, ScreenCorners): resting the pointer in the
    // bottom right corner opens the control center there.
    SettingsSection {
        Layout.fillWidth: true
        title: "Screen corner"
        SettingToggle {
            Layout.fillWidth: true
            path: "desktop.hotCorner"
            label: "Control center in the bottom right corner"
            hint: "Rest the pointer in the corner for a moment and the control center opens there, in one column. A click beside it closes it."
        }
    }

    // The indicator at the bottom edge (Osd.qml), which also carries the
    // short messages (a mode, the microphones). Its switch was a row of
    // Clock, the one section it had nothing to do with.
    SettingsSection {
        Layout.fillWidth: true
        title: "Messages on screen"
        SettingToggle {
            Layout.fillWidth: true
            path: "desktop.osd"
            label: "Volume and brightness indicator"
            hint: "Brief overlay at the bottom edge on key presses and changes"
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Clipboard"
        scope: "clipboard.history"
        hint: "History with " + ShortcutService.keyHint("SUPER + V", true) + ". Ctrl+P in it pins an entry, which stays through Clear history until you unpin it."
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Save history"
            hint: "Entries that password managers mark as sensitive are not saved"
            ShellToggle { checked: SettingsService.value("clipboard.history"); onToggled: value => SettingsService.set("clipboard.history", value) }
        }
        RowLayout {
            spacing: Metrics.spaceSm
            ShellButton { icon: Icons.copy; text: "Open history"; onClicked: PanelService.open("clipboard") }
            ShellButton {
                icon: Icons.remove
                text: "Clear history"
                variant: "ghost"
                // Everything the clipboard remembers, at once and for good.
                confirm: true
                confirmText: "Clear history?"
                onClicked: ClipboardService.wipe()
            }
        }
    }

    // Removable drives and the system disk in one section: the same service
    // (DrivesService), the same scope, and a page of nine sections is one
    // that is scrolled past.
    SettingsSection {
        Layout.fillWidth: true
        title: "Drives"
        scope: "drives.notify"
        hint: "USB sticks, SD cards, external disks, encrypted volumes and MTP phones"
        keywords: "drives notify when a drive is connected encrypted show drives warn when the system disk is almost full space free low usb stick sd card external disk mtp phone laufwerke benachrichtigen verbunden speicherplatz voll festplatte warnen"
        lazyBody: ColumnLayout {
            SettingRow {
                Layout.fillWidth: true
                labelFills: true
                label: "Notify when a drive is connected"
                ShellToggle { checked: SettingsService.value("drives.notify"); onToggled: value => SettingsService.set("drives.notify", value) }
            }
            ShellButton {
                visible: DrivesService.drives.length > 0 || DrivesService.phones.length > 0
                icon: "󰋊"; text: "Show drives"
                onClicked: PanelService.open("controlCenter", { page: "drives" })
            }
            SettingRow {
                Layout.fillWidth: true
                labelFills: true
                label: "Warn when the system disk is almost full"
                hint: "The disk the system and your files are on (/ and /home)"
                ShellToggle { checked: DrivesService.lowSpaceEnabled; onToggled: value => SettingsService.set("drives.lowSpace", value) }
            }
        }
    }

}
