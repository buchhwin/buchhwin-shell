import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Settings > Updates: how many updates there are, "Check now" and "Update",
// which runs the whole upgrade in a terminal window; the shell's own update;
// and the notice about new updates.
ColumnLayout {
    id: root
    spacing: Metrics.pageGap

    // Keeps the "last checked" text ticking while the page is open.
    PageActivity {
        onOpened: UpdatesService.track()
        onClosed: UpdatesService.untrack()
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Software updates"
        hint: "System packages and Flatpaks. Update runs the upgrade in a terminal window, which asks for the administrator password."

        ListRow {
            focusOnTab: false
            interactive: false
            Layout.fillWidth: true
            // The check mark only for a check that found nothing: "Not
            // checked yet" beside it read as "up to date". Before any
            // answer the glyph is the one of the button beside it.
            icon: UpdatesService.checking ? Icons.refresh : UpdatesService.total > 0 ? "󰚰"
                : UpdatesService.result.packagesKnown || UpdatesService.result.flatpaksKnown ? Icons.check : Icons.refresh
            active: UpdatesService.total > 0
            title: UpdatesService.summary
            // No "Last checked: Never" under "Not checked yet".
            subtitle: UpdatesService.checking ? "Checking …"
                : UpdatesService.lastCheck ? "Last checked: " + UpdatesService.checkedText : ""
            Row {
                spacing: Metrics.spaceSm
                ShellButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Icons.refresh
                    text: UpdatesService.checking ? "Checking …" : "Check now"
                    compact: true
                    enabledState: !UpdatesService.checking
                    onClicked: UpdatesService.check(false)
                }
                ShellButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "󰏔"
                    text: UpdatesService.upgrading ? "Updating …" : "Update"
                    compact: true
                    variant: UpdatesService.total > 0 ? "accent" : "surface"
                    enabledState: UpdatesService.actionsAllowed && !UpdatesService.upgrading
                    toolTip: UpdatesService.actionsAllowed ? "" : "Only available in the buchhwin-shell session"
                    onClicked: UpdatesService.upgrade()
                }
            }
        }
        ShellText {
            Layout.fillWidth: true
            visible: UpdatesService.message.length > 0
            text: UpdatesService.message
            role: "caption"
            color: UpdatesService.messageError ? Colors.warning : Colors.mutedText
            wrapMode: Text.Wrap
        }
        SettingRow {
            Layout.fillWidth: true
            labelFills: true
            label: "Notify about new updates"
            hint: "Looks once a day and installs nothing; a notice once per new set of updates"
                + (UpdatesService.realSession ? "" : ". Only in the buchhwin-shell session")
            ShellToggle {
                checked: UpdatesService.notifyEnabled
                onToggled: value => SettingsService.set("updates.notify", value)
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "The shell"
        // A development checkout says so in its row ("follows no remote");
        // what moves it forward instead of the button is said here.
        hint: "buchhwin-shell itself, from its checkout's git remote. Updating fast-forwards the checkout, re-runs the installer and restarts the shell."
            + (UpdatesService.shell.repo === "local" ? " Here scripts/deploy.sh moves the session forward instead." : "")

        ListRow {
            level: 1
            Layout.fillWidth: true
            icon: "󰊢"
            active: UpdatesService.shellUpdatable
            title: UpdatesService.shellChecking ? "Checking …" : UpdatesService.shellSummary
            subtitle: UpdatesService.shellSubtitle
            ShellButton {
                visible: UpdatesService.shell.repo === "ok"
                icon: "󰚰"
                text: UpdatesService.shellUpdating ? "Updating …" : "Update the shell"
                compact: true
                variant: UpdatesService.shellUpdatable ? "accent" : "surface"
                // Not while the upgrade above runs in its terminal: the
                // update restarts the shell.
                enabledState: UpdatesService.actionsAllowed && UpdatesService.shellUpdatable && !UpdatesService.shellUpdating
                    && !UpdatesService.terminalBusy
                toolTip: !UpdatesService.actionsAllowed ? "Only available in the buchhwin-shell session"
                    : UpdatesService.shell.dirty || UpdatesService.shell.ahead > 0 ? "Refused while the checkout has local changes or local commits"
                    : UpdatesService.terminalBusy && UpdatesService.shellUpdatable ? "Waits until the update in the terminal window has finished" : ""
                onClicked: UpdatesService.updateShell()
            }
        }
        ShellText {
            Layout.fillWidth: true
            visible: UpdatesService.shell.repo === "ok" && (UpdatesService.shell.dirty || UpdatesService.shell.ahead > 0)
            text: "Updating is refused while the checkout has local changes or commits the remote does not have. Commit or stash them, or push them, and check again."
            role: "caption"
            wrapMode: Text.Wrap
        }
    }
}
