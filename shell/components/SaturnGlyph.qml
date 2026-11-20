import QtQuick
import QtQuick.Shapes
import qs.theme
import "../../services/startmenu/StartMenuLogic.js" as Logic

// The fastfetch Saturn as a mark: the planet, and its ring tilted up to the
// right, behind the planet at the top and across its lower half in front -
// traced from config/builtin-profiles/buchhwin/saturn.txt, in the colours
// `ff` gives the logo (Colors.saturnPlanet, saturnRing). Drawn as shapes, not
// letters: at a dock icon's size the logo's 15 rows would be a pixel each. The
// start button wears it (shell/widgets/StartWidget.qml).
//
// The ring is a band that thins towards its tips, and the planet is cut a
// little wider than the band where the front half crosses it
// (StartMenuLogic.saturnGeometry), so ring and planet stay apart in any two
// colours and the ring reads in front.
//
// Shapes with the curve renderer: the paths stay on the GPU and stay sharp at
// any size and scale, and only a new size or colour builds them again.
Item {
    id: root
    property color planetColor: Colors.saturnPlanet
    property color ringColor: Colors.saturnRing
    // A dark or light rim around it all, for a surface that has gone
    // see-through (the dock down to nothing: the mark on the wallpaper).
    property bool halo: false
    property color haloColor: Colors.textHalo

    implicitHeight: Metrics.startGlyphHeight
    implicitWidth: Metrics.startGlyphWidth

    readonly property var geometry: Logic.saturnGeometry(width, height)

    // The band between the two ellipses from `from` degrees through
    // `sweep`: along the outer one, back along the inner one.
    component Band: ShapePath {
        // The Drawing it belongs to.
        property Item d
        property real from: 0
        property real sweep: 180
        fillColor: d.ring
        strokeColor: d.rim > 0 ? d.ring : "transparent"
        strokeWidth: d.rim > 0 ? d.rim * 2 : -1
        joinStyle: ShapePath.RoundJoin
        PathAngleArc {
            centerX: d.g.cx; centerY: d.g.cy
            radiusX: d.g.outerA; radiusY: d.g.outerB
            startAngle: from; sweepAngle: sweep
        }
        PathAngleArc {
            moveToStart: false
            centerX: d.g.cx; centerY: d.g.cy
            radiusX: d.g.innerA; radiusY: d.g.innerB
            startAngle: from + sweep; sweepAngle: -sweep
        }
    }
    // A piece of the planet: its rim from `part.start`, then back along
    // the ellipse that cuts it.
    component Piece: ShapePath {
        property Item d
        property var part
        fillColor: d.planet
        strokeColor: d.rim > 0 ? d.planet : "transparent"
        strokeWidth: d.rim > 0 ? d.rim * 2 : -1
        joinStyle: ShapePath.RoundJoin
        PathAngleArc {
            centerX: d.g.cx; centerY: d.g.cy
            radiusX: d.g.planet; radiusY: d.g.planet
            startAngle: part.start; sweepAngle: part.sweep
        }
        PathAngleArc {
            moveToStart: false
            centerX: d.g.cx; centerY: d.g.cy
            radiusX: part.a; radiusY: part.b
            startAngle: part.edgeStart; sweepAngle: part.edgeSweep
        }
    }

    component Drawing: Shape {
        id: drawing
        // Extra width around every part: the halo's rim.
        property real rim: 0
        property color planet
        property color ring
        property var g
        anchors.fill: parent
        rotation: g.tilt
        preferredRendererType: Shape.CurveRenderer

        // The ring's far half, behind the planet: the top of the ellipses.
        Band { d: drawing; from: 180; sweep: 180 }
        // The planet over it, above and below the front half.
        Piece { d: drawing; part: drawing.g.upper }
        Piece { d: drawing; part: drawing.g.lower }
        // The near half across the planet's lower half, reaching a little
        // over the far half at both tips so the two meet without a seam.
        Band { d: drawing; from: -drawing.g.overlap; sweep: 180 + drawing.g.overlap * 2 }
    }

    // The halo is the whole silhouette: no gap, so the rim does not run into
    // the planet.
    Loader {
        anchors.fill: parent
        active: root.halo
        sourceComponent: Drawing {
            g: Logic.saturnGeometry(root.width, root.height, true)
            rim: Metrics.startGlyphHalo; planet: root.haloColor; ring: root.haloColor
        }
    }
    Drawing { g: root.geometry; planet: root.planetColor; ring: root.ringColor }
}
