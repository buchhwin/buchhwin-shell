import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The pairing dialog opened from here returns here.
ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap

    readonly property var adapter: BluetoothService.adapter
    readonly property var known: BluetoothService.connected.concat(BluetoothService.paired)

    PageActivity {
        onOpened: BluetoothService.setDiscovering(true)
        onClosed: BluetoothService.setDiscovering(false)
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Bluetooth"
        description: !BluetoothService.available ? "No Bluetooth adapter found"
            : (root.adapter && root.adapter.name || "Bluetooth adapter") + " · " + BluetoothService.summary

        SettingRow {
            label: "Use Bluetooth"
            ShellToggle {
                checked: BluetoothService.enabled
                enabledState: BluetoothService.available
                onToggled: value => BluetoothService.setEnabled(value)
            }
        }
        SettingRow {
            visible: BluetoothService.enabled
            label: "Visible to other devices"
            ShellToggle {
                checked: root.adapter !== null && root.adapter.discoverable
                onToggled: value => BluetoothService.setDiscoverable(value)
            }
        }
        ShellText {
            Layout.fillWidth: true
            visible: BluetoothService.agentStarting
            text: "Pairing service is starting …"
            role: "small"
            muted: true
            wrapMode: Text.Wrap
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        visible: BluetoothService.enabled
        title: "My devices"

        EmptyState { Layout.fillWidth: true; visible: root.known.length === 0; row: true; icon: "󰂯"; title: "No paired devices" }
        Repeater {
            // Kept rows: a new list keeps the focus and an armed Remove.
            model: ScriptModel { values: root.known }
            // Not a tab stop: its button does the same.
            ListRow {
                focusOnTab: false
                level: 1
                required property var modelData
                Layout.fillWidth: true
                Layout.leftMargin: -Metrics.settingsCardPadX
                Layout.rightMargin: -Metrics.settingsCardPadX
                icon: BluetoothService.deviceIcon(modelData)
                title: modelData.name || modelData.address
                subtitle: BluetoothService.deviceStatus(modelData) + " · " + modelData.address
                active: modelData.connected
                onClicked: BluetoothService.toggleConnection(modelData)
                Row {
                    spacing: Metrics.spaceSm
                    ShellButton {
                        icon: Icons.remove
                        compact: true
                        variant: "ghost"
                        // Pairing again needs both ends.
                        confirm: true
                        confirmText: "Remove?"
                        toolTip: "Remove device"
                        onClicked: BluetoothService.forget(modelData)
                    }
                    ShellButton {
                        text: modelData.connected ? "Disconnect" : "Connect"
                        compact: true
                        variant: modelData.connected ? "surface" : "accent"
                        onClicked: BluetoothService.toggleConnection(modelData)
                    }
                }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        visible: BluetoothService.enabled
        title: "Nearby devices"
        // An empty list says so itself.
        description: BluetoothService.discovering && BluetoothService.nearby.length > 0 ? "Searching …" : ""
        hint: "Put the device into pairing mode."
        actions: ShellButton {
            // Stopping is no refresh: it wears the glyph that closes.
            icon: BluetoothService.discovering ? Icons.close : Icons.refresh
            text: BluetoothService.discovering ? "Stop" : "Search"
            toolTip: BluetoothService.discovering ? "Stop searching" : "Search again"
            compact: true
            variant: "ghost"
            onClicked: BluetoothService.setDiscovering(!BluetoothService.discovering)
        }

        EmptyState {
            Layout.fillWidth: true
            visible: BluetoothService.nearby.length === 0
            row: true
            icon: BluetoothService.discovering ? Icons.busy : "󰂯"
            title: BluetoothService.discovering ? "Searching …" : "No devices found"
        }
        Repeater {
            model: ScriptModel { values: BluetoothService.nearby }
            // Not a tab stop: its button does the same.
            ListRow {
                focusOnTab: false
                level: 1
                required property var modelData
                Layout.fillWidth: true
                Layout.leftMargin: -Metrics.settingsCardPadX
                Layout.rightMargin: -Metrics.settingsCardPadX
                icon: BluetoothService.deviceIcon(modelData)
                title: modelData.name || modelData.address
                subtitle: BluetoothService.deviceStatus(modelData) + " · " + modelData.address
                onClicked: BluetoothService.toggleConnection(modelData)
                ShellButton {
                    text: modelData.pairing ? "Pairing …" : "Pair"
                    compact: true
                    variant: "accent"
                    enabledState: !modelData.pairing
                    onClicked: BluetoothService.toggleConnection(modelData)
                }
            }
        }
    }
}
