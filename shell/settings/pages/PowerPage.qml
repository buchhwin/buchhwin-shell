import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/power/StayAwakeLogic.js" as StayAwakeLogic

ColumnLayout {
    id: page
    spacing: Metrics.pageGap

    // The idle and lid rows are one set, on battery and plugged in alike;
    // only the profile set on plugging in or unplugging is per source.
    function idleValue(key) { return PowerService.idleValue(key) }
    function setIdleValue(key, value) { PowerService.setIdleValue(key, value) }

    SettingsSection {
        Layout.fillWidth: true
        title: "Battery"
        description: PowerService.remainingLabel.length ? PowerService.remainingLabel : ""

        SettingRow {
            Layout.fillWidth: true
            visible: PowerService.hasBattery
            label: "In the bar and notch"
            hint: "The battery's symbol with its number, or the symbol alone"
            SegmentedControl {
                Layout.fillWidth: true
                current: SettingsService.value("appearance.batteryNumber") === false ? "symbol" : "number"
                options: [{ value: "number", label: "With number" }, { value: "symbol", label: "Symbol only" }]
                onSelected: value => SettingsService.set("appearance.batteryNumber", value === "number")
            }
        }

        // Charging, low or the page's ink, as in the control center's Power
        // page: a state colour only when there is a state to show.
        RowLayout {
            spacing: Metrics.spaceMd
            BatteryIcon { size: Metrics.iconXl }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                // The page's reading in the look's digits, as the control
                // center's Power page draws the same row (round 22), beside
                // the capsule by its rule (Typography.besideCapsule, round
                // 23). "AC power" is words, so DigitText keeps it in the font.
                DigitText { text: PowerService.hasBattery ? Typography.besideCapsule(PowerService.percent) : "AC power"; pixelSize: Typography.headlineSize }
                ShellText { text: PowerService.stateLabel; role: "small"; muted: true }
            }
            ShellText {
                visible: PowerService.device !== null && PowerService.device.healthPercentage > 0
                text: PowerService.device ? "Health " + Math.round(PowerService.device.healthPercentage) + "%" : ""  // digits: font - inside words
                role: "small"; muted: true
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        visible: PowerService.hasBattery
        title: "Low battery"
        hint: "Warnings while running on battery; below 10% and 5% they stay until you close them"

        SettingToggle {
            Layout.fillWidth: true
            path: "power.lowBatteryWarning"
            label: "Low battery warnings"
        }
        SettingRow {
            label: "Warn at"
            enabled: SettingsService.value("power.lowBatteryWarning")
            opacity: enabled ? 1 : Effects.disabledOpacity
            SegmentedControl {
                Layout.fillWidth: true
                current: String(SettingsService.value("power.lowBatteryLevel"))
                options: [{ value: "10", label: "10%" }, { value: "15", label: "15%" }, { value: "20", label: "20%" }, { value: "25", label: "25%" }]
                onSelected: value => SettingsService.set("power.lowBatteryLevel", parseInt(value))
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Power profile"
        hint: "Balance performance against battery life and fan noise"

        SegmentedControl {
            Layout.fillWidth: true
            current: String(PowerService.profile)
            options: [
                { value: String(PowerProfile.PowerSaver), label: "Power saver", icon: "󰌪" },
                { value: String(PowerProfile.Balanced), label: "Balanced", icon: "󰾅" }
            ].concat(PowerService.hasPerformance ? [{ value: String(PowerProfile.Performance), label: "Performance", icon: "󰓅" }] : [])
            onSelected: value => PowerService.setProfile(parseInt(value))
        }
        Repeater {
            model: PowerService.hasBattery ? [{ source: "battery", label: "When you unplug" }, { source: "ac", label: "When you plug in" }] : []
            SettingRow {
                id: profileRow
                required property var modelData
                Layout.fillWidth: true
                label: profileRow.modelData.label
                SegmentedControl {
                    Layout.fillWidth: true
                    current: PowerService.profileFor(profileRow.modelData.source)
                    options: [{ value: "keep", label: "Don't change" }, { value: "powerSaver", label: "Power saver" },
                              { value: "balanced", label: "Balanced" }]
                        .concat(PowerService.hasPerformance || PowerService.profileFor(profileRow.modelData.source) === "performance" ? [{ value: "performance", label: "Performance" }] : [])
                    onSelected: value => PowerService.setProfileFor(profileRow.modelData.source, value)
                }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Sleep"
        hint: PowerService.hasBattery ? "These apply on battery and when plugged in" : ""

        // How long, as on the control center's Power page; the battery
        // popup's switch and the control center's tile start the last choice
        // made here or there again.
        SettingRow {
            label: "Stay awake"
            hint: "Pauses screen off, lock and sleep. The switch in the battery popup starts the last choice again; a restart of the shell ends it"
            SegmentedControl {
                Layout.fillWidth: true
                current: IdleService.stayAwakeMode
                // The control center's words (StayAwakeLogic.title).
                options: StayAwakeLogic.MODES.filter(mode => mode === "off" || mode === "1h" || mode === "manual"
                                                     || IdleService.stayAwakeMode === mode || IdleService.stayAwakeOffered(mode))
                    .map(mode => ({ value: mode, label: StayAwakeLogic.title(mode) }))
                onSelected: value => IdleService.chooseStayAwake(value)
            }
        }
        ShellText {
            Layout.fillWidth: true
            visible: IdleService.stayAwakeMode === "1h"
            text: IdleService.stayAwakeSubtitle
            role: "small"; muted: true
        }
        SettingToggle {
            Layout.fillWidth: true
            path: "power.lockBeforeSleep"
            label: "Lock before sleep"
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "When idle"
        hint: "On battery and plugged in alike. Apps that are playing video prevent this automatically."

        SettingRow {
            label: "Screen off"
            SegmentedControl {
                Layout.fillWidth: true
                current: String(page.idleValue("screenOffMinutes"))
                options: [{ value: "0", label: "Never" }, { value: "5", label: "5 min" }, { value: "10", label: "10 min" }, { value: "15", label: "15 min" }, { value: "30", label: "30 min" }]
                onSelected: value => page.setIdleValue("screenOffMinutes", parseInt(value))
            }
        }
        SettingRow {
            label: "Lock"
            SegmentedControl {
                Layout.fillWidth: true
                current: String(page.idleValue("lockMinutes"))
                options: [{ value: "0", label: "Never" }, { value: "5", label: "5 min" }, { value: "10", label: "10 min" }, { value: "15", label: "15 min" }, { value: "30", label: "30 min" }]
                onSelected: value => page.setIdleValue("lockMinutes", parseInt(value))
            }
        }
        SettingRow {
            label: "Screen off when locked"
            SegmentedControl {
                Layout.fillWidth: true
                current: String(page.idleValue("lockedScreenOffMinutes"))
                options: [{ value: "0", label: "Never" }, { value: "1", label: "1 min" }, { value: "2", label: "2 min" }, { value: "5", label: "5 min" }]
                onSelected: value => page.setIdleValue("lockedScreenOffMinutes", parseInt(value))
            }
        }
        SettingRow {
            label: "Sleep"
            SegmentedControl {
                Layout.fillWidth: true
                current: String(page.idleValue("suspendMinutes"))
                options: [{ value: "0", label: "Never" }, { value: "15", label: "15 min" }, { value: "30", label: "30 min" }, { value: "60", label: "1 h" }]
                onSelected: value => page.setIdleValue("suspendMinutes", parseInt(value))
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Lid"

        SettingRow {
            label: "When the lid closes"
            hint: page.idleValue("lidAction") === "screenOff"
                ? "Everything keeps running and only the laptop screen turns off; on a docking station the windows move to the external display"
                : "With an external display connected the laptop stays awake and its screen turns off"
            SegmentedControl {
                Layout.fillWidth: true
                current: page.idleValue("lidAction")
                options: [{ value: "suspend", label: "Sleep" }, { value: "lock", label: "Lock only" }, { value: "screenOff", label: "Screen off" }, { value: "nothing", label: "Nothing" }]
                onSelected: value => page.setIdleValue("lidAction", value)
            }
        }
    }
}
