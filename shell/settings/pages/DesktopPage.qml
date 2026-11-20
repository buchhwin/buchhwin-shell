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
        // How long before an event its icon comes (CalendarService.hintMinutes).
        // One switch for the hints (round 23): the event's own on Calendar &
        // weather only worked while this one was on.
        SettingRow {
            visible: SettingsService.value("desktop.clockIndicators") === true
            label: "Lead time"
            hint: "How long before an event its calendar icon shows next to the clock."
            SegmentedControl {
                Layout.fillWidth: true
                current: String(SettingsService.value("calendar.hintMinutes"))
                options: [{ value: "5", label: "5 min" }, { value: "15", label: "15 min" }, { value: "30", label: "30 min" }, { value: "60", label: "1 h" }]
                onSelected: value => SettingsService.set("calendar.hintMinutes", parseInt(value))
            }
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

    // The indicator at the bottom edge (Osd.qml) and the short messages for
    // state changes it can show (OsdLogic): each message off unless turned
    // on here, and none while the indicator is off. The indicator's switch
    // was a row of Clock, the one section it had nothing to do with.
    SettingsSection {
        Layout.fillWidth: true
        title: "Messages on screen"
        hint: "Short messages at the bottom edge when something changes. They need the volume and brightness indicator."
        SettingToggle {
            Layout.fillWidth: true
            path: "desktop.osd"
            label: "Volume and brightness indicator"
            hint: "Brief overlay at the bottom edge on key presses and changes"
        }
        // One row of chips (round 21: four switch rows), each its own.
        SettingRow {
            Layout.fillWidth: true
            label: "Messages for"
            hint: "The output that plays now after headphones connect, the charger plugged in or out with the battery's level, a VPN connecting or disconnecting, Caps Lock turned on or off"
            Flow {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                Repeater {
                    model: [{ key: "toasts.output", label: "Audio output" }, { key: "toasts.charger", label: "Charger" },
                            { key: "toasts.vpn", label: "VPN" }, { key: "toasts.capsLock", label: "Caps Lock" }]
                    ChipButton {
                        focusOnTab: true
                        required property var modelData
                        title: modelData.label
                        enabledState: SettingsService.value("desktop.osd") === true
                        active: SettingsService.value(modelData.key) === true
                        onClicked: SettingsService.set(modelData.key, !active)
                    }
                }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Clipboard"
        scope: "clipboard.history"
        hint: "History with " + ShortcutService.keyHint("SUPER + V", true) + ". Ctrl+P in it pins an entry, which stays through Clear history and forgetting until you unpin it."
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Save history"
            hint: "Entries that password managers mark as sensitive are not saved"
            ShellToggle { checked: SettingsService.value("clipboard.history"); onToggled: value => SettingsService.set("clipboard.history", value) }
        }
        // One choice (round 21: "at logout" was a switch of its own beside
        // it): never, at logout - also after a crash or a power cut, at the
        // next login (ClipboardService) - or after an age.
        SettingRow {
            label: "Forget entries"
            ShellSelect {
                Layout.fillWidth: true
                options: [{ value: "0", label: "Never" }, { value: "logout", label: "At logout" }, { value: "1", label: "After 1 hour" },
                          { value: "8", label: "After 8 hours" }, { value: "24", label: "After 1 day" }, { value: "168", label: "After 1 week" }]
                current: SettingsService.value("clipboard.forgetAtLogout") === true ? "logout" : String(SettingsService.value("clipboard.maxAgeHours"))
                onSelected: value => SettingsService.setAll(value === "logout"
                    ? { "clipboard.forgetAtLogout": true, "clipboard.maxAgeHours": 0 }
                    : { "clipboard.forgetAtLogout": false, "clipboard.maxAgeHours": parseInt(value) })
            }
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
        keywords: "drives notify when a drive is connected open automatically mount file manager encrypted passphrase show drives warn when the system disk is almost full space free low usb stick sd card external disk mtp phone laufwerke benachrichtigen verbunden automatisch speicherplatz voll festplatte warnen"
        lazyBody: ColumnLayout {
            SettingRow {
                Layout.fillWidth: true
                labelFills: true
                label: "Notify when a drive is connected"
                ShellToggle { checked: SettingsService.value("drives.notify"); onToggled: value => SettingsService.set("drives.notify", value) }
            }
            SettingRow {
                Layout.fillWidth: true
                labelFills: true
                label: "Open automatically"
                hint: "Mount new drives and show them in the file manager (encrypted volumes still ask for the passphrase)"
                ShellToggle { checked: SettingsService.value("drives.autoOpen"); onToggled: value => SettingsService.set("drives.autoOpen", value) }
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
