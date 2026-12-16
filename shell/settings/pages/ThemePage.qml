import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/appearance/AnimationLogic.js" as AnimationLogic
import "../../../services/settings/SwatchLogic.js" as Swatch
import "../../../services/settings/IconThemeCache.js" as IconThemeCache

// Settings > Theme: dark or light, the accent, the fonts and the motion.
// These lived on Appearance, which keeps the panels, Night Light, the window
// effects and the cursor.
GridLayout {
    id: root
    // One column, as every page (round 20): sections of different heights,
    // folding open and shut, side by side in a grid left gaps and jumps.
    // Side by side only what pairs (Audio's output and input).
    columns: 1
    columnSpacing: Metrics.pageGap
    rowSpacing: Metrics.pageGap

    // The choices, and the accent in use after them when it is none of them
    // (Colors.accentSwatches), so there is always a chosen swatch. The ink
    // as the accent has its own swatch, never one of these.
    readonly property var accents: Colors.accentSwatches
    // The installed icon themes, as KDE's settings find them (icon-themes.py),
    // read once a session and again when the Icons select opens
    // (IconThemeCache, round 22); "Like KDE" first.
    property var iconThemes: IconThemeCache.themes
    readonly property var iconOptions: [{ value: "", label: "Like KDE" }].concat(iconThemes)
    function iconLabel(name) {
        const entry = iconThemes.find(theme => theme.value === name)
        return entry ? entry.label : name
    }
    function readIconThemes() { if (!iconProc.running) iconProc.running = true }
    Component.onCompleted: if (!IconThemeCache.text.length) readIconThemes()
    Process {
        id: iconProc
        command: [Paths.script("icon-themes.py")]
        stdout: StdioCollector {
            // The same list as last time changes nothing: a new array would
            // rebuild the Icons select.
            onStreamFinished: if (IconThemeCache.take(text)) root.iconThemes = IconThemeCache.themes
        }
    }
    readonly property var fontFamilies: {
        const seen = {}
        return Qt.fontFamilies().filter(name => !name.startsWith(".") && !seen[name] && (seen[name] = true))
            .map(name => ({ value: name, label: name }))
    }

    SettingsSection {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        title: "Theme"
        hint: "Light, dark or automatic: by the clock or from sunset to sunrise"

        SegmentedControl {
            Layout.fillWidth: true
            current: SettingsService.theme
            options: [
                { value: "dark", label: "Dark", icon: "󰖔" },
                { value: "light", label: "Light", icon: "󰖙" },
                { value: "auto", label: "Automatic", icon: "󰔎" }
            ]
            onSelected: value => SettingsService.set("appearance.theme", value)
        }
        // How Automatic decides (SunService): by the clock, or by the sun at
        // the weather place - the one Night Light's sun mode uses.
        SettingRow {
            Layout.fillWidth: true
            visible: SettingsService.theme === "auto"
            label: "Automatic switches"
            SegmentedControl {
                Layout.fillWidth: true
                current: SettingsService.value("appearance.autoTheme")
                options: [{ value: "clock", label: "By the clock" }, { value: "sun", label: "By the sun" }]
                onSelected: value => SettingsService.set("appearance.autoTheme", value)
            }
        }
        // Today's times in sight under the choice, as Night Light's line says
        // its state: in the info dot alone, "By the sun" gave no answer - least
        // of all without a weather place to take the sun from.
        ShellText {
            Layout.fillWidth: true
            visible: SettingsService.theme === "auto" && text.length > 0
            text: SettingsService.value("appearance.autoTheme") === "sun" ? SunService.summary : "Dark from 19:00 to 07:00"
            role: "small"; muted: true; wrapMode: Text.Wrap
        }
        // Qt reads the icon theme once, when the shell starts, and
        // The shell's icons and KDE's are each their own (round 20); the
        // same list as KDE's, and either takes the other's with one click.
        SettingRow {
            Layout.fillWidth: true
            label: "Icons"
            hint: "The shell's icon pack. Changing it restarts the shell once Settings closes."
            ShellSelect {
                Layout.fillWidth: true
                options: root.iconOptions
                // A theme installed since shows once the list opens.
                onExpandedChanged: if (expanded) root.readIconThemes()
                current: SessionService.iconThemeSetting
                onSelected: value => SettingsService.set("appearance.iconTheme", value)
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            visible: kdeTakes.visible || shellTakes.visible
            ShellText {
                Layout.fillWidth: true
                text: "KDE uses " + (SessionService.kdeIconTheme.length ? root.iconLabel(SessionService.kdeIconTheme) : "its default")
                role: "small"; muted: true; elide: Text.ElideRight
            }
            ShellButton {
                id: shellTakes
                visible: SessionService.kdeIconTheme.length > 0 && SessionService.iconThemeSetting.length > 0
                    && SessionService.iconThemeSetting !== SessionService.kdeIconTheme
                compact: true; variant: "surface"
                text: "Use KDE's"
                onClicked: SettingsService.set("appearance.iconTheme", SessionService.kdeIconTheme)
            }
            ShellButton {
                id: kdeTakes
                visible: SessionService.iconThemeSetting.length > 0 && SessionService.iconThemeSetting !== SessionService.kdeIconTheme
                compact: true; variant: "surface"
                text: "Set in KDE"
                onClicked: SessionService.setKdeIconTheme(SessionService.iconThemeSetting)
            }
        }

        SettingRow {
            Layout.fillWidth: true
            labelFills: true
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

    SettingsSection {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        title: "Font"
        hint: "Interface font and monospace font of the shell"

        keywords: "fonts interface monospace digits font dots dot matrix clocks readouts text size small normal large larger scales schrift schriftart textgröße schriftgröße größe ziffern punkte punktmatrix"
        lazyBody: ColumnLayout {
            SettingRow {
                label: "Interface"
                ShellSelect {
                    Layout.fillWidth: true
                    options: root.fontFamilies
                    current: SettingsService.fontFamily
                    previewFonts: true
                    onSelected: value => SettingsService.set("appearance.fontFamily", value)
                }
            }
            SettingRow {
                label: "Monospace"
                ShellSelect {
                    Layout.fillWidth: true
                    options: root.fontFamilies
                    current: SettingsService.monoFontFamily
                    previewFonts: true
                    onSelected: value => SettingsService.set("appearance.monoFontFamily", value)
                }
            }
            SettingRow {
                label: "Digits"
                hint: "Clocks and readouts in the font, or as a dot matrix"
                SegmentedControl {
                    Layout.fillWidth: true
                    current: Typography.digitStyle
                    options: [{ value: "text", label: "Font" }, { value: "dots", label: "Dots" }]
                    onSelected: value => SettingsService.set("appearance.digits", value)
                }
            }
            SettingRow {
                label: "Text size"
                hint: "Scales every text in the shell; the settings window grows with it"
                SegmentedControl {
                    Layout.fillWidth: true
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
        Layout.alignment: Qt.AlignTop
        title: "Animations"
        hint: "How the shell and the windows move"
        // The mode's own, like the window effects on Appearance.
        scope: "appearance.animationMode"

        keywords: "animations full reduced off animation style balanced snappy bouncy smooth preset windows pop in slide grow workspaces slide & fade fade motion animationen stil federnd fenster arbeitsflächen bewegung"
        lazyBody: ColumnLayout {
            SettingRow {
                label: "Animations"
                hint: "Full animates everything. Reduced keeps the fades and drops the movement, including a dragged window following the pointer. Off stops them entirely."
                SegmentedControl {
                    Layout.fillWidth: true
                    current: SettingsService.animationMode
                    // Three, not four. Fast and Normal differed in a duration
                    // factor and nothing else, which is exactly what the slider
                    // below does - the two were a choice between a thing and
                    // itself. Reduced and Off stay because they turn movement off
                    // rather than shortening it, and no pace can say that.
                    options: [
                        { value: "full", label: "Full" },
                        { value: "reduced", label: "Reduced" }, { value: "off", label: "Off" }
                    ]
                    onSelected: value => SettingsService.set("appearance.animationMode", value)
                }
            }
            SettingRow {
                label: "Animation style"
                hint: "Balanced is the shell as tuned. Snappy is stiffer and shorter. Bouncy lets windows, knobs and the notch overshoot a little and settle - a workspace change stays calm unless Workspaces says Bouncy too. Smooth is soft and unhurried. Fades never bounce."
                SegmentedControl {
                    Layout.fillWidth: true
                    enabledState: SettingsService.animationMode !== "off"
                    current: AnimationLogic.preset(SettingsService.animationPreset)
                    options: [{ value: "balanced", label: "Balanced" }, { value: "snappy", label: "Snappy" },
                              { value: "bouncy", label: "Bouncy" }, { value: "smooth", label: "Smooth" }]
                    onSelected: value => SettingsService.set("appearance.animationPreset", value)
                }
            }
            // The style, seen: a knob that runs from one end of its track to the
            // other on the shell's own spring whenever the style or the pace
            // changes, and again on a click.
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
            SettingRow {
                label: "Windows"
                hint: "How a window comes and goes. The animation style above is for the shell's own panels; Bouncy here lets windows overshoot too."
                SegmentedControl {
                    Layout.fillWidth: true
                    enabledState: SettingsService.animationMode === "full"
                    current: AnimationLogic.windowStyle(SettingsService.windowAnimation)
                    options: [{ value: "popin", label: "Pop in" }, { value: "slide", label: "Slide" }, { value: "gnomed", label: "Grow" }, { value: "bouncy", label: "Bouncy" }]
                    onSelected: value => SettingsService.set("appearance.windowAnimation", value)
                }
            }
            SettingRow {
                label: "Workspaces"
                hint: "How a workspace change moves. Bouncy slides on the bouncy spring whatever the style above is. Slide alone is the cheapest on two 4K screens."
                SegmentedControl {
                    Layout.fillWidth: true
                    enabledState: SettingsService.animationMode === "full"
                    current: AnimationLogic.workspaceStyle(SettingsService.workspaceAnimation)
                    options: [{ value: "slide", label: "Slide" }, { value: "slidefade", label: "Slide & fade" }, { value: "fade", label: "Fade" }, { value: "bouncy", label: "Bouncy" }]
                    onSelected: value => SettingsService.set("appearance.workspaceAnimation", value)
                }
            }
        }
    }

    // Appearance lives here since round 20 (fewer pages): panels, corners,
    // animations and the rest of how the shell looks.
    AppearancePage { Layout.fillWidth: true; Layout.columnSpan: root.columns }
}
