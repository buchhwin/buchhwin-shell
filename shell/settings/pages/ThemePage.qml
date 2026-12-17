import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/appearance/AnimationLogic.js" as AnimationLogic
import "../../../services/settings/SwatchLogic.js" as Swatch

// Settings > Theme: dark or light, the accent, the fonts and the motion;
// then the panels, the window effects and the cursor (AppearancePage).
ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap

    // The choices, and the accent in use after them when it is none of them
    // (Colors.accentSwatches), so there is always a chosen swatch. The ink
    // as the accent has its own swatch, never one of these.
    readonly property var accents: Colors.accentSwatches
    readonly property var fontFamilies: {
        const seen = {}
        return Qt.fontFamilies().filter(name => !name.startsWith(".") && !seen[name] && (seen[name] = true))
            .map(name => ({ value: name, label: name }))
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Colors"

        SettingRow {
            label: "Mode"
            SegmentedControl {
                current: SettingsService.theme
                options: [
                    { value: "dark", label: "Dark", icon: "󰖔" },
                    { value: "light", label: "Light", icon: "󰖙" }
                ]
                onSelected: value => SettingsService.set("appearance.theme", value)
            }
        }

        // The accent's row and its swatches are one row of the card.
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            SettingRow {
                Layout.fillWidth: true
                label: "Accent color"
                ShellText { text: "From wallpaper"; role: "small"; muted: true }
                ShellToggle {
                    // Its own name: SettingRow would give it the row's, "Accent color".
                    accessibleName: "Accent color from wallpaper"
                    checked: SettingsService.value("appearance.accentFromWallpaper")
                    onToggled: value => SettingsService.setAll({ "appearance.accentFromWallpaper": value, "appearance.accentInk": false })
                }
            }
            Flow {
                Layout.fillWidth: true
                Layout.bottomMargin: Metrics.spaceXs
                spacing: Metrics.spaceSm
                // The ink itself as the accent: white on dark panels, black on
                // light ones.
                ColorSwatch {
                    fill: Colors.text
                    label: "Ink"
                    selected: Colors.accentInk
                    onActivated: SettingsService.setAll({ "appearance.accentInk": true, "appearance.accentFromWallpaper": false })
                }
                Repeater {
                    model: root.accents
                    ColorSwatch {
                        required property string modelData
                        fill: modelData
                        label: Swatch.nameOf(modelData)
                        selected: !Colors.accentInk && SettingsService.accent.toLowerCase() === modelData
                        onActivated: SettingsService.setAll({ "appearance.accentInk": false, "appearance.accentFromWallpaper": false,
                                                             "appearance.accent": modelData })
                    }
                }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Font"
        estimatedRows: 3

        keywords: "fonts interface monospace font text size small normal large larger scales schrift schriftart textgröße schriftgröße größe"
        lazyBody: ColumnLayout {
            SettingRow {
                label: "Interface"
                ShellSelect {
                    options: root.fontFamilies
                    current: SettingsService.fontFamily
                    previewFonts: true
                    onSelected: value => SettingsService.set("appearance.fontFamily", value)
                }
            }
            SettingRow {
                label: "Monospace"
                ShellSelect {
                    options: root.fontFamilies
                    current: SettingsService.monoFontFamily
                    previewFonts: true
                    onSelected: value => SettingsService.set("appearance.monoFontFamily", value)
                }
            }
            SettingRow {
                label: "Text size"
                ShellSelect {
                    current: String(SettingsService.value("appearance.fontScale"))
                    options: [{ value: "0.9", label: "Small" }, { value: "1", label: "Normal" },
                              { value: "1.1", label: "Large" }, { value: "1.25", label: "Larger" }]
                    onSelected: value => SettingsService.set("appearance.fontScale", Number(value))
                }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Animations"
        estimatedRows: 5

        keywords: "animations full reduced off preview animation style balanced snappy bouncy smooth preset windows pop in slide grow workspaces slide & fade fade motion animationen stil federnd fenster arbeitsflächen bewegung"
        lazyBody: ColumnLayout {
            SettingRow {
                label: "Animations"
                description: SettingsService.animationMode === "reduced" ? "Fades only, no movement" : ""
                SegmentedControl {
                    current: SettingsService.animationMode
                    options: [
                        { value: "full", label: "Full" },
                        { value: "reduced", label: "Reduced" }, { value: "off", label: "Off" }
                    ]
                    onSelected: value => SettingsService.set("appearance.animationMode", value)
                }
            }
            SettingRow {
                label: "Animation style"
                ShellSelect {
                    enabledState: SettingsService.animationMode !== "off"
                    current: AnimationLogic.preset(SettingsService.animationPreset)
                    options: [{ value: "balanced", label: "Balanced" }, { value: "snappy", label: "Snappy" },
                              { value: "bouncy", label: "Bouncy" }, { value: "smooth", label: "Smooth" }]
                    onSelected: value => SettingsService.set("appearance.animationPreset", value)
                }
            }
            // The style, seen: a knob that runs from one end of its track to the
            // other on the shell's own spring whenever the style changes, and
            // again on a click.
            SettingRow {
                label: "Preview"
                wide: true
                Rectangle {
                    id: motionSample
                    Layout.fillWidth: true
                    implicitHeight: Metrics.controlHeight
                    radius: height / 2
                    color: Colors.surface2
                    border.width: Metrics.borderWidth
                    border.color: Colors.borderInner
                    property bool atEnd: false
                    function play() { atEnd = !atEnd }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Play the animation style"
                    Accessible.onPressAction: play()
                    Connections {
                        target: SettingsService
                        function onAnimationPresetChanged() { motionSample.play() }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        enabled: Animations.motionEnabled
                        onClicked: motionSample.play()
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: motionSample.atEnd ? motionSample.width - width - Metrics.spaceXs : Metrics.spaceXs
                        width: motionSample.height * 2 - Metrics.spaceXs * 2
                        height: motionSample.height - Metrics.spaceXs * 2
                        radius: height / 2
                        color: Colors.accentFill
                        Behavior on x { enabled: Animations.motionEnabled; SpringMotion {} }
                    }
                }
            }
            SettingRow {
                label: "Windows"
                description: "How a window opens and closes"
                ShellSelect {
                    enabledState: SettingsService.animationMode === "full"
                    current: AnimationLogic.windowStyle(SettingsService.windowAnimation)
                    options: [{ value: "popin", label: "Pop in" }, { value: "slide", label: "Slide" }, { value: "gnomed", label: "Grow" }, { value: "bouncy", label: "Bouncy" }]
                    onSelected: value => SettingsService.set("appearance.windowAnimation", value)
                }
            }
            SettingRow {
                label: "Workspaces"
                description: "How a workspace change moves"
                ShellSelect {
                    enabledState: SettingsService.animationMode === "full"
                    current: AnimationLogic.workspaceStyle(SettingsService.workspaceAnimation)
                    options: [{ value: "slide", label: "Slide" }, { value: "slidefade", label: "Slide & fade" }, { value: "fade", label: "Fade" }, { value: "bouncy", label: "Bouncy" }]
                    onSelected: value => SettingsService.set("appearance.workspaceAnimation", value)
                }
            }
        }
    }

    AppearancePage { Layout.fillWidth: true }
}
