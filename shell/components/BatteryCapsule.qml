import QtQuick
import QtQuick.Shapes
import qs.theme

// A battery drawn, not a font glyph (round 20: the thin glyph beside "79%"
// looked bad in the notch): a capsule in the muted ink with its nub, filled
// to the level in the state's colour, and a bolt in front of it while it
// charges. The fill keeps its round start down to the lowest level, so an
// almost empty battery is a red dot, not nothing.
Item {
    id: root
    property real level: 0
    property color fillColor: Colors.text
    property color outlineColor: Colors.mutedText
    property bool charging: false
    property real scaleFactor: 1

    readonly property real caseWidth: Metrics.batteryCapsuleWidth * scaleFactor
    readonly property real caseHeight: Metrics.batteryCapsuleHeight * scaleFactor
    readonly property real boltWidth: charging ? Metrics.batteryBoltWidth * scaleFactor + Metrics.spaceXxs : 0
    // The case's line grows with the capsule (round 21): drawn large on the
    // power pages it was a hairline round a slab, which read as a switch.
    readonly property real line: Math.max(Metrics.borderWidth, Metrics.borderWidth * scaleFactor)
    implicitWidth: boltWidth + caseWidth + Metrics.batteryGlyphNub * scaleFactor
    implicitHeight: caseHeight

    Shape {
        id: bolt
        visible: root.charging
        width: Metrics.batteryBoltWidth * root.scaleFactor
        height: root.caseHeight
        anchors.verticalCenter: parent.verticalCenter
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.fillColor
            startX: bolt.width * 0.62; startY: 0
            PathLine { x: 0; y: bolt.height * 0.58 }
            PathLine { x: bolt.width * 0.46; y: bolt.height * 0.58 }
            PathLine { x: bolt.width * 0.34; y: bolt.height }
            PathLine { x: bolt.width; y: bolt.height * 0.4 }
            PathLine { x: bolt.width * 0.54; y: bolt.height * 0.4 }
            PathLine { x: bolt.width * 0.62; y: 0 }
        }
    }

    Rectangle {
        id: batteryCase
        x: root.boltWidth
        width: root.caseWidth
        height: root.caseHeight
        radius: height / 2
        color: "transparent"
        border.width: root.line
        border.color: root.outlineColor
        Rectangle {
            readonly property real inset: root.line + Metrics.spaceXxs * Math.max(1, root.scaleFactor)
            readonly property real room: parent.width - inset * 2
            x: inset
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height - inset * 2
            width: root.level > 0 ? Math.max(height, room * Math.min(1, root.level)) : 0
            radius: height / 2
            color: root.fillColor
        }
    }
    Rectangle {
        anchors.left: batteryCase.right
        anchors.verticalCenter: batteryCase.verticalCenter
        width: Metrics.batteryGlyphNub * root.scaleFactor
        height: root.caseHeight / 3
        radius: width / 2
        color: root.outlineColor
    }
}
