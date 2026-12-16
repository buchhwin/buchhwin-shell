import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/dock/DockLogic.js" as Logic
import "../../../services/settings/DockPageLogic.js" as PageLogic

// Settings > Dock (shell/dock/Dock.qml). Everything here is a setting or the
// dock's layout; the page never asks DockService anything, so an open page
// does not start the dock's service while the dock is off.
ColumnLayout {
    id: page
    spacing: Metrics.pageGap

    readonly property bool enabled: SettingsService.value("dock.enabled") === true
    readonly property string visibility: SettingsService.value("dock.visibility")
    readonly property string position: SettingsService.value("dock.position")
    readonly property string screensStored: SettingsService.value("dock.screens")
    readonly property var screenNames: Quickshell.screens.map(screen => screen.name)
    readonly property var shownOn: Logic.screensFor(screensStored, screenNames)

    // The dock's pins as they are stored, each with the entry it stands for
    // now. Read here rather than from DockService, which this page never
    // starts (see above): the same resolution, desktop ids and the defaults
    // of Settings > Default apps.
    readonly property var pins: LayoutService.dockLayout.pins || []
    readonly property bool pinsNeedDefaults: pins.some(pin => Logic.pinCategory(pin).length > 0)
    function entryFor(pin) {
        if (pin === "@settings") return null
        const id = Logic.pinCategory(pin).length ? Logic.defaultFor(pin, DefaultAppsService.categories) : pin
        const entry = id.length ? DesktopEntries.byId(id) : null
        return entry && !entry.noDisplay ? { name: entry.name, icon: entry.icon } : null
    }
    // DesktopEntries.byId() notifies no binding when the entries are read
    // (the scan after the start, an app installed or removed): the
    // launcher's count of settled scans runs the rows again, or a pin read
    // before the scan said "Not installed" until the layout changed.
    readonly property var pinRows: {
        LauncherService.entriesRevision
        return pins.map(pin => PageLogic.pinRow(pin, page.entryFor(pin), DefaultAppsService.categories.length > 0))
    }
    // A step builds the rows anew (a new array: every row is made again) and
    // the button pressed goes with its row, so a keyboard lost its place
    // after every step. The focus comes back to the same button on the pin's
    // new row, and Space walks the pin on.
    function stepPin(pin, index, delta, keepFocus) {
        const target = PageLogic.stepTarget(index, delta, page.pins.length)
        if (target < 0 || !LayoutService.dockPin(pin, target)) return
        if (keepFocus) Qt.callLater(() => {
            const row = pinRepeater.itemAt(target)
            if (row) row.focusStep(delta)
        })
    }
    PageActivity {
        onOpened: if (page.pinsNeedDefaults && !DefaultAppsService.categories.length && !DefaultAppsService.loading)
            DefaultAppsService.refresh()
    }

    SettingsSection {
        Layout.fillWidth: true
        // Not "Dock" a second time: the page is called that.
        title: "Behavior"
        hint: "Your pinned and running apps at the screen edge"

        SettingRow {
            labelFills: true
            label: "Show the dock"
            hint: ShortcutService.keyHint("SUPER + SHIFT + D", true) + " turns it on as well, and after that shows it and gives it the keyboard."
            ShellToggle {
                checked: page.enabled
                onToggled: value => SettingsService.set("dock.enabled", value)
            }
        }
        SettingRow {
            label: "Visibility"
            hint: "Hide for windows: the dock goes away as soon as a window touches it and comes back at the screen edge or with the key"
            SegmentedControl {
                enabledState: page.enabled
                Layout.fillWidth: true
                accessibleName: "Visibility"
                current: page.visibility
                options: [{ value: "intellihide", label: "Hide for windows" },
                          { value: "always", label: "Always" },
                          { value: "hidden", label: "Edge or key" }]
                onSelected: value => SettingsService.set("dock.visibility", value)
            }
        }
        SettingRow {
            label: "Position"
            SegmentedControl {
                enabledState: page.enabled
                Layout.fillWidth: true
                accessibleName: "Position"
                current: page.position
                options: [{ value: "bottom", label: "Bottom" }, { value: "left", label: "Left" }, { value: "right", label: "Right" }]
                onSelected: value => SettingsService.set("dock.position", value)
            }
        }
        SettingRow {
            label: "Icon size"
            SegmentedControl {
                enabledState: page.enabled
                Layout.fillWidth: true
                accessibleName: "Icon size"
                // A segmented control speaks strings: the sizes go in and
                // come out as text.
                current: String(SettingsService.value("dock.iconSize"))
                options: Logic.ICON_SIZES.map(size => ({ value: String(size), label: size + " px" }))
                onSelected: value => SettingsService.set("dock.iconSize", Number(value))
            }
        }
        SettingRow {
            label: "Shape"
            hint: "Floating: a panel at a distance from the edge. On the edge: on the screen's edge itself, shaped like the notch - black, rounded into the edge, with its shadow. With the bar on the same edge the dock floats beyond it."
            SegmentedControl {
                enabledState: page.enabled
                Layout.fillWidth: true
                accessibleName: "Shape"
                current: SettingsService.value("dock.shape")
                options: [{ value: "floating", label: "Floating" }, { value: "attached", label: "On the edge" }]
                onSelected: value => SettingsService.set("dock.shape", value)
            }
        }
        SettingRow {
            visible: Quickshell.screens.length > 1
            label: "Show on"
            hint: "Which displays have a dock. With all of them ticked a new display gets one too. The last one cannot be unticked: switch the dock off instead."
            scope: "dock.screens"
            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                Repeater {
                    model: Quickshell.screens
                    ChipButton {
                        required property var modelData
                        compact: true
                        focusOnTab: true
                        enabledState: page.enabled
                        title: modelData.name
                        active: page.shownOn.indexOf(modelData.name) >= 0
                        onClicked: {
                            const next = Logic.toggleScreen(page.screensStored, modelData.name, page.screenNames)
                            if (next !== null) SettingsService.set("dock.screens", next)
                        }
                    }
                }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Apps"
        hint: "Right-click an app on the dock to pin or unpin it; drag a pin to move it, a running app among the pins to pin it"

        SettingToggle {
            path: "dock.showRunning"
            enabledState: page.enabled
            label: "Running apps"
            hint: "Apps with a window that are not pinned, after a line"
        }
        // With docks on more than one screen: every screen's running apps on
        // each, or each dock its own screen's.
        SettingRow {
            visible: Quickshell.screens.length > 1 && SettingsService.value("dock.showRunning") !== false
            label: "Running apps of"
            hint: "Every dock lists the running apps of all screens, or each lists only those with a window on its own screen"
            SegmentedControl {
                enabledState: page.enabled
                Layout.fillWidth: true
                accessibleName: "Running apps of"
                current: SettingsService.value("dock.runningOn") === "screen" ? "screen" : "all"
                options: [{ value: "all", label: "Every screen" }, { value: "screen", label: "Its own screen" }]
                onSelected: value => SettingsService.set("dock.runningOn", value)
            }
        }
        SettingToggle {
            path: "dock.previews"
            enabledState: page.enabled
            label: "Window previews"
            hint: "The pointer resting on a running app shows its windows instead of its name"
        }
        SettingRow {
            label: "Pinned apps"
            hint: "At most " + LayoutService.dockPinLimit + ". Files, terminal and browser follow Default apps; an app no longer installed keeps its place until it is unpinned here."
            ShellText {
                Layout.fillWidth: true
                text: page.pins.length + " of " + LayoutService.dockPinLimit + " pinned"
                role: "small"
                muted: true
            }
            // A page of this panel, so the forward glyph, as for the other
            // jumps inside Settings, after the words where it reads as going
            // on; leavesPanel is for what opens Settings from somewhere else.
            ShellButton {
                trailingIcon: Icons.forward; text: "Default apps"; variant: "ghost"; compact: true
                onClicked: PanelService.open("settings", { page: "installed", section: "Default apps" })
            }
        }

        // The pins in their order on the dock, as the launcher's are listed
        // on its page: moved by keyboard, and taken off - a pin whose app
        // was uninstalled draws nothing on the dock, so this is the only
        // place it can be seen and removed.
        Repeater {
            id: pinRepeater
            model: page.pinRows
            ListRow {
                focusOnTab: false
                id: pinRow
                required property var modelData
                required property int index
                // At an end now, the button that still moves it.
                function focusStep(delta) {
                    const wanted = delta < 0 ? earlierButton : laterButton
                    const other = delta < 0 ? laterButton : earlierButton
                    const button = wanted.enabledState ? wanted : other
                    button.forceActiveFocus()
                }
                interactive: false
                Layout.fillWidth: true
                compact: true
                level: 1
                iconSource: modelData.icon.length ? LauncherService.iconSource(modelData.icon) : ""
                icon: modelData.settings ? Icons.settingsApp : modelData.missing ? Icons.warning : Icons.apps
                title: modelData.name
                subtitle: modelData.subtitle
                RowLayout {
                    spacing: Metrics.spaceXxs
                    ShellButton {
                        id: earlierButton
                        icon: Icons.raise
                        variant: "ghost"
                        compact: true
                        toolTip: "Earlier on the dock"
                        enabledState: !LayoutService.readOnly && PageLogic.stepTarget(pinRow.index, -1, page.pins.length) >= 0
                        // A click takes no focus, so the focus says the keyboard pressed it.
                        onClicked: page.stepPin(pinRow.modelData.pin, pinRow.index, -1, activeFocus)
                    }
                    ShellButton {
                        id: laterButton
                        icon: Icons.collapse
                        variant: "ghost"
                        compact: true
                        toolTip: "Later on the dock"
                        enabledState: !LayoutService.readOnly && PageLogic.stepTarget(pinRow.index, 1, page.pins.length) >= 0
                        onClicked: page.stepPin(pinRow.modelData.pin, pinRow.index, 1, activeFocus)
                    }
                    // Asks first, like the launcher's pins on its page.
                    ShellButton {
                        icon: Icons.remove
                        variant: "ghost"
                        compact: true
                        toolTip: "Unpin from the dock"
                        enabledState: !LayoutService.readOnly
                        confirm: true
                        confirmText: "Unpin?"
                        onClicked: LayoutService.dockUnpin(pinRow.modelData.pin)
                    }
                }
            }
        }

        EmptyState {
            Layout.fillWidth: true
            visible: page.pins.length === 0
            row: true
            icon: Icons.pin
            title: "Nothing pinned to the dock"
        }
    }

    // Two sections that were only a hint (Minimize, Keyboard) went in round
    // 23: Super+H / Super+Shift+H and Super+Shift+D are on the shortcut sheet.
    SettingsSection {
        Layout.fillWidth: true
        title: "Transparency"
        hint: "The panels' transparency, or one of the dock's own"

        SettingRow {
            id: transparencyRow
            readonly property bool own: PanelStyleService.hasOwnOpacity("dock")
            label: "Transparency"
            hint: own ? "Its own value; reset follows the panels again" : "The panels' (Settings > Theme)"
            ShellSlider {
                slim: true
                Layout.fillWidth: true
                // To nothing at all: the apps on the wallpaper.
                from: PanelStyleService.minOpacityFor("dock"); to: 1
                value: PanelStyleService.opacity("dock")
                onMoved: value => PanelStyleService.setPreview("dock", value)
                onReleased: value => PanelStyleService.setOwnOpacity("dock", value)
            }
            ShellText {
                Layout.minimumWidth: Metrics.iconXl
                text: Math.round((1 - PanelStyleService.opacity("dock")) * 100) + "%"  // digits: font - beside its own level
                role: "small"
            }
            ShellButton {
                icon: Icons.reset; variant: "ghost"; compact: true
                toolTip: "Follow the panels"
                enabledState: transparencyRow.own
                onClicked: PanelStyleService.useDefaultOpacity("dock")
            }
        }
    }
}
