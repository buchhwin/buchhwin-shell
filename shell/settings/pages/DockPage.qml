import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/dock/DockLogic.js" as Logic
import "../../../services/settings/DockPageLogic.js" as PageLogic

// Never asks DockService anything, so an open page does not start the dock.
ColumnLayout {
    id: page
    spacing: Metrics.settingsGroupGap

    readonly property bool dockEnabled: SettingsService.value("dock.enabled") === true
    readonly property string visibility: SettingsService.value("dock.visibility")

    // The same resolution as DockService, which this page never starts.
    readonly property var pins: LayoutService.dockLayout.pins || []
    readonly property bool pinsNeedDefaults: pins.some(pin => Logic.pinCategory(pin).length > 0)
    function entryFor(pin) {
        if (pin === "@settings") return null
        const id = Logic.pinCategory(pin).length ? Logic.defaultFor(pin, DefaultAppsService.categories) : pin
        const entry = id.length ? DesktopEntries.byId(id) : null
        return entry && !entry.noDisplay ? { name: entry.name, icon: entry.icon } : null
    }
    // byId() notifies nothing when the entries are read; the scan count does.
    readonly property var pinRows: {
        LauncherService.entriesRevision
        return pins.map(pin => PageLogic.pinRow(pin, page.entryFor(pin), DefaultAppsService.categories.length > 0))
    }
    // A step rebuilds the rows; the focus goes to the same button on the new row.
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

        SettingRow {
            label: "Show the dock"
            description: ShortcutService.keyHint("SUPER + SHIFT + D", true) + " shows it and gives it the keyboard"
            ShellToggle {
                checked: page.dockEnabled
                onToggled: value => SettingsService.set("dock.enabled", value)
            }
        }
        SettingRow {
            label: "Visibility"
            ShellSelect {
                enabledState: page.dockEnabled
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
        description: page.pins.length + " of " + LayoutService.dockPinLimit
        hint: "Right-click an app on the dock to pin it; drag a pin to move it."
        actions: ShellButton {
            trailingIcon: Icons.forward; text: "Default apps"; variant: "ghost"; compact: true
            onClicked: PanelService.open("settings", { page: "installed", section: "Default apps" })
        }

        // The only place a pin of an uninstalled app can be seen and removed.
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
                Layout.leftMargin: -Metrics.settingsCardPadX
                Layout.rightMargin: -Metrics.settingsCardPadX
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
