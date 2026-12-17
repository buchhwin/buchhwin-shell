import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/power/StayAwakeLogic.js" as StayAwakeLogic

ColumnLayout {
    id: page
    spacing: Metrics.settingsGroupGap

    // Idle, lid and automatic profile settings exist once for battery and
    // once for the charger; the switch below picks the set these rows edit.
    // Machines without a battery only have the "ac" set.
    readonly property string source: !PowerService.hasBattery ? "ac"
        : PowerService.pageSource.length ? PowerService.pageSource : PowerService.source
    readonly property string sourceLabel: source === "battery" ? "On battery" : "Plugged in"
    function sourceValue(key) { return PowerService.sourceValue(source, key) }
    function setSourceValue(key, value) { PowerService.setSourceValue(source, key, value) }
    // The page opens on the active source again next time.
    PageActivity {
        onClosed: PowerService.pageSource = ""
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Battery"
        description: PowerService.remainingLabel

        // Charging, low or the page's ink, as in the control center's Power
        // page: a state colour only when there is a state to show.
        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceMd
            BatteryIcon { size: Metrics.iconXl }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                // "AC power" is words, so DigitText keeps it in the font.
                DigitText { text: PowerService.hasBattery ? Typography.besideCapsule(PowerService.percent) : "AC power"; pixelSize: Typography.headlineSize }
                ShellText { text: PowerService.stateLabel; role: "small"; muted: true }
            }
            ShellText {
                visible: PowerService.device !== null && PowerService.device.healthPercentage > 0
                text: PowerService.device ? "Health " + Math.round(PowerService.device.healthPercentage) + "%" : ""  // digits: font - inside words
                role: "small"; muted: true
            }
        }
        SettingRow {
            visible: PowerService.hasBattery
            label: "In the bar and notch"
            SegmentedControl {
                current: SettingsService.value("appearance.batteryNumber") === false ? "symbol" : "number"
                options: [{ value: "number", label: "With number" }, { value: "symbol", label: "Symbol only" }]
                onSelected: value => SettingsService.set("appearance.batteryNumber", value === "number")
            }
        }
        SettingToggle {
            visible: PowerService.hasBattery
            path: "power.lowBatteryWarning"
            label: "Low battery warnings"
            description: "Below 10% and 5% they stay until closed"
        }
        SettingRow {
            visible: PowerService.hasBattery
            label: "Warn at"
            enabled: SettingsService.value("power.lowBatteryWarning")
            opacity: enabled ? 1 : Effects.disabledOpacity
            ShellSelect {
                current: String(SettingsService.value("power.lowBatteryLevel"))
                options: [{ value: "10", label: "10%" }, { value: "15", label: "15%" }, { value: "20", label: "20%" }, { value: "25", label: "25%" }]
                onSelected: value => SettingsService.set("power.lowBatteryLevel", parseInt(value))
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Power profile"

        SettingRow {
            label: "Profile"
            SegmentedControl {
                current: String(PowerService.profile)
                options: [
                    { value: String(PowerProfile.PowerSaver), label: "Power saver", icon: "󰌪" },
                    { value: String(PowerProfile.Balanced), label: "Balanced", icon: "󰾅" }
                ].concat(PowerService.hasPerformance ? [{ value: String(PowerProfile.Performance), label: "Performance", icon: "󰓅" }] : [])
                onSelected: value => PowerService.setProfile(parseInt(value))
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Sleep"

        // How long, as on the control center's Power page; the battery
        // popup's switch and the control center's tile start the last choice
        // made here or there again.
        SettingRow {
            label: "Stay awake"
            description: IdleService.stayAwakeMode === "1h" ? IdleService.stayAwakeSubtitle : "Pauses screen off, lock and sleep"
            ShellSelect {
                current: IdleService.stayAwakeMode
                // The control center's words (StayAwakeLogic.title).
                options: StayAwakeLogic.MODES.filter(mode => mode === "off" || mode === "1h" || mode === "manual"
                                                     || IdleService.stayAwakeMode === mode || IdleService.stayAwakeOffered(mode))
                    .map(mode => ({ value: mode, label: StayAwakeLogic.title(mode) }))
                onSelected: value => IdleService.chooseStayAwake(value)
            }
        }
        SettingToggle {
            path: "power.lockBeforeSleep"
            label: "Lock before sleep"
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Idle and lid"
        hint: "Apps playing video keep the screen on."
        // The rows below are kept for the battery and the charger each, and
        // plugging in or unplugging switches between them: the switch says
        // which set they edit.
        actions: SegmentedControl {
            visible: PowerService.hasBattery
            accessibleName: "Settings for"
            current: page.source
            options: [
                { value: "battery", label: "On battery", icon: Icons.battery, badge: PowerService.source === "battery" ? "Now" : "" },
                { value: "ac", label: "Plugged in", icon: "󰚥", badge: PowerService.source === "ac" ? "Now" : "" }
            ]
            onSelected: value => PowerService.pageSource = value
        }

        SettingRow {
            label: "Screen off"
            ShellSelect {
                current: String(page.sourceValue("screenOffMinutes"))
                options: [{ value: "0", label: "Never" }, { value: "5", label: "5 min" }, { value: "10", label: "10 min" }, { value: "15", label: "15 min" }, { value: "30", label: "30 min" }]
                onSelected: value => page.setSourceValue("screenOffMinutes", parseInt(value))
            }
        }
        SettingRow {
            label: "Lock"
            ShellSelect {
                current: String(page.sourceValue("lockMinutes"))
                options: [{ value: "0", label: "Never" }, { value: "5", label: "5 min" }, { value: "10", label: "10 min" }, { value: "15", label: "15 min" }, { value: "30", label: "30 min" }]
                onSelected: value => page.setSourceValue("lockMinutes", parseInt(value))
            }
        }
        SettingRow {
            label: "Screen off when locked"
            ShellSelect {
                current: String(page.sourceValue("lockedScreenOffMinutes"))
                options: [{ value: "0", label: "Never" }, { value: "1", label: "1 min" }, { value: "2", label: "2 min" }, { value: "5", label: "5 min" }]
                onSelected: value => page.setSourceValue("lockedScreenOffMinutes", parseInt(value))
            }
        }
        SettingRow {
            label: "Sleep"
            ShellSelect {
                current: String(page.sourceValue("suspendMinutes"))
                options: [{ value: "0", label: "Never" }, { value: "15", label: "15 min" }, { value: "30", label: "30 min" }, { value: "60", label: "1 h" }]
                onSelected: value => page.setSourceValue("suspendMinutes", parseInt(value))
            }
        }
        SettingRow {
            label: "When the lid closes"
            description: page.sourceValue("lidAction") === "screenOff" ? "Only the laptop screen turns off"
                : "Stays awake with an external display"
            ShellSelect {
                current: page.sourceValue("lidAction")
                options: [{ value: "suspend", label: "Sleep" }, { value: "lock", label: "Lock only" }, { value: "screenOff", label: "Screen off" }, { value: "nothing", label: "Nothing" }]
                onSelected: value => page.setSourceValue("lidAction", value)
            }
        }
        SettingRow {
            visible: PowerService.hasBattery
            label: "Power profile"
            description: page.source === "battery" ? "Set when you unplug" : "Set when you plug in"
            ShellSelect {
                current: page.sourceValue("profile")
                options: [{ value: "keep", label: "Don't change" }, { value: "powerSaver", label: "Power saver" },
                          { value: "balanced", label: "Balanced" }]
                    .concat(PowerService.hasPerformance || page.sourceValue("profile") === "performance" ? [{ value: "performance", label: "Performance" }] : [])
                onSelected: value => page.setSourceValue("profile", value)
            }
        }
    }
}
