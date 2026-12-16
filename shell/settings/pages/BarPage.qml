import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/dock/DockLogic.js" as DockLogic
import "../../../services/notch/NotchLogic.js" as NotchLogic

// The notch and the workspaces (round 26: the desktop mode and the pill bar
// went - the notch is the one surface at the top, SUPER+R grows it into a
// bar). Changes apply live. The page keeps its id "bar", so links to it
// still land here.
ColumnLayout {
    id: page
    spacing: Metrics.pageGap

    SettingsSection {
        Layout.fillWidth: true
        title: "Notch"
        // Which of the notch's displays wins is said once, for the three
        // switches below that put something in it: the newer one, because a
        // key you just pressed must show what it did.
        hint: "How the notch shows and opens."
            + "\n\nWhile the notch is open, what would show in it appears below it. When two ask at once the newer one wins."

        // The shape (until round 26 under the notch presets, each of which
        // brought one).
        SettingRow {
            Layout.fillWidth: true
            label: "Shape"
            hint: "A pill is the same notch, let go of the top edge - everything it carries and everything it does stays the same"
            SegmentedControl {
                Layout.fillWidth: true
                current: SettingsService.value("notch.shape")
                options: [{ value: "notch", label: "Notch" }, { value: "pill", label: "Pill" }]
                onSelected: value => SettingsService.set("notch.shape", value)
            }
        }
        // notch.screens: every screen by default.
        SettingRow {
            id: notchScreens
            visible: Quickshell.screens.length > 1
            readonly property string stored: SettingsService.value("notch.screens")
            readonly property var names: Quickshell.screens.map(screen => screen.name)
            readonly property var shownOn: DockLogic.screensFor(stored, names)
            label: "Show on"
            hint: "Which displays have a notch. With all of them ticked a new display gets one too. The last one cannot be unticked."
            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                Repeater {
                    model: Quickshell.screens
                    ChipButton {
                        required property var modelData
                        compact: true
                        focusOnTab: true
                        title: modelData.name
                        active: notchScreens.shownOn.indexOf(modelData.name) >= 0
                        onClicked: {
                            const next = DockLogic.toggleScreen(notchScreens.stored, modelData.name, notchScreens.names)
                            if (next !== null) SettingsService.set("notch.screens", next)
                        }
                    }
                }
            }
        }
        NotchHoverRows { Layout.fillWidth: true }
        // The open notch's pages (round 26, NotchLogic.PAGES): on or off,
        // nothing to arrange. Start cannot go - it is where every open begins.
        SettingRow {
            id: notchPages
            Layout.fillWidth: true
            label: "Pages"
            hint: "The open notch turns its pages with the wheel or two fingers. Start is always there; a page with nothing to show (no player, no forecast) is left out."
            readonly property var names: ({ start: "Start", media: "Media", weather: "Weather", calendar: "Calendar",
                                            timer: "Timer", notes: "Notes", system: "System" })
            // A Flow: the seven do not fit beside the label, and a row of
            // them pushed the page wider than its window.
            Flow {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                Repeater {
                    model: NotchLogic.PAGES
                    ChipButton {
                        required property string modelData
                        compact: true
                        focusOnTab: true
                        toggle: true
                        title: notchPages.names[modelData] || modelData
                        active: modelData === "start" || NotchService.hiddenPages.indexOf(modelData) < 0
                        enabledState: modelData !== "start"
                        onClicked: NotchService.setPageShown(modelData, !active)
                    }
                }
            }
        }
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            // Moot for a notch that hides: it reserves nothing either way.
            visible: !NotchService.autoHide
            label: "Reserve space for windows"
            hint: "Windows start below the notch instead of behind it"
            ShellToggle { checked: SettingsService.value("notch.reserve"); onToggled: value => SettingsService.set("notch.reserve", value) }
        }
        SettingRow {
            label: "In fullscreen"
            SegmentedControl {
                Layout.fillWidth: true
                current: SettingsService.value("notch.fullscreen")
                options: [{ value: "hide", label: "Hide" }, { value: "show", label: "Always show" }]
                onSelected: value => SettingsService.set("notch.fullscreen", value)
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Workspaces"
        hint: "Which workspaces the workspace pill, the widget and the window overview show."

        keywords: "each monitor its own keep empty workspaces open close show open no gaps fixed number count style numbers dots pills dot for the active one bars pips overview arbeitsflächen offen halten schließen anzahl stil"
        lazyBody: ColumnLayout {
            SettingRow {
                Layout.fillWidth: true
                labelFills: true
                label: "Each monitor its own"
                // Hyprland keeps one set of workspaces and gives each a monitor,
                // so Super+3 means "go to whichever screen holds 3". With this on
                // the monitors get blocks of ten ids, and the first keeps 1 to
                // 10, which is why a single screen sees no change at all.
                hint: "Every monitor has its own 1 to 9: " + ShortcutService.keyHint("SUPER + 3", true)
                    + " switches the screen your pointer is on, and the focus never jumps to another one. With one screen nothing changes."
                ShellToggle {
                    checked: SettingsService.value("workspaces.perMonitor") === true
                    onToggled: value => SettingsService.set("workspaces.perMonitor", value)
                }
            }
            SettingToggle {
                Layout.fillWidth: true
                path: "workspaces.keepEmpty"
                label: "Keep empty workspaces open"
                hint: "Hyprland closes a workspace the moment it is empty and you switch away. With this on, every workspace you open stays until you close it with \u00D7 on its card in the overview (" + ShortcutService.keyHint("SUPER + W", true) + "); a workspace with windows hands them to its neighbour first, nothing is closed."
            }
            SettingRow {
                label: "Show"
                // "Open" is what Hyprland keeps: a workspace goes once it is empty
                // and left, unless "Keep empty workspaces open" above holds it.
                hint: "Open: the workspaces that exist. No gaps: the empty ones between them too, so emptying 2 between 1 and 3 does not renumber the row. Fixed number: always 1 to N, the empty ones dimmed and busy ones above N as well."
                SegmentedControl {
                    Layout.fillWidth: true
                    current: SettingsService.value("workspaces.mode")
                    options: [{ value: "open", label: "Open" }, { value: "gapless", label: "No gaps" },
                              { value: "fixed", label: "Fixed number" }]
                    onSelected: value => SettingsService.set("workspaces.mode", value)
                }
            }
            SettingRow {
                label: "Style"
                hint: "Numbers: each pip shows its number. Dots: plain pips, yours filled. Pills: narrow capsules, yours wider. Dot for the active one: a dot where you are, numbers everywhere else. Bars: short bars, yours a glowing capsule. A workspace you have named keeps its name in every style."
                SegmentedControl {
                    Layout.fillWidth: true
                    current: SettingsService.value("workspaces.style")
                    options: [{ value: "numbers", label: "Numbers" }, { value: "dots", label: "Dots" }, { value: "pills", label: "Pills" },
                              { value: "activeDot", label: "Dot for the active one" }, { value: "bars", label: "Bars" }]
                    onSelected: value => SettingsService.set("workspaces.style", value)
                }
            }
            SettingRow {
                visible: SettingsService.value("workspaces.mode") === "fixed"
                label: "Number"
                // A key or wheel step is smaller than one slot, so it moves at
                // least one (IntegerSlider).
                IntegerSlider {
                    id: countSlider
                    Layout.fillWidth: true
                    from: 1; to: 10
                    value: SettingsService.value("workspaces.count")
                    onPicked: value => SettingsService.set("workspaces.count", value)
                }
                ShellText {
                    text: String(Math.round(countSlider.pressed ? countSlider.liveValue : countSlider.value))
                    role: "small"; muted: true
                    Layout.minimumWidth: Metrics.iconXl
                }
            }
        }
    }
}
