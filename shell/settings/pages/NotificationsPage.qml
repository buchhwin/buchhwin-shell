import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/appearance/TimeFormat.js" as TimeFormat

ColumnLayout {
    id: page
    spacing: Metrics.pageGap
    readonly property var appRows: NotificationService.ruleRows()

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
        SettingRow {
            Layout.fillWidth: true
            label: "Not muted in fullscreen"
            hint: "Window classes whose fullscreen window lets notifications through, separated by commas. Wfica is the Citrix desktop."
            StoredTextField {
                Layout.fillWidth: true
                placeholder: "Wfica"
                storedText: SettingsService.value("notifications.fullscreenExceptions")
                onCommit: value => SettingsService.set("notifications.fullscreenExceptions",
                                                       value.split(/[,\s]+/).filter(part => part.length).join(", "))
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
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Play a sound"
            hint: "A short sound for a notification that pops up, never in Do Not Disturb or while muted. Off per app below."
            ShellToggle { checked: SettingsService.value("notifications.sounds"); onToggled: value => SettingsService.set("notifications.sounds", value) }
        }
    }

    // Off by default: the words of every notification on disk
    // (NotificationService.keepsHistory, SavedLogic).
    SettingsSection {
        Layout.fillWidth: true
        title: "History"
        scope: "notifications.keepHistory"
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Keep notifications across restarts"
            hint: "The newest 50, without pictures or buttons, in a file only you can read"
            ShellToggle { checked: SettingsService.value("notifications.keepHistory"); onToggled: value => SettingsService.set("notifications.keepHistory", value) }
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
            hint: "The alarm clock sound, in Do Not Disturb too: you started the timer. A Focus session rings the same way at its end."
            ShellToggle { checked: SettingsService.value("timer.sound"); onToggled: value => SettingsService.set("timer.sound", value) }
        }
    }

    // Per app: the rule the notification centre's bell toggles (Normal,
    // Muted) and the one set only here (Always urgent). A rule used to be
    // visible only over its app's group in the centre, so a muted app with
    // nothing in the history stayed muted where nobody could see it.
    SettingsSection {
        Layout.fillWidth: true
        title: "Apps"
        hint: "Muted apps never pop up. Always urgent ones pop up through everything but a Do Not Disturb you turned on yourself, Never muted ones through that too. Teams and Outlook are apps of their own, not the browser's."
        EmptyState {
            Layout.fillWidth: true
            row: true
            visible: page.appRows.length === 0
            icon: "󰂚"
            title: "No apps yet"
            description: "An app appears here once it has sent a notification"
        }
        // Keyed by the app keys, strings (pitfall 76): a notification that
        // comes while the page is open does not rebuild every row.
        Repeater {
            model: ScriptModel { values: page.appRows.map(row => row.key) }
            SettingRow {
                id: appRow
                required property string modelData
                readonly property var row: page.appRows.find(entry => entry.key === modelData)
                    || ({ key: modelData, name: modelData, rule: "default" })
                Layout.fillWidth: true
                label: row.name
                // The app's sound, while sounds are on (NotificationService.appSound).
                ShellButton {
                    readonly property bool sounding: NotificationService.appSound(appRow.modelData)
                    visible: SettingsService.value("notifications.sounds") === true
                    compact: true
                    icon: sounding ? "\u{f057e}" : "\u{f075f}"
                    variant: sounding ? "ghost" : "surface"
                    toolTip: sounding ? "Sound on · click to turn it off for this app" : "Sound off · click to turn it on"
                    onClicked: NotificationService.setAppSound(appRow.modelData, !sounding)
                }
                SegmentedControl {
                    Layout.fillWidth: true
                    current: appRow.row.rule
                    options: [{ value: "default", label: "Normal" }, { value: "mute", label: "Muted" },
                              { value: "critical", label: "Always urgent" }, { value: "always", label: "Never muted" }]
                    onSelected: value => NotificationService.setAppRule(appRow.modelData, value)
                }
            }
        }
    }
}
