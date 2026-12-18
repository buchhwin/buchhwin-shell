import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    spacing: Metrics.settingsGroupGap

    SettingsSection {
        Layout.fillWidth: true
        title: "Keyboard"

        SettingRow {
            label: "Layout"
            ShellSelect {
                // "" is the system's layout (localectl's), named by its code.
                options: [{ value: "", label: "System (" + InputService.systemLayoutName + ")" }].concat(InputService.layouts)
                current: SettingsService.value("input.kbLayout")
                onSelected: value => {
                    SettingsService.set("input.kbVariant", "")
                    SettingsService.set("input.kbLayout", value)
                }
            }
        }
        // Only for a layout chosen here: the system's comes with its own variant, which a
        // variant set here would not change (InputLogic.values).
        SettingRow {
            visible: SettingsService.value("input.kbLayout") !== ""
            label: "Variant"
            ShellSelect {
                options: InputService.variantsFor(SettingsService.value("input.kbLayout"))
                current: SettingsService.value("input.kbVariant")
                onSelected: value => SettingsService.set("input.kbVariant", value)
            }
        }
        SettingRow {
            label: "Repeat rate"
            description: "Characters per second"
            ShellSelect {
                current: String(SettingsService.value("input.repeatRate"))
                options: [{ value: "20", label: "20" }, { value: "25", label: "25" }, { value: "35", label: "35" }, { value: "50", label: "50" }]
                onSelected: value => SettingsService.set("input.repeatRate", parseInt(value))
            }
        }
        SettingRow {
            label: "Delay"
            description: "Before repeating starts"
            SegmentedControl {
                current: String(SettingsService.value("input.repeatDelay"))
                options: [{ value: "250", label: "Short" }, { value: "400", label: "Medium" }, { value: "600", label: "Long" }]
                onSelected: value => SettingsService.set("input.repeatDelay", parseInt(value))
            }
        }
        ShellTextField {
            // A test line, not a value (SettingsPanel.pendingEdits).
            property bool scratch: true
            Layout.fillWidth: true
            icon: "󰌌"
            placeholder: "Type here to test layout and repeat"
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Mouse and pointer"

        SettingRow {
            label: "Speed"
            wide: true
            // Written on release: a write per tick would apply a Hyprland option each time.
            // The fill runs from the middle, libinput's own speed.
            ShellSlider {
                slim: true
                id: speedSlider
                Layout.fillWidth: true
                origin: 0.5
                value: (SettingsService.value("input.sensitivity") + 1) / 2
                onReleased: value => SettingsService.set("input.sensitivity", Math.round((value * 2 - 1) * 20) / 20)
            }
            // As wide as its widest reading, so the slider does not shift.
            ShellText {
                readonly property int percent: Math.round((speedSlider.pressed ? speedSlider.liveValue * 2 - 1
                                                                               : SettingsService.value("input.sensitivity")) * 100)
                text: percent === 0 ? "Default" : (percent > 0 ? "+" : "-") + Math.abs(percent) + "%"  // digits: font - beside its own level
                role: "small"; muted: true
                Layout.minimumWidth: Math.max(Metrics.iconXl, speedDefaultProbe.implicitWidth, speedEndProbe.implicitWidth)
                ShellText { id: speedDefaultProbe; visible: false; role: "small"; text: "Default" }
                ShellText { id: speedEndProbe; visible: false; role: "small"; text: "+100%" }
            }
        }
        SettingRow {
            label: "Natural scrolling (mouse)"
            ShellToggle { checked: SettingsService.value("input.mouseNaturalScroll"); onToggled: value => SettingsService.set("input.mouseNaturalScroll", value) }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Touchpad"

        SettingRow {
            label: "Natural scrolling"
            ShellToggle { checked: SettingsService.value("input.touchpadNaturalScroll"); onToggled: value => SettingsService.set("input.touchpadNaturalScroll", value) }
        }
        SettingRow {
            label: "Scroll speed"
            description: "How far two fingers scroll"
            wide: true
            ShellSlider {
                slim: true
                id: scrollSlider
                Layout.fillWidth: true
                from: 0.2
                to: 2
                value: SettingsService.value("input.touchpadScrollFactor")
                onReleased: value => SettingsService.set("input.touchpadScrollFactor", Math.round(value * 20) / 20)
            }
            ShellText {
                text: Math.round((scrollSlider.pressed ? scrollSlider.liveValue : SettingsService.value("input.touchpadScrollFactor")) * 100) + "%"  // digits: font - beside its own level
                role: "small"; muted: true; Layout.minimumWidth: Metrics.iconXl
            }
        }
        SettingRow {
            label: "Tap to click"
            ShellToggle { checked: SettingsService.value("input.tapToClick"); onToggled: value => SettingsService.set("input.tapToClick", value) }
        }
        SettingRow {
            label: "Disable while typing"
            ShellToggle { checked: SettingsService.value("input.disableWhileTyping"); onToggled: value => SettingsService.set("input.disableWhileTyping", value) }
        }
    }
}
