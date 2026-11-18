import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/appearance/AnimationLogic.js" as AnimationLogic
import "../../../services/settings/SwatchLogic.js" as Swatch
import "../../../services/appearance/LookTemplateLogic.js" as LookTemplate
import "../../../services/LayoutLogic.js" as LayoutLogic
import "../../../services/profile/ProfileLogic.js" as Profile

// Settings > Theme: the look (theme/Looks.js - the shell's whole character,
// a setting of the profile), then what works inside any look: dark or
// light, the accent, the fonts and the motion. These lived on Appearance,
// which keeps the panels, Night Light, the window effects and the cursor.
GridLayout {
    id: root
    columns: width >= Metrics.wideWidth - Metrics.settingsSidebarWidth ? 2 : 1
    columnSpacing: Metrics.pageGap
    rowSpacing: Metrics.pageGap

    // The choices, and the accent in use after them when it is none of them
    // (Colors.accentSwatches), so there is always a chosen swatch. A look that
    // makes the ink its accent offers the choices alone: its white is no swatch.
    readonly property var accents: Colors.accentSwatches
    // The installed icon themes, as KDE's settings find them (icon-themes.py),
    // read when the page opens; "Like KDE" first.
    property var iconThemes: []
    readonly property var iconOptions: [{ value: "", label: "Like KDE" }].concat(iconThemes)
    function iconLabel(name) {
        const entry = iconThemes.find(theme => theme.value === name)
        return entry ? entry.label : name
    }
    PageActivity {
        onOpened: if (!iconProc.running) iconProc.running = true
    }
    Process {
        id: iconProc
        command: [Paths.script("icon-themes.py")]
        stdout: StdioCollector {
            onStreamFinished: { try { root.iconThemes = JSON.parse(text) } catch (error) { root.iconThemes = [] } }
        }
    }
    readonly property var fontFamilies: {
        const seen = {}
        return Qt.fontFamilies().filter(name => !name.startsWith(".") && !seen[name] && (seen[name] = true))
            .map(name => ({ value: name, label: name }))
    }

    // One look, as a card with a sketch of itself in its own colours: a panel
    // under a notch pill with the time in the look's digits, two lines of
    // text and a control in the accent. Choosing it is one setting.
    component LookCard: ShellCard {
        id: card
        required property string lookId
        readonly property var look: Colors.lookPreview(lookId)
        readonly property bool chosen: Colors.look === lookId
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        interactive: true
        highlighted: chosen
        hovered: cardMouse.containsMouse
        pressed: cardMouse.pressed && cardMouse.containsMouse
        implicitHeight: cardBody.implicitHeight + Metrics.spaceSm * 2
        activeFocusOnTab: true
        Keys.onReturnPressed: choose()
        Keys.onSpacePressed: choose()
        Accessible.role: Accessible.RadioButton
        Accessible.name: look.title
        Accessible.checkable: true
        Accessible.checked: chosen
        Accessible.onPressAction: choose()
        // A look is a template (round 20): its palette and, once, its
        // starting values - digits, small caps, the accent, status colours,
        // corners - as ordinary settings, free to change afterwards.
        function choose() { SettingsService.setAll(LookTemplate.settingsFor(lookId)) }
        FocusRing { active: card.activeFocus; controlRadius: card.radius }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.choose()
        }

        ColumnLayout {
            id: cardBody
            anchors.fill: parent
            anchors.margins: Metrics.spaceSm
            spacing: Metrics.spaceSm

            Rectangle {
                id: sketch
                Layout.fillWidth: true
                implicitHeight: Metrics.lookPreviewHeight
                radius: Math.round(Metrics.radiusMd / Metrics.cornerScale * card.look.radiusScale)
                color: card.look.panel
                border.width: Metrics.borderWidth
                border.color: Colors.border

                // The notch pill, black in every look, with the time.
                Rectangle {
                    id: pill
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Metrics.spaceSm
                    width: Math.max(clockText.implicitWidth, clockDots.implicitWidth) + Metrics.spaceLg * 2
                    height: Metrics.lookPreviewNotch
                    radius: height / 2
                    color: Colors.notch
                    // A hairline, so the pill shows on a black panel too.
                    border.width: Metrics.borderWidth
                    border.color: Colors.notchFieldBorder
                    ShellText {
                        id: clockText
                        anchors.centerIn: parent
                        visible: card.look.digits !== "dots"
                        text: "12:34"
                        role: "caption"
                        color: card.look.notchText
                    }
                    DotDigits {
                        id: clockDots
                        anchors.centerIn: parent
                        visible: card.look.digits === "dots"
                        text: "12:34"
                        size: Metrics.lookPreviewClock
                        color: card.look.notchText
                    }
                }
                Column {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.margins: Metrics.spaceMd
                    spacing: Metrics.spaceXs
                    Rectangle { width: sketch.width * 0.45; height: Metrics.lookPreviewLine; radius: height / 2; color: card.look.text }
                    Rectangle { width: sketch.width * 0.3; height: Metrics.lookPreviewLine; radius: height / 2; color: card.look.muted }
                }
                // A switch that is on, in the look's accent.
                Rectangle {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: Metrics.spaceMd
                    width: Metrics.lookPreviewNotch * 2
                    height: Metrics.lookPreviewNotch
                    radius: height / 2
                    color: card.look.accent
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.rightMargin: Metrics.spaceXxs
                        width: parent.height - Metrics.spaceXxs * 2
                        height: width
                        radius: width / 2
                        color: card.look.panel
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.spaceXs
                ShellText { Layout.fillWidth: true; text: card.look.title; elide: Text.ElideRight }
                ShellIcon { visible: card.chosen; glyph: Icons.check; size: Metrics.iconSm; color: Colors.accentForeground }
            }
        }
    }

    // Settings opens here: the profiles first, as big cards in their own
    // look (round 20) - choosing one is choosing the whole desktop, before
    // any list of options.
    function profileLook(name) {
        if (name === LayoutService.activeProfile) return Colors.look
        const state = LayoutLogic.stateOf(LayoutService.config, name)
        const appearance = state && state.settings && state.settings.appearance
        return appearance && appearance.look ? appearance.look : "default"
    }
    SettingsSection {
        Layout.fillWidth: true
        Layout.columnSpan: root.columns
        Layout.alignment: Qt.AlignTop
        title: "Profile"
        hint: "The whole desktop at once; each keeps its own settings"
        Flow {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            Repeater {
                model: LayoutService.profileNames
                ShellCard {
                    id: profileCard
                    required property string modelData
                    readonly property var look: Colors.lookPreview(root.profileLook(modelData))
                    readonly property bool chosen: LayoutService.activeProfile === modelData
                    level: 2
                    interactive: true
                    highlighted: chosen
                    hovered: profileMouse.containsMouse
                    pressed: profileMouse.pressed && profileMouse.containsMouse
                    implicitWidth: Metrics.profileCardWidth
                    implicitHeight: profileColumn.implicitHeight + Metrics.spaceMd * 2
                    Accessible.role: Accessible.Button
                    Accessible.name: LayoutService.profileLabelOf(modelData)
                    ColumnLayout {
                        id: profileColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Metrics.spaceMd
                        spacing: Metrics.spaceSm
                        // The profile's look: its panel with its ink and accent.
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Metrics.lookPreviewHeight / 2
                            radius: Metrics.radiusMd
                            color: profileCard.look.panel
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: Metrics.spaceSm
                                spacing: Metrics.spaceSm
                                ShellIcon { glyph: Profile.profileIcon(); size: Metrics.iconMd; color: profileCard.look.text }
                                Item { Layout.fillWidth: true }
                                Rectangle {
                                    implicitWidth: Metrics.iconSm; implicitHeight: Metrics.iconSm
                                    radius: width / 2
                                    color: profileCard.look.accent
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            ShellText { Layout.fillWidth: true; text: LayoutService.profileLabelOf(profileCard.modelData); role: "bodyLarge"; elide: Text.ElideRight }
                            ShellIcon { visible: profileCard.chosen; glyph: Icons.check; size: Metrics.iconSm; color: Colors.accentForeground }
                        }
                        ShellText {
                            Layout.fillWidth: true
                            text: LayoutService.desktopSummary(profileCard.modelData)
                            role: "small"; muted: true; elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        id: profileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: LayoutService.setActiveProfile(profileCard.modelData)
                    }
                }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        Layout.columnSpan: root.columns
        Layout.alignment: Qt.AlignTop
        title: "Look"
        hint: "A starting point: the colors, and once the digits, accent, status colors and corners below. Change any of them after."

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            Repeater {
                model: Colors.looks
                LookCard { required property string modelData; lookId: modelData }
            }
        }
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
        // scripts/start-shell.sh picks it by the panels' brightness: after a
        // switch some app icons keep the old theme's ink (light grey on
        // light cards) until a restart (SessionService.iconThemeStale).
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            visible: SessionService.iconThemeStale
            label: "App icons need a restart"
            hint: "Some app icons keep the previous theme's color until the shell restarts."
            ShellButton {
                compact: true
                text: "Restart shell"
                onClicked: { PanelService.close(); SessionService.restartShell() }
            }
        }

        // Opt-in: switches the colour scheme shared with Plasma (AppThemeService).
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Apps follow theme"
            hint: "Also switches KDE and GTK apps. This changes the color scheme shared with Plasma."
            ShellToggle {
                checked: AppThemeService.enabled
                onToggled: value => SettingsService.set("appearance.appsFollowTheme", value)
            }
        }
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Use the shell accent in apps"
            hint: "KDE apps such as Dolphin use the accent for folder icons and selections"
            ShellToggle {
                checked: AppThemeService.accentEnabled
                onToggled: value => SettingsService.set("appearance.appsAccent", value)
            }
        }
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            visible: AppThemeService.anyEnabled
            label: "Restore Plasma colors at logout"
            hint: "Plasma gets its previous colors back when you log out of this session, or at its next login after a crash"
            ShellToggle {
                checked: AppThemeService.restoreOnLogout
                onToggled: value => SettingsService.set("appearance.appsRestoreOnLogout", value)
            }
        }
        ShellText {
            Layout.fillWidth: true
            visible: AppThemeService.statusText.length > 0
            text: AppThemeService.statusText
            role: "caption"
            color: AppThemeService.statusIsError ? Colors.danger : Colors.mutedText
            wrapMode: Text.Wrap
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
            // light ones (Nothing's starting value, any look's choice).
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
        // What a good state wears (moved here from Power): a battery
        // charging, a tunnel up. The bad states keep red and amber.
        SettingRow {
            label: "Status colors"
            hint: "Charging and a connected VPN in green or in the accent; a low battery stays red"
            SegmentedControl {
                Layout.fillWidth: true
                current: SettingsService.value("appearance.statusColors")
                options: [{ value: "status", label: "Green" }, { value: "accent", label: "Accent" }]
                onSelected: value => SettingsService.set("appearance.statusColors", value)
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        title: "Font"
        hint: "Interface font and monospace font of the shell"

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
            label: "Small headings"
            hint: "The small capitals over sections, in the interface or the monospace font"
            SegmentedControl {
                Layout.fillWidth: true
                current: Typography.captionMono ? "mono" : "interface"
                options: [{ value: "interface", label: "Interface" }, { value: "mono", label: "Monospace" }]
                onSelected: value => SettingsService.set("appearance.labelFont", value)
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

    SettingsSection {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        title: "Animations"
        hint: "How the shell and the windows move"
        // The mode's own, like the window effects on Appearance.
        scope: "appearance.animationMode"

        // The lighter effects on battery (Settings > Power) run Full motion
        // as Reduced while their power source applies; the choice here stays.
        ShellText {
            Layout.fillWidth: true
            visible: SettingsService.lightEffects === true
            text: "Lighter effects are on (Settings > Power): Full motion runs as Reduced"
            role: "small"; muted: true
            wrapMode: Text.Wrap
        }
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
                function onAnimationSpeedChanged() { motionSample.play() }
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
        SettingRow {
            label: "Animation speed"
            hint: "How fast the motion runs, on the desktop and in the shell alike - the springs included, which play the same curve faster or slower"
            // The mode above chooses the character of the motion, this chooses
            // its pace - and it drives the compositor's own animations too, so
            // a window and the panel over it move at one rhythm. Off has
            // nothing to pace.
            ShellSlider {
                compact: true
                Layout.fillWidth: true
                enabledState: SettingsService.animationMode !== "off"
                from: AnimationLogic.SPEED_MIN; to: AnimationLogic.SPEED_MAX
                value: SettingsService.animationSpeed
                // Snapped to twentieths: the difference between 1.00 and 1.03
                // is not a difference anyone can see, and a stored 1.0374 only
                // makes the file harder to read.
                onReleased: value => SettingsService.set("appearance.animationSpeed",
                    Math.round(value * 20) / 20)
            }
            // As wide as its longest reading, with even digits: "1.00x ·
            // normal" is more than twice the 36 px the other values here get,
            // and the slider changed length with every step.
            ShellText {
                id: paceLabel
                readonly property real pace: SettingsService.animationSpeed
                text: pace.toFixed(2) + "x · " + (pace < 0.9 ? "slow" : pace > 1.1 ? "fast" : "normal")
                role: "small"; muted: true
                font.features: { "tnum": 1 }
                horizontalAlignment: Text.AlignRight
                Layout.minimumWidth: Math.max(Metrics.iconXl, Math.ceil(paceWidest.advanceWidth))
                TextMetrics { id: paceWidest; font: paceLabel.font; text: "0.00x · normal" }
            }
        }
    }

    // Appearance lives here since round 20 (fewer pages): panels, corners,
    // animations and the rest of how the shell looks.
    AppearancePage { Layout.fillWidth: true; Layout.columnSpan: root.columns }
}
