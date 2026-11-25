import QtQuick
import QtQuick.Shapes
import qs.theme

// A battery drawn, not a font glyph, and the one battery of the whole shell
// (BatteryIcon, BatteryWidget). Round 21, the user's choice: square like a
// phone's - a case with small rounded corners in the muted ink, its contact
// on the right, filled from the left to the level in the state's colour, and
// a bolt in the middle while it charges (in the ink that reads on the fill).
// Round 20's pill read as a switch. The fill keeps a sliver down to the lowest
// level, so an almost empty battery is a small red bar, not nothing.
Item {
    id: root
    property real level: 0
    property color fillColor: Colors.text
    property color outlineColor: Colors.mutedText
    property bool charging: false
    property real scaleFactor: 1
    // A tick in the case at this level (0..1), -1 for none: the charge
    // limit where a page has the room to show it (round 24).
    property real mark: -1

    readonly property real caseWidth: Metrics.batteryCapsuleWidth * scaleFactor
    readonly property real caseHeight: Metrics.batteryCapsuleHeight * scaleFactor
    // The case's line grows with the battery: drawn large on the power pages
    // a hairline round a slab read as a switch (round 21).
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
        // Through the case and a little past it, so it still reads when
        // the fill ends at it (held at the limit).
        Rectangle {
            visible: root.mark > 0 && root.mark < 1
            width: root.line * 2
            height: parent.height + root.line * 4
            radius: width / 2
            x: Math.round(fill.inset + fill.room * root.mark - width / 2)
            anchors.verticalCenter: parent.verticalCenter
            color: Colors.text
        }
        // The bolt, over the fill and the empty part alike: the ink that
        // reads on the fill where the fill reaches the middle, the fill's own
        // colour where it does not.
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
    // The contact on the right: a short tab with rounded outer corners.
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
