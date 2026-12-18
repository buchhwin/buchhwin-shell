import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The panels, the window effects and the cursor, under Theme's sections.
ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap

    // The cursor themes are looked for once per showing of Settings, as the page comes into view.
    PageActivity { onFirstOpened: AppearanceService.loadCursors() }

    // Transparency previews while it is dragged and is stored on the release. A drag that ends
    // without one (Settings closed by a key mid-drag, the grab taken) leaves no unsaved preview
    // on the panels.
    readonly property bool windowShown: QsWindow.window !== null && QsWindow.window.visible
    onWindowShownChanged: if (!windowShown) PanelStyleService.clearPreview("default")

    // Every shell surface's colour and transparency; sliders preview live.
    SettingsSection {
        id: panelSection
        Layout.fillWidth: true
        title: "Panels"

        readonly property var choice: Colors.panelColorChoices.find(item => item.value === PanelStyleService.color)
        property string customError: ""

        function applyCustom() {
            if (PanelStyleService.setColor(customColor.text, Colors.dark)) customColor.text = ""
            else customError = "Enter a hex color like #1e2433 or #234."
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            SettingRow {
                label: "Background color"
                description: "A light one switches to the light theme"
                ShellText {
                    text: PanelStyleService.color === "auto" ? "Theme colors"
                        : panelSection.choice ? panelSection.choice.label : "Custom " + PanelStyleService.color
                    role: "small"; muted: true
                }
            }
            Flow {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                Repeater {
                    model: [{ value: "auto", label: "Theme colors" }].concat(Colors.panelColorChoices)
                    ColorSwatch {
                        required property var modelData
                        readonly property bool isAuto: modelData.value === "auto"
                        fill: isAuto ? Colors.surface1 : modelData.value
                        label: modelData.label
                        outlined: true
                        selected: PanelStyleService.color === modelData.value
                        mark: isAuto ? "󰔎" : ""
                        markColor: isAuto ? Colors.text : PanelStyleService.isLight(modelData.value) ? Colors.onLightSwatch : Colors.onDarkSwatch
                        onActivated: PanelStyleService.setColor(modelData.value, Colors.dark)
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: Metrics.spaceXs
                spacing: Metrics.spaceSm
                ShellTextField {
                    id: customColor
                    Layout.fillWidth: true
                    icon: "󰏘"
                    placeholder: "Custom color, e.g. #1e2433"
                    onAccepted: panelSection.applyCustom()
                    onTextChanged: panelSection.customError = ""
                }
                Rectangle {
                    readonly property string hex: PanelStyleService.normalizeHex(customColor.text)
                    visible: hex.length > 0
                    implicitWidth: Metrics.controlHeight
                    implicitHeight: Metrics.controlHeight
                    radius: Metrics.radiusInner
                    color: visible ? hex : "transparent"
                    border.width: Metrics.borderWidth
                    border.color: Colors.borderStrong
                }
                ShellButton {
                    text: "Apply"
                    enabledState: customColor.text.trim().length > 0
                    onClicked: panelSection.applyCustom()
                }
            }
            ShellText {
                Layout.fillWidth: true
                visible: panelSection.customError.length > 0
                text: panelSection.customError
                role: "small"; color: Colors.danger; wrapMode: Text.Wrap
            }
        }
        // The panels stay readable against the theme; the button brings the desktop and apps along.
        RowLayout {
            Layout.fillWidth: true
            visible: PanelStyleService.customColor && !PanelStyleService.matchesTheme(Colors.dark)
            spacing: Metrics.spaceSm
            ShellIcon { glyph: Icons.info; size: Metrics.iconSm; color: Colors.mutedText }
            ShellText {
                Layout.fillWidth: true
                text: "The desktop and apps follow the theme"
                role: "small"; muted: true; wrapMode: Text.Wrap
            }
            ShellButton {
                text: PanelStyleService.lightColor ? "Use light theme" : "Use dark theme"
                compact: true
                onClicked: SettingsService.set("appearance.theme", PanelStyleService.lightColor ? "light" : "dark")
            }
        }

        // Shown as transparency, stored as opacity; the dock may have its own.
        SettingRow {
            label: "Transparency"
            wide: true
            // A light panel has a floor (PanelStyleLogic.LIGHT_MIN_OPACITY).
            description: Colors.surfaceDark ? ""
                : "At most " + Math.round((1 - PanelStyleService.lightMinOpacity) * 100) + "% on a light panel"
            ShellSlider {
                id: opacitySlider
                slim: true
                Layout.fillWidth: true
                from: PanelStyleService.minOpacity; to: 1
                value: PanelStyleService.defaultOpacity
                onMoved: value => PanelStyleService.setPreview(value)
                onReleased: value => PanelStyleService.setDefaultOpacity(value)
                onPressedChanged: if (!pressed) PanelStyleService.clearPreview("default")
            }
            ShellText {
                Layout.minimumWidth: Metrics.iconXl
                // The figures follow the thumb while it is held, as on the Input page.
                text: Math.round((1 - (opacitySlider.pressed ? opacitySlider.liveValue : PanelStyleService.defaultOpacity)) * 100) + "%"  // digits: font - beside its own level
                role: "small"
                muted: true
            }
        }

    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Windows & effects"
        estimatedRows: 8

        keywords: "dim behind panels darken blur translucent transparent shows the windows behind graphics window corners shell corners rounding round the screen corners bezel window borders border width gap gaps between windows screen edge abdunkeln unschärfe transparenz ecken rahmen rahmenbreite abstand bildschirmrand effekte"
        lazyBody: ColumnLayout {
            SettingToggle {
                Layout.fillWidth: true
                path: "appearance.panelScrim"
                label: "Dim behind panels"
            }
            SettingRow {
                label: "Blur"
                wide: true
                ShellSlider {
                    id: blurSlider
                    slim: true
                    Layout.fillWidth: true
                    value: SettingsService.blurStrength
                    onReleased: value => SettingsService.set("appearance.blurStrength", Math.round(value * 100) / 100)
                }
                ShellText { text: Math.round((blurSlider.pressed ? blurSlider.liveValue : SettingsService.blurStrength) * 100) + "%"; role: "small"; muted: true; Layout.minimumWidth: Metrics.iconXl } // digits: font - beside its own level
            }
            // Whole steps (IntegerSlider): rounded, the slider's own step went nowhere on short ranges.
            SettingRow {
                label: "Window corners"
                wide: true
                IntegerSlider {
                    id: windowRadiusSlider
                    Layout.fillWidth: true
                    from: 0; to: 32
                    value: SettingsService.windowRadius
                    onPicked: value => SettingsService.set("appearance.windowRadius", value)
                }
                ShellText { text: (windowRadiusSlider.pressed ? Math.round(windowRadiusSlider.liveValue) : SettingsService.windowRadius) + " px"; role: "small"; muted: true; Layout.minimumWidth: Metrics.iconXl } // digits: font - beside its own level
            }
            SettingRow {
                label: "Shell corners"
                description: "Panels, popups and cards"
                wide: true
                IntegerSlider {
                    id: shellRadiusSlider
                    Layout.fillWidth: true
                    from: 0; to: 32
                    value: SettingsService.value("appearance.shellRadius")
                    onPicked: value => SettingsService.set("appearance.shellRadius", value)
                }
                ShellText { text: (shellRadiusSlider.pressed ? Math.round(shellRadiusSlider.liveValue) : SettingsService.value("appearance.shellRadius")) + " px"; role: "small"; muted: true; Layout.minimumWidth: Metrics.iconXl } // digits: font - beside its own level
            }
            SettingRow {
                label: "Round the screen corners"
                ShellToggle {
                    checked: AppearanceService.screenCorners
                    onToggled: value => SettingsService.set("appearance.screenCorners", value)
                }
            }
            // 0 is no border; the width is kept while it is off.
            SettingRow {
                label: "Window borders"
                wide: true
                IntegerSlider {
                    id: borderSlider
                    Layout.fillWidth: true
                    from: 0; to: 8
                    value: SettingsService.borderEnabled ? SettingsService.borderSize : 0
                    onPicked: value => value === 0 ? SettingsService.set("appearance.borderEnabled", false)
                        : SettingsService.setAll({ "appearance.borderEnabled": true, "appearance.borderSize": value })
                }
                ShellText {
                    readonly property int shown: Math.round(borderSlider.pressed ? borderSlider.liveValue : borderSlider.value)
                    text: shown === 0 ? "Off" : shown + " px"  // digits: font - beside its own level
                    role: "small"; muted: true; Layout.minimumWidth: Metrics.iconXl
                }
            }
            SettingRow {
                label: "Gap between windows"
                wide: true
                IntegerSlider {
                    id: gapsInSlider
                    Layout.fillWidth: true
                    from: 0; to: 30
                    value: SettingsService.gapsIn
                    onPicked: value => SettingsService.set("appearance.gapsIn", value)
                }
                ShellText { text: (gapsInSlider.pressed ? Math.round(gapsInSlider.liveValue) : SettingsService.gapsIn) + " px"; role: "small"; muted: true; Layout.minimumWidth: Metrics.iconXl } // digits: font - beside its own level
            }
            SettingRow {
                label: "Gap to screen edge"
                wide: true
                IntegerSlider {
                    id: gapsOutSlider
                    Layout.fillWidth: true
                    from: 0; to: 60
                    value: SettingsService.gapsOut
                    onPicked: value => SettingsService.set("appearance.gapsOut", value)
                }
                ShellText { text: (gapsOutSlider.pressed ? Math.round(gapsOutSlider.liveValue) : SettingsService.gapsOut) + " px"; role: "small"; muted: true; Layout.minimumWidth: Metrics.iconXl } // digits: font - beside its own level
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Cursor"
        hint: "For apps started afterwards."

        SettingRow {
            label: "Theme"
            ShellSelect {
                options: AppearanceService.cursorThemes.map(theme => ({ value: theme.name, label: theme.label }))
                current: SettingsService.cursorTheme
                onSelected: value => SettingsService.set("appearance.cursorTheme", value)
            }
        }
        SettingRow {
            label: "Size"
            SegmentedControl {
                current: String(SettingsService.cursorSize)
                options: [{ value: "24", label: "24" }, { value: "32", label: "32" }, { value: "48", label: "48" }]
                onSelected: value => SettingsService.set("appearance.cursorSize", parseInt(value))
            }
        }
        // Only while the cursor chosen is the macOS one and it is missing (a profile
        // from another computer): a user happy with another cursor is not asked.
        RowLayout {
            Layout.fillWidth: true
            visible: AppearanceService.cursorsScanned && !AppearanceService.macCursorInstalled
                && String(SettingsService.cursorTheme).toLowerCase().startsWith("macos")
            spacing: Metrics.spaceSm
            ShellText {
                Layout.fillWidth: true
                text: "The macOS cursor is not installed."
                role: "small"; muted: true; wrapMode: Text.Wrap
            }
            ShellButton {
                text: "Install …"
                compact: true
                onClicked: {
                    Quickshell.execDetached([Paths.script("launch-terminal.sh"), "--hold", "--title", "macOS cursor install", "--", Paths.script("install-cursor-macos.sh")])
                    PanelService.close("settings")
                }
            }
            ShellButton { icon: Icons.refresh; compact: true; variant: "ghost"; toolTip: "Refresh"; onClicked: AppearanceService.loadCursors() }
        }
    }
}
