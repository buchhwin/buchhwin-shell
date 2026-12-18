import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import qs.shell.popups

ColumnLayout {
    id: root
    spacing: Metrics.pageGap
    Component.onCompleted: NetworkService.setScanning(true)
    Component.onDestruction: NetworkService.setScanning(false)

    // Wi-Fi that can find networks: the radio flag on and an adapter to search with.
    // NetworkManager keeps the flag on where there is no adapter at all
    // (NetworkService.wifiUsable).
    readonly property bool wifiUsable: NetworkService.wifiUsable

    ShellCard {
        Layout.fillWidth: true
        implicitHeight: header.implicitHeight + Metrics.spaceLg * 2
        RowLayout {
            id: header
            anchors.fill: parent
            anchors.margins: Metrics.spaceLg
            spacing: Metrics.spaceMd
            // The Wi-Fi card's glyph is Wi-Fi's, as on the control center's tile: the wire
            // is named in the line below. In a box of one width on the Wi-Fi, Bluetooth and
            // Power pages, so the title beside it starts at the same x on each page.
            ShellIcon {
                Layout.preferredWidth: Metrics.iconXl
                glyph: NetworkService.wifiIcon
                size: Metrics.iconLg
                color: NetworkService.current ? Colors.accentForeground : Colors.mutedText
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                ShellText { text: "Wi-Fi"; role: "bodyLarge" }
                // The network popup's line: without the address while a sign-in is asked
                // for, which it would cut off.
                ShellText {
                    Layout.fillWidth: true
                    text: NetworkService.summary + (NetworkService.connected && NetworkService.address.length
                                                    && !(NetworkService.limited && NetworkService.connectivity === "portal")
                                                    ? " · " + NetworkService.address : "")
                    role: "small"; muted: true
                }
            }
            ShellToggle {
                focusOnTab: false
                accessibleName: "Wi-Fi"
                checked: NetworkService.wifiEnabled
                enabledState: NetworkService.wifiAvailable
                onToggled: value => NetworkService.setWifiEnabled(value)
            }
        }
    }

    // A cable that is in, as the network popup shows it.
    WiredCard { Layout.fillWidth: true }

    // The title inside the card and the popup's list height, as on the
    // Bluetooth page and in the network popup.
    ScrollList {
        Layout.fillWidth: true
        visible: root.wifiUsable
        title: "Networks"
        maxHeight: Metrics.popupListHeight
        EmptyState {
            visible: NetworkService.networks.length === 0
            x: Metrics.spaceLg
            width: parent.width - Metrics.spaceLg * 2
            row: true
            icon: Icons.busy
            title: "Searching for networks …"
        }
        Repeater {
            // Kept rows, not rebuilt ones; see NetworkPopup.
            model: ScriptModel { values: NetworkService.networks }
            ListRow {
                focusOnTab: false
                level: 1
                required property var modelData
                width: parent.width
                icon: NetworkService.signalIcon(modelData.signalStrength)
                title: modelData.name
                active: modelData.connected
                subtitle: modelData.stateChanging ? "Connecting …"
                    : modelData.connected ? "Connected"
                    : modelData.known ? "Saved" : ""  // the padlock is the security
                onClicked: NetworkService.activate(modelData, { page: "network" })
                ShellIcon { visible: !NetworkService.isOpen(modelData); glyph: Icons.lock; size: Metrics.iconXs; color: Colors.mutedText }
            }
        }
    }

    // The flag on and nothing to search with says so, as the network popup
    // does, rather than "Searching for networks …" for good.
    CardSection {
        Layout.fillWidth: true
        visible: NetworkService.wifiEnabled && !NetworkService.wifiAvailable
        EmptyState {
            Layout.fillWidth: true
            row: true
            icon: "󰤮"
            title: "No Wi-Fi adapter available"
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.wifiUsable
        spacing: Metrics.spaceSm
        ShellButton { focusOnTab: false; icon: "󰤨"; text: "Hidden network"; compact: true; onClicked: PanelService.openOver("wifiPassword", { ssid: "", hidden: true }, { page: "network" }) }
    }

    // The tunnels in a titled card like the networks above them, and the same list the
    // network popup shows.
    VpnList { Layout.fillWidth: true }

    ShellButton {
        focusOnTab: false
        icon: Icons.settings; compact: true; variant: "ghost"
        text: NetworkService.vpns.length ? "Edit VPN and connections" : "Set up VPN"
        onClicked: NetworkService.openSystemDialog()
    }
}
