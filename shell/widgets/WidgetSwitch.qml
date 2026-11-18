import QtQuick
import qs.theme
import qs.shell.components

// The switch a status widget carries beside its glyph (Bluetooth, Wi-Fi):
// the settings' own ShellToggle, at the size a bar's or a notch's row has
// room for (Metrics.widgetSwitchScale), so it reads as the same control.
Item {
    id: root
    property real scaleFactor: 1
    property bool checked: false
    property string accessibleName: ""
    signal toggled(bool value)
    implicitWidth: toggle.implicitWidth * Metrics.widgetSwitchScale * scaleFactor
    implicitHeight: toggle.implicitHeight * Metrics.widgetSwitchScale * scaleFactor
    ShellToggle {
        id: toggle
        focusOnTab: false
        anchors.centerIn: parent
        scale: Metrics.widgetSwitchScale * root.scaleFactor
        checked: root.checked
        accessibleName: root.accessibleName
        onToggled: value => root.toggled(value)
    }
}
