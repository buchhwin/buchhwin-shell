import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// VPN pill/widget: every VPN connection with its switch.
PopupPanel {
    id: root
    panelId: "vpnPopup"
    heading: "VPN"
    detail: NetworkService.activeVpns.length === 1 ? "Connected to " + NetworkService.activeVpns[0].name
        : NetworkService.activeVpns.length > 1 ? NetworkService.activeVpns.length + " connections active"
        : NetworkService.vpns.length ? "Not connected"
        // Before nmcli's first list an empty one is not "no tunnel" (connectionsRead).
        : NetworkService.connectionsRead ? "Not set up" : ""
    glyph: "󰖂"
    glyphActive: NetworkService.activeVpns.length > 0
    footerText: "Network settings"
    onFooterClicked: PanelService.open("settings", { page: "network" })
    // Only when NetworkManager said something since the last read (see
    // NetworkPopup).
    onWantedChanged: if (wanted) NetworkService.refreshIfStale()

    body: ColumnLayout {
        spacing: Metrics.pageGap

        VpnList { Layout.fillWidth: true; showLabel: false }

        CardSection {
            Layout.fillWidth: true
            visible: NetworkService.connectionsRead && NetworkService.vpns.length === 0
            EmptyState {
                Layout.fillWidth: true
                icon: "󰖂"
                title: "No VPN connections set up yet"
            }
        }

        ShellButton {
            icon: Icons.settings; compact: true; variant: "ghost"
            // As on the control center's Network page: with nothing to edit, the way to
            // set one up.
            text: NetworkService.vpns.length ? "Edit VPN and connections" : "Set up VPN"
            onClicked: NetworkService.openSystemDialog()
        }
    }
}
