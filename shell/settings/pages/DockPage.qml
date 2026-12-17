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
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Apps"
        hint: "Right-click an app on the dock to pin or unpin it; drag a pin to move it, a running app among the pins to pin it"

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
}
