import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Upgrades run in a terminal window, which asks for the password.
ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap

    // Keeps the "last checked" text ticking while the page is open.
    PageActivity {
        onOpened: UpdatesService.track()
        onClosed: UpdatesService.untrack()
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Software updates"
        description: "Packages and Flatpaks"

        ListRow {
            focusOnTab: false
            interactive: false
            Layout.fillWidth: true
            Layout.leftMargin: -Metrics.settingsCardPadX
            Layout.rightMargin: -Metrics.settingsCardPadX
            // The check mark only for a check that found nothing.
            icon: UpdatesService.checking ? Icons.busy : UpdatesService.total > 0 ? "󰚰"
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
            label: "Notify about new updates"
            description: "Once a day; installs nothing"
                + (UpdatesService.realSession ? "" : " · only in the buchhwin-shell session")
            ShellToggle {
                checked: UpdatesService.notifyEnabled
                onToggled: value => SettingsService.set("updates.notify", value)
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "The shell"
        // A development checkout moves on with deploy.sh instead of the button.
        hint: UpdatesService.shell.repo === "local" ? "Here scripts/deploy.sh moves the session forward." : ""

        // A status, not a button: the Update button in it is the control.
        ListRow {
            focusOnTab: false
            interactive: false
            level: 1
            Layout.fillWidth: true
            Layout.leftMargin: -Metrics.settingsCardPadX
            Layout.rightMargin: -Metrics.settingsCardPadX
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
                // Not while the upgrade runs: the update restarts the shell.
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
            visible: UpdatesService.shellMessage.length > 0
            text: UpdatesService.shellMessage
            role: "caption"
            color: UpdatesService.shellMessageError ? Colors.warning : Colors.mutedText
            wrapMode: Text.Wrap
        }
        ShellText {
            Layout.fillWidth: true
            visible: UpdatesService.shell.repo === "ok" && (UpdatesService.shell.dirty || UpdatesService.shell.ahead > 0)
            text: "Refused while the checkout has local changes or commits the remote does not have."
            role: "small"
            muted: true
            wrapMode: Text.Wrap
        }
    }
}
