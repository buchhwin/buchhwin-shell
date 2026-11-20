import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/launcher/WebSearch.js" as Web
import "../../../services/launcher/ModeOrder.js" as Order
import "../../../services/launcher/Pinned.js" as Pinned

// Settings > Launcher: what the launcher does besides finding apps.
ColumnLayout {
    id: root
    spacing: Metrics.pageGap
    readonly property string engine: SettingsService.value("launcher.searchEngine")
    readonly property string modeOrder: SettingsService.value("launcher.modeOrder")
    readonly property var modeIds: LauncherService.allModes.map(mode => mode.id)
    readonly property string template: SettingsService.value("launcher.searchUrl")

    // Whether the file index holds anything from home is asked each time the
    // page shows (a few ms), so the hint under Files goes once it is fixed.
    PageActivity {
        onOpened: {
            if (SettingsService.value("launcher.fileSearch")) LauncherService.checkFileIndex()
            // Whether qalc is there, for the hint under the conversions.
            if (SettingsService.value("launcher.conversions")) LauncherService.checkQalc()
        }
    }

    // Simple (round 20): a search line over one list. Grid: the arranged
    // blocks, with the categories, the pins and the mode switch.
    SettingsSection {
        Layout.fillWidth: true
        title: "Look"
        SettingRow {
            Layout.fillWidth: true
            label: "Style"
            hint: "Simple is one list under the search; Grid is the arranged blocks."
            SegmentedControl {
                Layout.fillWidth: true
                current: SettingsService.value("desktop.launcherStyle") === "grid" ? "grid" : "simple"
                options: [{ value: "simple", label: "Simple" }, { value: "grid", label: "Grid" }]
                onSelected: value => SettingsService.set("desktop.launcherStyle", value)
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Modes"
        // The categories used to be a switch here. Where they are is a layout
        // question now - in the sidebar, in the column as a row of chips, or
        // nowhere at all - and a switch beside the layout that decides the
        // same thing is two answers to one question, so the hint says where
        // that layout is changed.
        hint: "What the switch beside the search field offers, in this order"

        // Keyed by mode id: Earlier and Later reorder LauncherService.modes,
        // a new list, and a Repeater over it built every row again - the
        // button the keyboard had pressed went with its row. A row moves with
        // its mode now, and the focus with it.
        Repeater {
            model: ScriptModel { values: LauncherService.modes.map(mode => mode.id) }
            ListRow {
                focusOnTab: false
                id: modeRow
                required property string modelData
                readonly property string modeId: modelData
                readonly property var mode: LauncherService.modes.find(entry => entry.id === modelData)
                    || ({ id: modelData, icon: "", label: "", prefix: "" })
                // At an end now, the button that still moves it.
                function focusStep(delta) {
                    const wanted = delta < 0 ? earlierButton : laterButton
                    const button = wanted.enabledState ? wanted : delta < 0 ? laterButton : earlierButton
                    button.forceActiveFocus()
                }
                function step(delta, keepFocus) {
                    SettingsService.set("launcher.modeOrder", Order.move(root.modeOrder, root.modeIds, modeRow.modeId, delta))
                    if (keepFocus) Qt.callLater(() => modeRow.focusStep(delta))
                }
                interactive: false
                Layout.fillWidth: true
                compact: true
                level: 1
                icon: mode.icon
                title: mode.label
                subtitle: mode.prefix.length ? "Type " + mode.prefix + " to reach it"
                    : "No prefix - the mode it opens in"
                // A `ListRow`'s trailing slot is a plain Item, so two children
                // sit on top of each other. Anything with more than one thing
                // in it brings its own row.
                RowLayout {
                    spacing: Metrics.spaceXxs
                    ShellButton {
                        id: earlierButton
                        icon: Icons.raise
                        variant: "ghost"
                        compact: true
                        toolTip: "Earlier in the switch"
                        enabledState: Order.canMove(root.modeOrder, root.modeIds, modeRow.modeId, -1)
                        // A click takes no focus, so the focus says the keyboard pressed it.
                        onClicked: modeRow.step(-1, activeFocus)
                    }
                    ShellButton {
                        id: laterButton
                        icon: Icons.collapse
                        variant: "ghost"
                        compact: true
                        toolTip: "Later in the switch"
                        enabledState: Order.canMove(root.modeOrder, root.modeIds, modeRow.modeId, 1)
                        onClicked: modeRow.step(1, activeFocus)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            Item { Layout.fillWidth: true }
            ShellButton {
                icon: Icons.reset
                text: "Reset order"
                compact: true
                enabledState: root.modeOrder.length > 0
                onClicked: SettingsService.set("launcher.modeOrder", "")
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Pinned apps"
        // The start menu's "Pinned" grid is this list too (LauncherService
        // .pinnedApps): "Pin to Start" there adds here, and an unpin here
        // takes the app off Start as well, so the page says so. In front of
        // the search field they are the one thing on a search surface that
        // does not compete with the results.
        hint: "Shown in front of the search field while nothing is typed"

        SettingToggle {
            Layout.fillWidth: true
            path: "launcher.showPinned"
            label: "Show pinned apps"
            hint: "Right-click an app in the launcher to pin it, or Ctrl+P on the selected one; in the start menu, Pin to Start. At most " + Pinned.LIMIT + "."
        }

        // A step builds the rows anew (every row is made again) and the
        // button pressed goes with its row, so the keyboard lost its place
        // after Earlier or Later. The focus comes back to the same button on
        // the pin's new row, as on Settings > Dock.
        Repeater {
            id: pinRepeater
            model: LauncherService.pinnedApps
            function stepPin(id, index, delta, keepFocus) {
                LauncherService.movePinned(id, delta)
                const target = Math.max(0, Math.min(LauncherService.pinnedApps.length - 1, index + delta))
                if (keepFocus) Qt.callLater(() => {
                    const row = pinRepeater.itemAt(target)
                    if (row) row.focusStep(delta)
                })
            }
            ListRow {
                focusOnTab: false
                id: pinRow
                required property var modelData
                required property int index
                readonly property string id: modelData.id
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
                iconSource: LauncherService.iconSource(modelData.icon)
                title: modelData.name || modelData.id
                RowLayout {
                    spacing: Metrics.spaceXxs
                    ShellButton {
                        id: earlierButton
                        icon: Icons.raise
                        variant: "ghost"
                        compact: true
                        toolTip: "Earlier in the row"
                        enabledState: LauncherService.pinnedApps.length > 1 && LauncherService.pinnedApps[0].id !== pinRow.id
                        // A click takes no focus, so the focus says the keyboard pressed it.
                        onClicked: pinRepeater.stepPin(pinRow.id, pinRow.index, -1, activeFocus)
                    }
                    ShellButton {
                        id: laterButton
                        icon: Icons.collapse
                        variant: "ghost"
                        compact: true
                        toolTip: "Later in the row"
                        enabledState: LauncherService.pinnedApps.length > 1
                            && LauncherService.pinnedApps[LauncherService.pinnedApps.length - 1].id !== pinRow.id
                        onClicked: pinRepeater.stepPin(pinRow.id, pinRow.index, 1, activeFocus)
                    }
                    // Asks first, like the other removes in a list here.
                    ShellButton {
                        icon: Icons.remove
                        variant: "ghost"
                        compact: true
                        toolTip: "Unpin from the launcher and the start menu"
                        confirm: true
                        confirmText: "Unpin?"
                        onClicked: LauncherService.togglePin(pinRow.id)
                    }
                }
            }
        }

        EmptyState {
            Layout.fillWidth: true
            visible: LauncherService.pinnedApps.length === 0
            row: true
            icon: Icons.pin
            title: "Nothing pinned yet"
        }
    }

    // What a typed search finds besides apps and commands, each a few rows
    // after the best app (LauncherService). Off, a source is not asked at all.
    SettingsSection {
        Layout.fillWidth: true
        title: "Search results"
        hint: "Besides apps and commands, a search lists what it finds of these, after the best app"

        keywords: "lists open windows switch workspace vs code visual studio vscode codium folders git recent files conversions conversion convert units currency exchange rates european central bank qalc fenster zuletzt ordner umrechnen umrechnung einheiten währung wechselkurse"
        lazyBody: ColumnLayout {
            // One row of chips (round 23: five switch rows), each its own
            // key. Exchange rates only go with conversions.
            SettingRow {
                Layout.fillWidth: true
                label: "Lists"
                hint: "Open windows: Enter switches to one, on whichever workspace it is. VS Code folders: the ones it opened last and those under ~/git. Recent files: what your applications opened lately; Ctrl+Enter opens the folder of either. Conversions: 10 km to mi, 20 C in F, 100 eur to usd, 255 to hex - with qalc; Enter copies the answer, Ctrl+Enter the number alone. Exchange rates: once a day, before a currency conversion, the European Central Bank's, over the network."
                Flow {
                    Layout.fillWidth: true
                    spacing: Metrics.spaceSm
                    Repeater {
                        model: [{ key: "launcher.windows", label: "Open windows" },
                                { key: "launcher.codeFolders", label: "VS Code folders" },
                                { key: "launcher.recentFiles", label: "Recent files" },
                                { key: "launcher.conversions", label: "Conversions" },
                                { key: "launcher.exchangeRates", label: "Exchange rates" }]
                        ChipButton {
                            // A control row's height, as the Dock page's "Show on"; each chip
                            // is a switch of its own.
                            compact: true
                            toggle: true
                            focusOnTab: true
                            required property var modelData
                            title: modelData.label
                            enabledState: modelData.key !== "launcher.exchangeRates"
                                || SettingsService.value("launcher.conversions") === true
                            active: SettingsService.value(modelData.key) === true
                            onClicked: {
                                const on = !active
                                SettingsService.set(modelData.key, on)
                                if (on && modelData.key === "launcher.conversions") LauncherService.checkQalc()
                            }
                        }
                    }
                }
            }
            // Installing needs root, so the page only says what to run.
            ShellText {
                Layout.fillWidth: true
                visible: SettingsService.value("launcher.conversions") === true && LauncherService.qalcMissing
                text: "Conversions need qalc. " + DistroService.installHint("qalc")
                role: "small"
                color: Colors.warning
                wrapMode: Text.Wrap
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Web search"
        hint: "Type ? followed by what you are looking for. An address you type is offered as “Open” without a prefix."

        keywords: "search with engine duckduckgo google startpage wikipedia custom address url %s example suchmaschine adresse suche"
        lazyBody: ColumnLayout {
            SettingRow {
                Layout.fillWidth: true
                label: "Search with"
                ShellSelect {
                    Layout.fillWidth: true
                    options: Web.engines.map(entry => ({ value: entry.value, label: entry.label }))
                    current: root.engine
                    onSelected: value => SettingsService.set("launcher.searchEngine", value)
                }
            }

            SettingRow {
                Layout.fillWidth: true
                visible: root.engine === "custom"
                label: "Address"
                hint: "Put %s where the search term belongs"
                // Stored on Return or on leaving the field, and Escape never
                // empties the setting (StoredTextField). An address the launcher
                // cannot search with is not stored: it stays in the field as a
                // draft with its error under it, where before it replaced a
                // working one and "?query" quietly offered nothing.
                StoredTextField {
                    id: urlField
                    Layout.fillWidth: true
                    storedText: root.template
                    placeholder: "https://example.org/search?q=%s"
                    error: Web.customError(text).length > 0
                    onCommit: value => {
                        if (!Web.customError(value).length) SettingsService.set("launcher.searchUrl", value)
                    }
                }
            }

            ShellText {
                Layout.fillWidth: true
                visible: root.engine === "custom" && Web.customError(urlField.text).length > 0
                text: Web.customError(urlField.text)
                role: "small"
                color: Colors.danger
                wrapMode: Text.Wrap
            }

            ShellText {
                Layout.fillWidth: true
                visible: Web.searchUrl("example", root.engine, root.template).length > 0
                text: "Example: ?example opens " + Web.searchUrl("example", root.engine, root.template)
                role: "small"
                muted: true
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Files"

        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Search files with /"
            hint: "Uses plocate; results open in the default app"
            ShellToggle {
                checked: SettingsService.value("launcher.fileSearch")
                onToggled: value => {
                    SettingsService.set("launcher.fileSearch", value)
                    if (value) LauncherService.checkFileIndex()
                }
            }
        }

        // Fixing the index needs root, so the page only says what to run.
        ShellText {
            Layout.fillWidth: true
            visible: SettingsService.value("launcher.fileSearch") === true && LauncherService.fileIndexHint.length > 0
            text: LauncherService.fileIndexHint
            role: "small"
            color: Colors.warning
            wrapMode: Text.Wrap
        }
    }
}
