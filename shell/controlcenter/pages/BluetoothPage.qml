import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    id: root
    spacing: Metrics.pageGap
    Component.onCompleted: BluetoothService.setDiscovering(true)
    Component.onDestruction: BluetoothService.setDiscovering(false)

    ShellCard {
        Layout.fillWidth: true
        implicitHeight: header.implicitHeight + Metrics.spaceLg * 2
        RowLayout {
            id: header
            anchors.fill: parent
            anchors.margins: Metrics.spaceLg
            spacing: Metrics.spaceMd
            // The Wi-Fi page's box (NetworkPage), so the title stays put.
            ShellIcon {
                Layout.preferredWidth: Metrics.iconXl
                glyph: BluetoothService.icon; size: Metrics.iconLg
                color: BluetoothService.enabled ? Colors.accentForeground : Colors.mutedText
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                ShellText { text: "Bluetooth"; role: "bodyLarge" }
                // Filling like the Wi-Fi page's line: with no child that fills, the switch
                // would stand in the middle of the card rather than at its edge. The page
                // itself searches for as long as it is open, so "Searching" only while
                // nothing is connected, as in the popup.
                ShellText {
                    Layout.fillWidth: true
                    text: BluetoothService.enabled && BluetoothService.discovering && BluetoothService.connected.length === 0
                        ? "Searching for devices …" : BluetoothService.summary
                    role: "small"; muted: true
                }
            }
            ShellToggle {
                focusOnTab: false
                accessibleName: "Bluetooth"
                checked: BluetoothService.enabled
                enabledState: BluetoothService.available
                onToggled: value => BluetoothService.setEnabled(value)
            }
        }
    }

    Repeater {
        // The sections by name, built once, and the rows kept by device (ScriptModel;
        // BlueZ's device objects keep their identity). Rebuilt on every device discovery,
        // an armed Remove fell back to its first click, the focus went and the Nearby list
        // jumped to the top.
        model: ["connected", "paired", "nearby"]
        // The title inside the card, as the popup has it (ScrollList: a label
        // above a card reads as two things), and the popup's height for the
        // same lists.
        ScrollList {
            id: section
            required property string modelData
            readonly property var list: modelData === "connected" ? BluetoothService.connected
                : modelData === "paired" ? BluetoothService.paired : BluetoothService.nearby
            // Nearby stays while it is empty and says it is looking.
            readonly property bool always: modelData === "nearby"
            Layout.fillWidth: true
            visible: BluetoothService.enabled && (list.length > 0 || always)
            title: modelData === "connected" ? "Connected" : modelData === "paired" ? "Paired" : "Nearby"
            maxHeight: Metrics.popupListHeight / 2 + Metrics.rowHeight
            EmptyState {
                visible: section.list.length === 0
                // Inset like the rows (ListRow's spaceLg), so its icon lines
                // up with theirs instead of sitting at the card's padding.
                x: Metrics.spaceLg
                width: parent.width - Metrics.spaceLg * 2
                row: true
                icon: BluetoothService.discovering ? Icons.busy : "󰂯"
                title: BluetoothService.discovering ? "Searching …" : "No devices found"
            }
            Repeater {
                model: ScriptModel { values: section.list }
                ListRow {
                    focusOnTab: false
                    level: 1
                    required property var modelData
                    width: parent.width
                    icon: BluetoothService.deviceIcon(modelData)
                    title: modelData.name || modelData.address
                    subtitle: BluetoothService.deviceStatus(modelData, true)
                    active: modelData.connected
                    // Not again while it pairs: a second Pair call restarts the pairing.
                    onClicked: if (!modelData.pairing) BluetoothService.toggleConnection(modelData)
                    ShellButton {
                        focusOnTab: false
                        visible: modelData.paired || modelData.bonded
                        icon: Icons.remove; variant: "ghost"; compact: true
                        // The pairing is gone for good, as in Settings.
                        confirm: true
                        confirmText: "Remove?"
                        toolTip: "Remove device"
                        onClicked: BluetoothService.forget(modelData)
                    }
                }
            }
        }
    }

    // The agent on its way: the busy sign and the state, as Settings has it.
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Metrics.spaceSm
        visible: BluetoothService.agentStarting
        spacing: Metrics.spaceSm
        ShellIcon { glyph: Icons.busy; size: Metrics.iconSm; color: Colors.mutedText }
        ShellText {
            Layout.fillWidth: true
            text: "Pairing service is starting …"
            role: "caption"
            wrapMode: Text.Wrap
        }
    }
}
