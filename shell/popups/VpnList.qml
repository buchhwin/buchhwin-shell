import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components

// VPN connections with a switch each (network and VPN popups, the control
// center's Network page). A card like every other group of rows;
// `showLabel: false` is for a popup that already says VPN in its header.
ScrollList {
    id: root
    property bool showLabel: true
    title: root.showLabel && NetworkService.vpns.length > 0 ? "VPN" : ""
    visible: NetworkService.vpns.length > 0

    Repeater {
        // Kept rows by tunnel, not rebuilt ones: `vpns` is a new list of new objects on
        // every change of nmcli's list (a switch settling among them), and a plain array
        // built every row and its switch again, the hover and the keyboard focus with it.
        // Kept rows get the new entry as their modelData.
        model: ScriptModel { values: NetworkService.vpns; objectProp: "uuid" }
        ListRow {
            required property var modelData
            width: parent.width
            level: 1
            icon: "󰖂"
            title: modelData.name
            // "Connecting …" while a switch is under way, and the switch
            // already where it is going (NetworkService.vpnPending).
            subtitle: NetworkService.vpnStatus(modelData)
            active: modelData.active
            onClicked: NetworkService.setVpn(modelData.uuid, !NetworkService.vpnChecked(modelData))
            ShellToggle { checked: NetworkService.vpnChecked(modelData); onToggled: value => NetworkService.setVpn(modelData.uuid, value) }
        }
    }
}
