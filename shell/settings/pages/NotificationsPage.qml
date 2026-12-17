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
            options: [{ value: "off", label: "Off" }, { value: "1h", label: "1 hour" }, { value: "tomorrow", label: "Until tomorrow" }, { value: "manual", label: "Indefinitely" }]
            onSelected: value => NotificationService.setDnd(value)
        }
        // One row of chips (round 23: three switch rows), each its own key:
        // a fullscreen window, a game in front (HyprlandService.gameActive:
        // a Steam game or gamescope) and a share through the portal
        // (NotificationService.screenShares, QuietLogic - not Hyprland's
        // screencast event).
        SettingRow {
            Layout.fillWidth: true
            label: "Mute automatically"
            hint: "While a window is in fullscreen, a Steam game or gamescope is in front, or a screen, window or region is shared in a call or with OBS. While sharing, an urgent one still shows its title, without the text."
            Flow {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                Repeater {
                    model: [{ key: "notifications.suppressFullscreen", label: "Fullscreen" },
                            { key: "notifications.suppressGames", label: "Games" },
                            { key: "notifications.suppressSharing", label: "Screen sharing" }]
                    ChipButton {
                        // A control row's height, as the Dock page's "Show on"; each chip
                        // is a switch of its own.
                        compact: true
                        toggle: true
                        focusOnTab: true
                        required property var modelData
                        title: modelData.label
                        active: SettingsService.value(modelData.key) === true
                        onClicked: SettingsService.set(modelData.key, !active)
                    }
                }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Popups"
        SettingRow {
            label: "Duration"
            hint: "When the app does not set its own duration. The volume, brightness and keyboard-light displays have their own, much shorter one; this is only for notifications."
            SegmentedControl {
                Layout.fillWidth: true
                current: String(SettingsService.value("notifications.popupTimeoutMs"))
                options: [{ value: "2000", label: "2 s" }, { value: "4000", label: "4 s" },
                          { value: "6000", label: "6 s" }, { value: "10000", label: "10 s" }]
                onSelected: value => SettingsService.set("notifications.popupTimeoutMs", parseInt(value))
            }
        }
    }

    // The user's own countdowns (TimerService): their end is shown through
    // every Do Not Disturb, and heard with this on.
    SettingsSection {
        Layout.fillWidth: true
        title: "Timers"
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Ring when a timer runs out"
            hint: "The alarm clock sound, in Do Not Disturb too: you started the timer."
            ShellToggle { checked: SettingsService.value("timer.sound"); onToggled: value => SettingsService.set("timer.sound", value) }
        }
    }
}
