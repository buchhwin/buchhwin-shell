import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import qs.shell.network

// Network pill/widget: Wi-Fi switch, current connection and address, nearby
// networks and VPNs. Scans only while open; the password dialog returns here.
PopupPanel {
    id: root
    panelId: "networkPopup"
    heading: "Wi-Fi"
    // Without the address while a sign-in is asked for: the line already
    // says "Sign-in required", the card below says it again with the way
    // there, and the address cut the line off before its point.
    detail: NetworkService.summary + (NetworkService.connected && NetworkService.address.length && !NetworkService.signInNeeded
                                      ? " · " + NetworkService.address : "")
    // Wi-Fi's own glyph under a "Wi-Fi" heading, as on the control center's
    // tile: the wire is in the line beside it and in its own card below.
    glyph: NetworkService.wifiIcon
    glyphActive: NetworkService.current !== null
    hasToggle: true
    // Wide, the networks in two columns: one column of 380 px ran tall.
    cardWidth: Metrics.popupWideWidth
    toggleChecked: NetworkService.wifiEnabled
    toggleEnabled: NetworkService.wifiAvailable
    onToggled: checked => NetworkService.setWifiEnabled(checked)
    footerText: "Network settings"
    onFooterClicked: PanelService.open("settings", { page: "network" })
    // Only when NetworkManager said something since the last read: its
    // monitor keeps the list current, and every open ran nmcli again for an
    // answer it already had.
    onWantedChanged: if (wanted) NetworkService.refreshIfStale()
    // Wi-Fi that can find networks: the radio flag on and an adapter to
    // search with. NetworkManager keeps the flag on where there is no adapter
    // at all, and the popup said "Searching for networks …" for good there,
    // while the card that says why was only reachable with the flag off.
    // (NetworkService.wifiUsable)
    readonly property bool wifiUsable: NetworkService.wifiUsable

    body: ColumnLayout {
        spacing: Metrics.pageGap
        Component.onCompleted: NetworkService.setScanning(true)
        Component.onDestruction: NetworkService.setScanning(false)

        // A network that asks to sign in first (a hotel's, a train's): the
        // click to its page, at the top, where the "Sign-in required" line is.
        PortalCard { Layout.fillWidth: true }

        CardSection {
            Layout.fillWidth: true
            visible: NetworkService.wiredConnected
            padding: Metrics.spaceSm
            ListRow {
                focusOnTab: false
                Layout.fillWidth: true
                level: 1
                icon: Icons.computer
                title: "Ethernet"
                subtitle: "Connected"
                active: true
                // A state, not a button: nothing to do on a click.
                interactive: false
            }
        }

        CardSection {
            Layout.fillWidth: true
            visible: !root.wifiUsable
            EmptyState {
                Layout.fillWidth: true
                icon: "󰤮"
                title: NetworkService.wifiAvailable ? "Wi-Fi is turned off" : "No Wi-Fi adapter available"
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: root.wifiUsable
            spacing: Metrics.spaceXxs
            ScrollList {
                Layout.fillWidth: true
                title: "Networks"
                maxHeight: Metrics.popupListHeight
                EmptyState {
                    visible: NetworkService.networks.length === 0
                    // Inset like the rows, as in the Bluetooth popup.
                    x: Metrics.spaceLg
                    width: parent.width - Metrics.spaceLg * 2
                    row: true
                    icon: Icons.busy
                    title: "Searching for networks …"
                }
                Grid {
                    id: networkGrid
                    width: parent.width
                    columns: 2
                    columnSpacing: Metrics.spaceXs
                    readonly property real cell: (width - columnSpacing) / 2
                    Repeater {
                        // A ScriptModel, not the array: `networks` is sorted
                        // anew on every access-point update (419 in 20 minutes),
                        // and a Repeater on a plain array rebuilt every row each
                        // time - hover, tooltip and Tab focus gone with it. The
                        // WifiNetwork objects stay the same, so rows are kept.
                        model: ScriptModel { values: NetworkService.networks }
                        ListRow {
                            level: 1
                            required property var modelData
                            width: networkGrid.cell
                            icon: NetworkService.signalIcon(modelData.signalStrength)
                            title: modelData.name
                            active: modelData.connected
                            subtitle: modelData.stateChanging ? "Connecting …"
                                : modelData.connected ? "Connected"
                                : modelData.known ? "Saved"
                                : NetworkService.securityLabel(modelData)
                            // Without returnArgs the dialog reopens this popup at the same place.
                            onClicked: NetworkService.activate(modelData)
                            ShellIcon { visible: !NetworkService.isOpen(modelData); glyph: Icons.lock; size: Metrics.iconXs; color: Colors.mutedText }
                        }
                    }
                }
            }
        }

        VpnList { Layout.fillWidth: true; visible: NetworkService.vpns.length > 0 }
    }
}
