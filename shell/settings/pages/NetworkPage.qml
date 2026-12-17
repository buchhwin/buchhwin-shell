import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Dialogs opened here return to this page.
ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap

    readonly property var back: ({ page: "network" })
    // Rows keyed by uuid, so a new list keeps them (and the focus, an armed Delete).
    readonly property var vpnByUuid: {
        const table = {}
        for (const item of NetworkService.vpns) table[item.uuid] = item
        return table
    }

    PageActivity {
        onOpened: NetworkService.setScanning(true)
        onClosed: NetworkService.setScanning(false)
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Wi-Fi"
        description: NetworkService.summary + (NetworkService.address.length ? " · IP " + NetworkService.address : "")
        actions: [
            ShellButton {
                visible: NetworkService.wifiUsable
                icon: "󰤨"
                variant: "ghost"
                compact: true
                toolTip: "Hidden network …"
                onClicked: PanelService.openOver("wifiPassword", { ssid: "", hidden: true }, root.back)
            },
            ShellButton {
                icon: Icons.settings
                variant: "ghost"
                compact: true
                toolTip: "Edit VPN and connections"
                onClicked: NetworkService.openSystemDialog()
            }
        ]

        SettingRow {
            label: "Use Wi-Fi"
            // Without an adapter it is off, not on and grayed out.
            ShellToggle {
                checked: NetworkService.wifiUsable
                enabledState: NetworkService.wifiAvailable
                onToggled: value => NetworkService.setWifiEnabled(value)
            }
        }
        ShellText {
            Layout.fillWidth: true
            visible: !NetworkService.wifiAvailable
            text: "No Wi-Fi adapter found, or Wi-Fi is switched off by a hardware switch."
            role: "small"; color: Colors.warning; wrapMode: Text.Wrap
        }
        ShellText {
            Layout.fillWidth: true
            visible: NetworkService.helperError.length > 0
            text: NetworkService.helperError
            role: "small"; color: Colors.warning; wrapMode: Text.Wrap
        }
        EmptyState {
            Layout.fillWidth: true
            visible: NetworkService.searching
            row: true
            icon: Icons.busy
            title: "Searching for networks …"
        }

        Repeater {
            // Kept rows, not rebuilt ones; see NetworkPopup.
            model: ScriptModel { values: NetworkService.wifiUsable ? NetworkService.networks : [] }
            // Not a tab stop: its Connect button does the same.
            ListRow {
                focusOnTab: false
                level: 1
                required property var modelData
                Layout.fillWidth: true
                Layout.leftMargin: -Metrics.settingsCardPadX
                Layout.rightMargin: -Metrics.settingsCardPadX
                icon: NetworkService.signalIcon(modelData.signalStrength)
                title: modelData.name
                active: modelData.connected
                // Only a state: bars, padlock and button say the rest.
                subtitle: modelData.stateChanging ? "Connecting …"
                    : modelData.connected ? "Connected" : modelData.known ? "Saved" : ""
                onClicked: NetworkService.activate(modelData, root.back)
                Row {
                    spacing: Metrics.spaceSm
                    ShellIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !NetworkService.isOpen(modelData)
                        glyph: Icons.lock; size: Metrics.iconXs; color: Colors.mutedText
                    }
                    ShellButton {
                        visible: modelData.known
                        icon: Icons.remove
                        compact: true
                        variant: "ghost"
                        // The saved password goes for good.
                        confirm: true
                        confirmText: "Forget?"
                        toolTip: "Forget network"
                        onClicked: NetworkService.forget(modelData)
                    }
                    // Plain: an accent on every network marks nothing.
                    ShellButton {
                        text: modelData.connected ? "Disconnect" : "Connect"
                        compact: true
                        onClicked: NetworkService.activate(modelData, root.back)
                    }
                }
            }
        }

    }

    SettingsSection {
        Layout.fillWidth: true
        title: "VPN"
        actions: [
            ShellButton {
                icon: Icons.add
                text: "WireGuard"
                variant: "ghost"
                compact: true
                toolTip: "New WireGuard tunnel"
                visible: !wireguardForm.active
                onClicked: { NetworkService.wgNotice = ""; NetworkService.wgError = ""; wireguardForm.active = true }
            },
            ShellButton {
                icon: Icons.folder
                variant: "ghost"
                compact: true
                toolTip: "Import file …"
                onClicked: NetworkService.wgImport()
            },
            ShellButton {
                icon: Icons.settings
                variant: "ghost"
                compact: true
                toolTip: "Edit VPN and connections"
                onClicked: NetworkService.openSystemDialog()
            }
        ]

        EmptyState { Layout.fillWidth: true; visible: NetworkService.vpns.length === 0; row: true; icon: "󰖂"; title: "No VPN connections set up yet" }
        Repeater {
            model: ScriptModel { values: NetworkService.vpns.map(item => item.uuid) }
            // Not a tab stop either: its switch is the same action.
            ListRow {
                focusOnTab: false
                id: vpnRow
                level: 1
                required property string modelData
                // Gone in the same turn as its row: an empty one until then.
                readonly property var vpn: root.vpnByUuid[modelData]
                    || ({ name: "", uuid: modelData, type: "", active: false, device: "" })
                Layout.fillWidth: true
                Layout.leftMargin: -Metrics.settingsCardPadX
                Layout.rightMargin: -Metrics.settingsCardPadX
                icon: "󰖂"
                title: vpnRow.vpn.name
                // "Connecting …" while a switch is under way (NetworkService.vpnPending).
                subtitle: NetworkService.vpnStatus(vpnRow.vpn) + " · " + (vpnRow.vpn.type === "wireguard" ? "WireGuard" : "VPN")
                active: vpnRow.vpn.active
                onClicked: NetworkService.setVpn(vpnRow.vpn.uuid, !NetworkService.vpnChecked(vpnRow.vpn))
                // One item: the trailing slot is a plain Item.
                Row {
                    spacing: Metrics.spaceSm
                    // Not while the form is open on another tunnel.
                    ShellButton {
                        visible: vpnRow.vpn.type === "wireguard" && !wireguardForm.active
                        compact: true
                        variant: "ghost"
                        icon: Icons.modify
                        toolTip: "Edit this tunnel"
                        enabledState: NetworkService.wgState.length === 0
                        onClicked: { NetworkService.wgEdit(vpnRow.vpn.uuid); wireguardForm.active = true }
                    }
                    // A tunnel goes for good; not the one open in the form.
                    ShellButton {
                        visible: vpnRow.vpn.type === "wireguard" && vpnRow.vpn.uuid !== NetworkService.wgEditUuid
                        compact: true
                        variant: "ghost"
                        icon: Icons.remove
                        toolTip: "Delete this tunnel"
                        confirm: true
                        confirmText: "Delete?"
                        onClicked: NetworkService.wgDelete(vpnRow.vpn.uuid)
                    }
                    ShellToggle {
                        anchors.verticalCenter: parent.verticalCenter
                        accessibleName: vpnRow.vpn.name
                        checked: NetworkService.vpnChecked(vpnRow.vpn)
                        onToggled: value => NetworkService.setVpn(vpnRow.vpn.uuid, value)
                    }
                }
            }
        }
        ShellText {
            Layout.fillWidth: true
            visible: text.length > 0
            text: NetworkService.wgError.length ? NetworkService.wgError : NetworkService.wgNotice
            color: NetworkService.wgError.length ? Colors.danger : Colors.mutedText
            role: "small"
            wrapMode: Text.Wrap
        }
        Loader {
            id: wireguardForm
            Layout.fillWidth: true
            // An unused key or a tunnel being edited brings the form back.
            active: false
            Component.onCompleted: if (NetworkService.wgPrivate.length || NetworkService.wgEditUuid.length) active = true
            visible: active
            sourceComponent: WireguardForm { onDone: wireguardForm.active = false }
        }
    }
}
