import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap

    readonly property var icons: ({
        browser: "󰖟", email: "󰇮", files: Icons.folder, terminal: "󰆍", text: "󰈙",
        images: "󰋩", pdf: "󰈦", video: "󰕧", music: "󰝚", archives: "󰀼"
    })
    readonly property var hints: ({
        browser: "Links · " + ShortcutService.keyHint("SUPER + B", true),
        files: "Folders · " + ShortcutService.keyHint("SUPER + E", true),
        terminal: ShortcutService.keyHint("SUPER + RETURN", true)
    })

    // Read once the section is built, once per showing of Settings: it asks xdg-mime for every category.
    PageActivity { wanted: appsSection.built; onFirstOpened: DefaultAppsService.refresh() }

    // Rows keyed by id, so a new list keeps the focus and an open select.
    readonly property var categoryIds: DefaultAppsService.categories.map(category => category.id)
    function categoryById(id) {
        return DefaultAppsService.categories.find(entry => entry.id === id)
            || { id: id, label: "", candidates: [], current: "", source: "", session: false }
    }
    function sourceLabel(source) {
        return source === "session" ? "This session" : source === "plasma" ? "From Plasma" : "System default"
    }

    SettingsSection {
        id: appsSection
        Layout.fillWidth: true
        title: "Default apps"
        estimatedRows: 10

        keywords: "web browser links email mail file manager folders terminal text editor images pictures pdf documents video music archives zip open with mime not set this session from plasma system default follow plasma standard anwendungen standardprogramme öffnen mit"
        lazyBody: ColumnLayout {
            ShellText {
                Layout.fillWidth: true
                visible: DefaultAppsService.error.length > 0
                text: DefaultAppsService.error
                role: "small"
                color: Colors.warning
                wrapMode: Text.Wrap
            }
            EmptyState {
                Layout.fillWidth: true
                visible: DefaultAppsService.loading && !DefaultAppsService.categories.length
                row: true
                icon: Icons.busy
                title: "Loading …"
            }

            Repeater {
                model: ScriptModel { values: root.categoryIds }
                SettingRow {
                    id: appRow
                    required property string modelData
                    readonly property var category: root.categoryById(modelData)
                    icon: root.icons[category.id] || Icons.apps
                    label: category.label
                    description: [root.hints[category.id] || "", root.sourceLabel(category.source)]
                        .filter(part => part.length).join(" · ")
                    // One width down the list, so the selects line up.
                    ShellSelect {
                        Layout.preferredWidth: Metrics.selectMaxWidth
                        options: appRow.category.candidates.map(app => ({ value: app.id, label: app.name }))
                        current: appRow.category.current
                        placeholder: "Not set"
                        onSelected: value => { if (value !== appRow.category.current) DefaultAppsService.setDefault(appRow.category.id, value) }
                    }
                    ShellButton {
                        Layout.alignment: Qt.AlignTop
                        icon: Icons.reset
                        variant: "ghost"
                        toolTip: "Follow Plasma or the system again"
                        enabledState: appRow.category.session
                        onClicked: DefaultAppsService.reset(appRow.category.id)
                    }
                }
            }
        }
    }
}
