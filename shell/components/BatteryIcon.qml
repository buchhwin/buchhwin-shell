import QtQuick
import qs.theme
import qs.services

// The battery as one drawing wherever it is shown (round 21, the user: "das
// Akkusymbol überall einheitlich"): the bar's and the notch's capsule
// (BatteryCapsule) also in the control center, the power pages, the lock
// screen, the notch overview and the battery popup, which drew the font's
// upright battery beside it. `size` is the glyph size it stands in for:
// at Metrics.iconMd it is the bar's capsule. Without a battery the power
// glyph stays, as in the bar.
Item {
    id: root
    property real size: Metrics.iconMd
    // The ink with no state to show, and the case's.
    property color color: Colors.text
    property color outlineColor: Colors.mutedText
    // Charging green (or the accent) and low red, as everywhere; off where
    // the battery sits on a tile that already says its state.
    property bool stateColors: true
    property color chargingColor: Colors.positive
    property color lowColor: Colors.danger
    // The charge limit as a tick in the case (BatteryCapsule.mark), on the
    // power pages; the bar's and the notch's small capsule stay plain.
    property bool showLimit: false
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
        mark: root.showLimit && PowerService.chargeLimit.active ? PowerService.chargeLimit.end / 100 : -1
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
