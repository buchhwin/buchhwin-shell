import QtQuick
import QtQuick.Shapes
import qs.theme

// The shell's one battery, drawn rather than a font glyph. The fill keeps a sliver at the lowest
// level, so an almost empty battery is a small red bar, not nothing.
Item {
    id: root
    property real level: 0
    property color fillColor: Colors.text
    property color outlineColor: Colors.mutedText
    property bool charging: false
    property real scaleFactor: 1

    readonly property real caseWidth: Metrics.batteryCapsuleWidth * scaleFactor
    readonly property real caseHeight: Metrics.batteryCapsuleHeight * scaleFactor
    // The case's line grows with the battery: a hairline round a large slab read as a switch.
    readonly property real line: Math.max(Metrics.borderWidth, Metrics.borderWidth * scaleFactor)
    // Rounded, not round: about a quarter of its height.
    readonly property real caseRadius: Math.max(Metrics.borderWidth * 2, caseHeight * 0.28)
    readonly property real nubWidth: Metrics.batteryGlyphNub * scaleFactor
    implicitWidth: caseWidth + line + nubWidth
    implicitHeight: caseHeight

    Rectangle {
        id: batteryCase
        width: root.caseWidth
        height: root.caseHeight
        radius: root.caseRadius
        color: "transparent"
        border.width: root.line
        border.color: root.outlineColor
        Rectangle {
            id: fill
            readonly property real inset: root.line + Metrics.spaceXxs * Math.max(1, root.scaleFactor)
            readonly property real room: parent.width - inset * 2
            x: inset
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height - inset * 2
            width: root.level > 0 ? Math.max(height, room * Math.min(1, root.level)) : 0
            radius: Math.max(0, root.caseRadius - inset)
            color: root.fillColor
        }
        // The bolt takes the ink that reads on the fill where the fill reaches it, the fill's colour elsewhere.
        Shape {
            id: bolt
            visible: root.charging
            anchors.centerIn: parent
            height: parent.height - fill.inset * 2 + Metrics.spaceXxs * root.scaleFactor
            width: height * 0.62
            preferredRendererType: Shape.CurveRenderer
            readonly property color ink: root.level >= 0.5 ? Colors.textOn(root.fillColor) : root.fillColor
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: bolt.ink
                startX: bolt.width * 0.62; startY: 0
                PathLine { x: 0; y: bolt.height * 0.58 }
                PathLine { x: bolt.width * 0.46; y: bolt.height * 0.58 }
                PathLine { x: bolt.width * 0.34; y: bolt.height }
                PathLine { x: bolt.width; y: bolt.height * 0.4 }
                PathLine { x: bolt.width * 0.54; y: bolt.height * 0.4 }
                PathLine { x: bolt.width * 0.62; y: 0 }
            }
        }
    }
    Rectangle {
        anchors.left: batteryCase.right
        anchors.leftMargin: root.line
        anchors.verticalCenter: batteryCase.verticalCenter
        width: root.nubWidth
        height: root.caseHeight * 0.38
        radius: width / 2
        color: root.outlineColor
    }
}
