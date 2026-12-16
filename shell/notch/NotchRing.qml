import QtQuick
import QtQuick.Shapes
import qs.theme

// A ring on the open notch's pages (round 26, the pages' second look - the
// user: large and visual): a track all the way round and the share `value`
// (0-1) drawn over it from the top, clockwise, with round ends; what it
// holds (a figure, a glyph) is its children, centred. The arc glides to a
// new value at the control pace, nothing moves at rest. Drawn by the curve
// renderer, smooth at any scale without multisampling.
Item {
    id: root
    property real value: 0
    property color color: Colors.notchAccent
    property color trackColor: Colors.notchTrack
    property real thickness: Metrics.notchRingThickness
    // Off for a ring that runs on by itself (the stopwatch's minute), whose
    // wrap back to nought must not glide backwards round the ring.
    property bool glides: true
    default property alias content: centre.data

    implicitWidth: Metrics.notchRing
    implicitHeight: implicitWidth

    readonly property real shown: Math.max(0, Math.min(1, isFinite(value) ? value : 0))
    property real drawn: shown
    Behavior on drawn { enabled: root.glides; NumberAnimation { duration: Animations.move(Animations.control); easing.type: Animations.easing } }

    readonly property real radius: (Math.min(width, height) - thickness) / 2

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.trackColor
            strokeWidth: root.thickness
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.radius
                radiusY: root.radius
                startAngle: 0
                sweepAngle: 360
            }
        }
        ShapePath {
            fillColor: "transparent"
            // Nothing drawn at nought: a round cap alone would be a dot.
            strokeColor: root.drawn > 0.002 ? root.color : "transparent"
            strokeWidth: root.thickness
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.radius
                radiusY: root.radius
                startAngle: -90
                sweepAngle: 360 * root.drawn
            }
        }
    }

    Item {
        id: centre
        anchors.fill: parent
    }
}
