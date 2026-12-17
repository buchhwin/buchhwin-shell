import QtQuick
import qs.theme
import qs.services

// The battery as one drawing everywhere (BatteryCapsule). `size` is the glyph size it stands in for;
// without a battery the power glyph stays.
Item {
    id: root
    property real size: Metrics.iconMd
    property color color: Colors.text
    property color outlineColor: Colors.mutedText
    // Off where the battery sits on a tile that already says its state.
    property bool stateColors: true
    property color chargingColor: Colors.success
    property color lowColor: Colors.danger
    readonly property color ink: !stateColors ? color
        : PowerService.charging ? chargingColor : PowerService.low ? lowColor : color

    implicitWidth: PowerService.hasBattery ? capsule.implicitWidth : plug.implicitWidth
    implicitHeight: PowerService.hasBattery ? capsule.implicitHeight : plug.implicitHeight

    BatteryCapsule {
        id: capsule
        visible: PowerService.hasBattery
        anchors.centerIn: parent
        level: PowerService.percent / 100
        charging: PowerService.charging
        fillColor: root.ink
        outlineColor: root.outlineColor
        scaleFactor: root.size / Metrics.iconMd
    }
    ShellIcon {
        id: plug
        visible: !PowerService.hasBattery
        anchors.centerIn: parent
        glyph: PowerService.icon
        size: root.size
        color: root.ink
    }
}
