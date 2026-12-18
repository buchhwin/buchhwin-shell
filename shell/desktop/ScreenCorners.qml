import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.services

// Rounds the corners of the screen itself, like a laptop display with a rounded bezel. Two
// click-through strips per screen, along the top and the bottom edge, each as tall as the
// radius, draw the wedges outside the rounded corners at their two ends.
// Two thin strips, not one screen-sized surface (two or three RGBA buffers of some 30 MB
// each per 4K screen, blended into every damaged frame) and not a surface per corner (each
// mapped window costs a render thread, a GL context and a malloc arena). A strip of 3840 x
// 27 pixels is some 400 KB. The namespace stays `buchhwin-screencorners`: the blur-off
// layer rule in hypr/ is keyed on it.
// No corners over a fullscreen window: while one is on a screen's active workspace, that
// screen's two strips are unmapped, and they come back the moment it ends. Any mapped
// Overlay surface keeps Hyprland from handing the screen to the fullscreen window alone
// (measured nested at 4K: 353 ms of Hyprland's GPU time per second with the corners, 207
// without). Unmapped, not transparent: it is the mapped surface that costs.
Variants {
    id: corners
    model: Quickshell.screens

    // Whether a screen shows a fullscreen window: the question the dock and
    // the notch ask too (HyprlandService.fullscreenOn). A property so a test
    // can answer it in the compositor's place.
    property var coveredOn: screen => HyprlandService.fullscreenOn(screen)

    Scope {
        id: screenScope
        required property var modelData
        readonly property int radius: AppearanceService.screenCornerRadius
        // Asked of this scope's own screen, and of nothing the corners set
        // themselves, so mapping or unmapping a strip never changes the answer.
        readonly property bool shown: radius > 0 && !corners.coveredOn(modelData)

        // One wedge, drawn inside a strip: `square` is the square corner of
        // the screen, `from`/`to` the two points on the edges where the arc
        // starts and ends; the arc's centre is the point diagonally opposite
        // the square corner.
        component Wedge: Shape {
            id: wedge
            property point square: Qt.point(0, 0)
            property point from: Qt.point(0, 0)
            property point to: Qt.point(0, 0)
            readonly property int radius: screenScope.radius
            width: radius
            height: radius
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: Colors.screenCorner
                strokeWidth: -1
                startX: wedge.square.x
                startY: wedge.square.y
                PathLine { x: wedge.from.x; y: wedge.from.y }
                PathArc {
                    x: wedge.to.x
                    y: wedge.to.y
                    radiusX: wedge.radius
                    radiusY: wedge.radius
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: wedge.square.x; y: wedge.square.y }
            }
        }

        // One strip: the screen's width, the radius tall, along one edge.
        component CornerStrip: PanelWindow {
            screen: screenScope.modelData
            property bool mapped: screenScope.shown
            visible: mapped
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            implicitHeight: screenScope.radius
            WlrLayershell.namespace: "buchhwin-screencorners"
            // Above the panels and every window; a fullscreen window unmaps
            // them instead (above).
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            // An empty input region: the corners are decoration, never a target.
            mask: Region {}
        }

        // The anchors never change for the life of a surface: a mapped layer
        // surface does not reliably take a new anchor.
        CornerStrip {
            anchors { top: true; left: true; right: true }
            Wedge {
                anchors.left: parent.left
                square: Qt.point(0, 0); from: Qt.point(radius, 0); to: Qt.point(0, radius)
            }
            Wedge {
                anchors.right: parent.right
                square: Qt.point(radius, 0); from: Qt.point(radius, radius); to: Qt.point(0, 0)
            }
        }
        CornerStrip {
            anchors { bottom: true; left: true; right: true }
            Wedge {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                square: Qt.point(radius, radius); from: Qt.point(0, radius); to: Qt.point(radius, 0)
            }
            Wedge {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                square: Qt.point(0, radius); from: Qt.point(0, 0); to: Qt.point(radius, radius)
            }
        }
    }
}
