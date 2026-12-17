import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Password dialog for secured Wi-Fi networks and hidden networks.
// PanelService args: { ssid, security } | { hidden: true }.
ShellPanel {
    id: root
    keyForward: root.hidden ? nameField : secretField
    panelId: "wifiPassword"
    placement: "center"
    cardWidth: Metrics.notificationCenterWidth
    scrimColor: Colors.scrim

    readonly property bool hidden: PanelService.args.hidden === true
    readonly property bool busy: NetworkService.helperState.length > 0
    property bool showSecret: false

    function submit() {
        const name = root.hidden ? nameField.text.trim() : (PanelService.args.ssid || "")
        if (!name.length || secretField.text.length < 8 || root.busy) return
        NetworkService.connectWithPassword(name, secretField.text, root.hidden)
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
            title: root.hidden ? "Hidden network" : (PanelService.args.ssid || "")
            subtitle: root.hidden ? "Network name and password"
                : "Password required · " + (PanelService.args.security || "WPA2")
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
                enabledState: !root.busy && secretField.text.length >= 8 && (!root.hidden || nameField.text.trim().length > 0)
                onClicked: root.submit()
            }
        }
    }
}
