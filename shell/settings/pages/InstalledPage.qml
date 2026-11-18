import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/installed/InstalledLogic.js" as Logic

// Settings > Installed: every program with a launcher entry, where it came
// from (pacman, the AUR, Flatpak, a browser's web app) and a way to remove
// it (services/InstalledService.qml). The list is read when the page opens;
// the filter and the console switch are the page's own and start afresh.
ColumnLayout {
    id: page
    spacing: Metrics.pageGap

    property string query: ""
    // The filter from outside (Settings opened by an app menu's Uninstall …):
    // in the field, where it can be seen and cleared.
    function filterBy(text) { filterField.text = String(text || "") }
    // Packages installed by name that have no launcher entry (htop, a
    // compiler, a font), off by default: they are three times the list.
    property bool showConsole: false

    PageActivity { onOpened: InstalledService.refresh(false) }

    readonly property string tool: InstalledService.tool
    // The list the header counts, and the rows the filter leaves of it.
    // Keyed by the apps' ids, strings, so a new list keeps the rows that
    // stay (pitfall 76) - an armed Uninstall survives the refresh behind it.
    readonly property var shownApps: Logic.filterApps(InstalledService.apps, "", showConsole, tool)
    readonly property var visibleIds: Logic.filterApps(shownApps, query, true, tool).map(app => app.id)
    // The first rows only, until asked for all or searched (round 21): a row
    // per installed program, each with its icon, was hundreds of rows built
    // at once and kept while the page was.
    property bool showAll: false
    readonly property int firstRows: 40
    readonly property var listedIds: showAll || query.length ? visibleIds : visibleIds.slice(0, firstRows)

    SettingsSection {
        Layout.fillWidth: true
        title: "Installed programs"
        hint: "Every program with a launcher entry, and where it came from"

        ShellText {
            Layout.fillWidth: true
            text: InstalledService.loading && !InstalledService.apps.length ? "Reading the installed programs …"
                : Logic.summary(page.shownApps, page.tool)
            role: "small"
            muted: true
            wrapMode: Text.Wrap
        }
        ShellText {
            Layout.fillWidth: true
            visible: InstalledService.message.length > 0
            text: InstalledService.message
            role: "caption"
            color: InstalledService.messageError ? Colors.warning : Colors.mutedText
            wrapMode: Text.Wrap
        }
        ShellTextField {
            id: filterField
            // A search, not a draft (round 22): a typed filter kept the page,
            // its rows and icons, for half an hour after Settings closed
            // instead of a minute (SettingsFieldLogic.holdsDraft).
            property bool scratch: true
            Layout.fillWidth: true
            icon: Icons.search
            placeholder: "Filter by name, package or source …"
            busy: InstalledService.loading && InstalledService.apps.length > 0
            onTextChanged: page.query = text
        }
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Also console programs"
            hint: "Packages installed by name that have no launcher entry: tools for the terminal, fonts, drivers"
            ShellToggle {
                checked: page.showConsole
                enabledState: InstalledService.tools.pacman === true
                onToggled: value => page.showConsole = value
            }
        }

        EmptyState {
            Layout.fillWidth: true
            visible: InstalledService.loading && !InstalledService.apps.length
            row: true
            icon: Icons.busy
            title: "Loading …"
        }
        EmptyState {
            Layout.fillWidth: true
            visible: InstalledService.known && !InstalledService.loading && !InstalledService.apps.length
            row: true
            icon: Icons.apps
            title: "No programs found"
            description: "No launcher entry on this system says it is a program"
        }
        EmptyState {
            Layout.fillWidth: true
            visible: InstalledService.apps.length > 0 && !page.visibleIds.length
            row: true
            icon: Icons.search
            title: "No program matches"
        }

        Repeater {
            model: ScriptModel { values: page.listedIds }
            ListRow {
                id: row
                required property string modelData
                readonly property var app: InstalledService.app(modelData) || ({ name: modelData, source: "other", console: false })
                // The launcher's entry, for the icon and Open; a console
                // program has none.
                readonly property var entry: app.console ? null : DesktopEntries.byId(modelData)
                Layout.fillWidth: true
                interactive: false
                iconSource: entry ? LauncherService.iconSource(entry.icon) : app.icon ? LauncherService.iconSource(app.icon) : ""
                icon: iconSource.length ? "" : app.console ? "󰆍" : Icons.apps
                title: app.name || modelData
                // An armed Uninstall says what else needs the package, where
                // the source was: pacman will refuse while something does.
                subtitle: removeButton.armed && Logic.requiredByText(app).length ? Logic.requiredByText(app)
                    : Logic.subtitle(app, page.tool)
                Row {
                    spacing: Metrics.spaceSm
                    ShellButton {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.entry !== null
                        text: "Open"
                        compact: true
                        variant: "ghost"
                        onClicked: {
                            LauncherService.launchApp(row.entry)
                            PanelService.close("settings")
                        }
                    }
                    ShellButton {
                        id: removeButton
                        anchors.verticalCenter: parent.verticalCenter
                        icon: Icons.remove
                        text: InstalledService.removing === row.modelData ? "Removing …" : "Uninstall"
                        compact: true
                        variant: "ghost"
                        confirm: true
                        confirmText: "Uninstall?"
                        enabledState: !InstalledService.busy && Logic.removable(row.app, page.tool)
                            && InstalledService.actionsAllowed
                        toolTip: !InstalledService.actionsAllowed ? "Only available in the buchhwin-shell session"
                            : Logic.removeTip(row.app, page.tool)
                        onClicked: InstalledService.remove(row.modelData)
                    }
                }
            }
        }
        // The rest of the list, on request.
        ShellButton {
            visible: page.listedIds.length < page.visibleIds.length
            text: "Show all " + page.visibleIds.length + " programs"
            variant: "ghost"
            onClicked: page.showAll = true
        }
    }

    // Default apps and Autostart live here since round 20: one Apps page.
    DefaultAppsPage { Layout.fillWidth: true }
    AutostartPage { Layout.fillWidth: true }
}
