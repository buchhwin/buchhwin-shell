import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Network pill/widget: Wi-Fi switch, current connection and address, nearby
// networks and VPNs. Scans only while open; the password dialog returns here.
PopupPanel {
    id: root
    panelId: "networkPopup"
    heading: "Wi-Fi"
    // Without the address while a sign-in is asked for: the address would cut "Sign-in
    // required" off.
    detail: NetworkService.summary + (NetworkService.connected && NetworkService.address.length
                                      && !(NetworkService.limited && NetworkService.connectivity === "portal")
                                      ? " · " + NetworkService.address : "")
    // Wi-Fi's own glyph under a "Wi-Fi" heading, as on the control center's
    // tile: the wire is in the line beside it and in its own card below.
    glyph: NetworkService.wifiIcon
    glyphActive: NetworkService.current !== null
    hasToggle: true
    // Wide, the networks in two columns.
    cardWidth: Metrics.popupWideWidth
    toggleChecked: NetworkService.wifiEnabled
    toggleEnabled: NetworkService.wifiAvailable
    onToggled: checked => NetworkService.setWifiEnabled(checked)
    footerText: "Network settings"
    onFooterClicked: PanelService.open("settings", { page: "network" })
    // Only when NetworkManager said something since the last read: its monitor keeps the
    // list current, so an open need not run nmcli again.
    onWantedChanged: if (wanted) NetworkService.refreshIfStale()
    // Wi-Fi that can find networks: the radio flag on and an adapter to search with.
    // NetworkManager keeps the flag on where there is no adapter at all
    // (NetworkService.wifiUsable).
    readonly property bool wifiUsable: NetworkService.wifiUsable

    body: ColumnLayout {
        spacing: Metrics.pageGap
        Component.onCompleted: NetworkService.setScanning(true)
        Component.onDestruction: NetworkService.setScanning(false)

        CardSection {
            Layout.fillWidth: true
            visible: NetworkService.wiredConnected
            padding: Metrics.spaceSm
            ListRow {
                focusOnTab: false
                Layout.fillWidth: true
                level: 1
                icon: Icons.monitor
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
                        // A ScriptModel, not the array: `networks` is sorted anew on every
                        // access-point update, and a Repeater on a plain array rebuilds
                        // every row each time (hover, tooltip and Tab focus with it). The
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
                                : modelData.known ? "Saved" : ""  // the padlock is the security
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
