import QtQuick
import qs.shell.widgets
import qs.shell.components
import qs.theme
import qs.services
// Bluetooth: its glyph and, beside it, a switch that says and sets whether it is on, drawn
// like Network. A glyph-only cell keeps the glyph; a group shows how many devices are
// connected.
WidgetBase {
    id: root
    icon: BluetoothService.icon
    label: inGroup ? (BluetoothService.connected.length > 1 ? String(BluetoothService.connected.length) : "") : ""
    name: "Bluetooth"
    // Only with an adapter: a glyph that can never turn on is left out.
    hasData: BluetoothService.available
    // What is actually connected, which the switch has no room for.
    detail: BluetoothService.connected.length ? BluetoothService.connected.map(d => d.name).join(", ") : ""
    glyph: inGroup || iconOnly || !BluetoothService.available ? null : switched

    Component {
        id: switched
        Row {
            spacing: Metrics.spaceSm * root.scaleFactor
            ShellIcon {
                anchors.verticalCenter: parent.verticalCenter
                glyph: BluetoothService.icon
                size: Metrics.iconSm * root.scaleFactor
                color: root.iconColor
            }
            WidgetSwitch {
                anchors.verticalCenter: parent.verticalCenter
                scaleFactor: root.scaleFactor
                checked: BluetoothService.enabled
                accessibleName: "Bluetooth"
                onToggled: value => BluetoothService.setEnabled(value)
            }
        }
    }
}
