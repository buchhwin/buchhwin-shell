import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/launcher/WebSearch.js" as Web

ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap
    readonly property string engine: SettingsService.value("launcher.searchEngine")

    // Asked at the first sight of each showing of Settings, and on every return into view while
    // its note is up, so a problem fixed in a terminal loses its note; plain scrolling asks nothing.
    PageActivity {
        id: activity
        onOpened: {
            // Still false at a showing's first `opened` (PageActivity.sync).
            const all = !activity.openedOnce
            if (SettingsService.value("launcher.fileSearch") && (all || LauncherService.fileIndexHint.length > 0))
                LauncherService.checkFileIndex()
            if (SettingsService.value("launcher.conversions") && (all || LauncherService.qalcMissing))
                LauncherService.checkQalc()
        }
    }

    // Each a few rows after the best app; off, a source is not asked at all.
    SettingsSection {
        Layout.fillWidth: true
        title: "Search results"
        estimatedRows: 5
        keywords: "lists files plocate dateien open windows switch workspace recent files folders conversions conversion convert units currency exchange rates european central bank qalc fenster zuletzt ordner umrechnen umrechnung einheiten währung wechselkurse"
        lazyBody: ColumnLayout {
            SettingRow {
                label: "Files"
                description: "Type / and a name"
                ShellToggle {
                    checked: SettingsService.value("launcher.fileSearch") === true
                    onToggled: value => {
                        SettingsService.set("launcher.fileSearch", value)
                        if (value) LauncherService.checkFileIndex()
                    }
                }
            }
            // Fixing the index and installing qalc need root: the page only says what to run.
            ShellText {
                Layout.fillWidth: true
                visible: SettingsService.value("launcher.fileSearch") === true && LauncherService.fileIndexHint.length > 0
                text: LauncherService.fileIndexHint
                role: "small"
                color: Colors.warning
                wrapMode: Text.Wrap
            }
            SettingToggle { path: "launcher.windows"; label: "Open windows" }
            SettingToggle { path: "launcher.recentFiles"; label: "Recent files" }
            SettingRow {
                label: "Conversions"
                description: "10 km to mi, 100 eur to usd"
                ShellToggle {
                    checked: SettingsService.value("launcher.conversions") === true
                    onToggled: value => {
                        SettingsService.set("launcher.conversions", value)
                        if (value) LauncherService.checkQalc()
                    }
                }
            }
            ShellText {
                Layout.fillWidth: true
                visible: SettingsService.value("launcher.conversions") === true && LauncherService.qalcMissing
                text: "Conversions need qalc. " + DistroService.installHint("qalc")
                role: "small"
                color: Colors.warning
                wrapMode: Text.Wrap
            }
            SettingToggle {
                path: "launcher.exchangeRates"
                label: "Exchange rates"
                description: "The European Central Bank's, once a day"
                enabledState: SettingsService.value("launcher.conversions") === true
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Web search"
        estimatedRows: 1
        keywords: "search with engine duckduckgo google startpage wikipedia address url example suchmaschine adresse suche"
        lazyBody: ColumnLayout {
            SettingRow {
                label: "Search with"
                description: "Type ? and the words"
                ShellSelect {
                    options: Web.engines.map(entry => ({ value: entry.value, label: entry.label }))
                    current: root.engine
                    onSelected: value => SettingsService.set("launcher.searchEngine", value)
                }
            }
        }
    }
}
