import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/updates/UpdatesLogic.js" as Updates
import "../../../services/settings/LoginLogic.js" as LoginLogic

ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap
    // Kept by the service: the page is built again, the versions are not.
    readonly property var info: SystemInfoService.info
    Component.onCompleted: SystemInfoService.load()

    // Read once each time Settings shows, not on every return into view: a deploy moves it
    // under a kept page. The health check keeps to its own minute (HealthService).
    property var commits: []
    readonly property string version: Updates.versionLine(commits, Date.now())
    PageActivity {
        onFirstOpened: if (!logProc.running) logProc.running = true
        onOpened: HealthService.check(false)
    }
    Process {
        id: logProc
        command: Updates.logCommand(Paths.shellFile("").replace(/\/$/, ""))
        stdout: StdioCollector { onStreamFinished: root.commits = Updates.parseLog(text) }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "buchhwin-shell"
        hint: "A desktop shell on Hyprland and Quickshell, for Fedora and Arch Linux."

        SettingRow {
            visible: root.version.length > 0
            label: "Version"
            wide: true
            ShellText { Layout.fillWidth: true; text: root.version; muted: true; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignRight }
        }

        Repeater {
            model: [
                { key: "os", label: "System" }, { key: "hyprland", label: "Hyprland" }, { key: "quickshell", label: "Quickshell" },
                { key: "kernel", label: "Kernel" }
            ]
            SettingRow {
                required property var modelData
                label: modelData.label
                wide: true
                ShellText { Layout.fillWidth: true; text: root.info[modelData.key] || " …"; muted: true; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignRight }
            }
        }
    }

    // session-check.sh's, doctor.sh's and the shell's own checks, each with its fix.
    SettingsSection {
        Layout.fillWidth: true
        title: "Health"

        ListRow {
            focusOnTab: false
            Layout.fillWidth: true
            Layout.leftMargin: -Metrics.settingsCardPadX
            Layout.rightMargin: -Metrics.settingsCardPadX
            interactive: false
            icon: HealthService.running ? Icons.busy : HealthService.healthy ? Icons.check : Icons.warning
            active: HealthService.healthy
            title: HealthService.summary
            subtitle: HealthService.running && HealthService.lastRun > 0 ? "Checking again …" : ""
            ShellButton {
                icon: Icons.refresh
                text: HealthService.running ? "Checking …" : "Check again"
                compact: true
                enabledState: !HealthService.running
                onClicked: HealthService.check(true)
            }
        }

        // Keyed by id: a new run keeps the rows still there.
        Repeater {
            model: ScriptModel { values: HealthService.items.map(item => item.id) }
            ColumnLayout {
                id: findingItem
                required property string modelData
                readonly property var finding: HealthService.items.find(item => item.id === modelData) || null
                Layout.fillWidth: true
                spacing: Metrics.spaceXxs

                // Up to three lines: one elided line lost the reason.
                readonly property string level: finding ? finding.level : "note"
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Metrics.spaceMd
                    ShellIcon {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: Metrics.iconLg
                        glyph: findingItem.level === "note" ? Icons.info : Icons.warning
                        // The level is the sign and its colour; the word only for a screen reader.
                        Accessible.role: Accessible.StaticText
                        Accessible.name: HealthService.levelLabel(findingItem.level)
                        size: Metrics.iconMd
                        color: findingItem.level === "error" ? Colors.danger : findingItem.level === "warn" ? Colors.warning : Colors.mutedText
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        ShellText {
                            Layout.fillWidth: true
                            text: findingItem.finding ? findingItem.finding.text : ""
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }
                        ShellText {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: findingItem.finding ? findingItem.finding.section : ""
                            role: "small"
                            muted: true
                            elide: Text.ElideRight
                        }
                    }
                    ShellButton {
                        Layout.alignment: Qt.AlignTop
                        visible: !!findingItem.finding && findingItem.finding.action.length > 0
                        text: findingItem.finding ? HealthService.actionLabel(findingItem.finding.action) : ""
                        compact: true
                        onClicked: if (findingItem.finding) HealthService.act(findingItem.finding.action)
                    }
                }
                // Breaks at a path's folders (LoginLogic.shown).
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Metrics.iconLg + Metrics.spaceMd
                    visible: !!findingItem.finding && findingItem.finding.command.length > 0
                    spacing: Metrics.spaceSm
                    ShellText {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: findingItem.finding ? LoginLogic.shown(findingItem.finding.command) : ""
                        role: "small"
                        font.family: Typography.monoFamily
                        wrapMode: Text.Wrap
                    }
                    ShellButton {
                        Layout.alignment: Qt.AlignTop
                        icon: Icons.copy
                        compact: true
                        variant: "ghost"
                        toolTip: "Copy command"
                        onClicked: if (findingItem.finding) Quickshell.clipboardText = findingItem.finding.command
                    }
                }
            }
        }
    }
}
