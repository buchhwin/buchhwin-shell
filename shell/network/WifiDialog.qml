import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Password dialog for secured Wi-Fi networks and hidden networks.
// PanelService args: { ssid, security } | { hidden: true }, read from openArgs, which
// ShellPanel keeps while the card closes (PanelService clears its args at once).
ShellPanel {
    id: root
    keyForward: root.hidden ? nameField : secretField
    panelId: "wifiPassword"
    placement: "center"
    cardWidth: Metrics.notificationCenterWidth
    scrimColor: Colors.scrim

    readonly property bool hidden: openArgs.hidden === true
    readonly property bool busy: NetworkService.helperState.length > 0
    property bool showSecret: false
    // A WPA password has 8 characters or more; a hidden network may be an open one, with
    // none at all.
    readonly property bool secretOk: secretField.text.length >= 8 || (root.hidden && secretField.text.length === 0)

    function submit() {
        const name = root.hidden ? nameField.text.trim() : (openArgs.ssid || "")
        if (!name.length || !root.secretOk || root.busy) return
        NetworkService.connectWithPassword(name, secretField.text, root.hidden, openArgs.security || "")
    }

    onWantedChanged: {
        if (wanted) {
            NetworkService.helperError = ""
            showSecret = false
            nameField.text = ""
            secretField.text = ""
        } else {
            secretField.text = ""
        }
    }

    ColumnLayout {
        width: parent.width
        spacing: Metrics.panelGap

        PanelHeader {
            Layout.fillWidth: true
            role: "title"
            icon: "󰤪"
            title: root.hidden ? "Hidden network" : (root.openArgs.ssid || "")
            subtitle: root.hidden ? "Network name and password"
                : "Password required · " + (root.openArgs.security || "WPA2")
        }

        CardSection {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm

            ShellTextField {
                id: nameField
                Layout.fillWidth: true
                visible: root.hidden
                icon: "󰤨"
                placeholder: "Network name (SSID)"
                onAccepted: secretField.focusInput()
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                ShellTextField {
                    id: secretField
                    Layout.fillWidth: true
                    icon: Icons.lock
                    placeholder: "Password (at least 8 characters)"
                    echoMode: root.showSecret ? TextInput.Normal : TextInput.Password
                    onAccepted: root.submit()
                }
                ShellButton {
                    icon: root.showSecret ? Icons.conceal : Icons.reveal
                    variant: "ghost"
                    toolTip: root.showSecret ? "Hide" : "Show"
                    onClicked: root.showSecret = !root.showSecret
                }
            }
        }

        ShellText {
            Layout.fillWidth: true
            visible: NetworkService.helperError.length > 0
            text: NetworkService.helperError
            color: Colors.danger
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            ShellText {
                visible: root.busy
                text: "Connecting …"
                role: "small"; muted: true
            }
            Item { Layout.fillWidth: true }
            ShellButton { text: "Cancel"; variant: "ghost"; onClicked: PanelService.close("wifiPassword") }
            ShellButton {
                text: "Connect"
                variant: "accent"
                enabledState: !root.busy && root.secretOk && (!root.hidden || nameField.text.trim().length > 0)
                onClicked: root.submit()
            }
        }
    }
}
