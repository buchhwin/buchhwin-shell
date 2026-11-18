import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.services
import "../../services/desktop/HotCornerLogic.js" as Hot

// Rounds the corners of the screen itself, like a laptop display with a
// rounded bezel. Two click-through strips per screen, one along the top edge
// and one along the bottom, each as tall as the radius, draw the wedges that
// lie outside the rounded corners at their two ends; everything else keeps
// its own shape.
//
// Two thin strips, not one surface the size of the screen: a transparent
// overlay over a whole 4K display is two or three RGBA buffers of some 30 MB
// each, per screen, and the compositor blends the whole of it into every
// damaged frame - under a fullscreen window that is every frame - for four
// corners of sixteen pixels. And two strips, not a surface per corner: every
// mapped window costs the shell a render thread, its GL context with Mesa's
// threads and a malloc arena (testing.md pitfall 50), and four corners were
// four of the seven windows of a single screen. A strip of 3840 x 27 pixels is
// some 400 KB. The namespace stays `buchhwin-screencorners`: the blur-off
// layer rule in hypr/ is keyed on it.
//
// No corners over a fullscreen window: while one is on a screen's active
// workspace, that screen's two strips are unmapped, and they come back the
// moment it ends - the window leaves fullscreen or closes, the workspace
// changes, the screen goes. Any mapped Overlay surface keeps Hyprland from
// handing the screen to the fullscreen window alone, so it composites the
// whole screen in every frame instead: measured nested on a 4K screen at 1.5
// with a fullscreen client, 353 ms of Hyprland's GPU time per second with the
// corners and 207 without. Unmapped, not transparent: it is the mapped
// surface that costs, and an unmapped strip gives back its render thread too.
//
// The bottom strip also holds the hot corner (round 21): a square of
// Metrics.hotCornerSize at its right end takes the pointer, and resting there
// opens the control center in that corner (HotCornerLogic). No window of its
// own for it - the strip is there anyway - and nothing runs while the pointer
// is elsewhere: a hover starts a one-shot timer, leaving stops it.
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
        // The hot corner: on in Settings and an outer corner of the layout -
        // between two screens the pointer goes on instead of stopping. The
        // bottom strip is there for it even with the rounding off.
        readonly property bool hot: SettingsService.value("desktop.hotCorner") === true
            && Hot.outerCorner(modelData, Quickshell.screens)
        readonly property bool bottomShown: (radius > 0 || hot) && !corners.coveredOn(modelData)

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
            id: bottomStrip
            anchors { bottom: true; left: true; right: true }
            mapped: screenScope.bottomShown
            implicitHeight: Math.max(screenScope.radius, screenScope.hot ? Metrics.hotCornerSize : 0)
            // Input only in the hot corner's square, and none without it.
            mask: screenScope.hot ? hotRegion : noInput
            property Region noInput: Region {}
            property Region hotRegion: Region { item: hotArea }
            // Set once a dwell opened the panel; the pointer has to leave the
            // corner before it can open again, or closing the panel with the
            // pointer still there would open it straight away.
            property bool armed: true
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
            Item {
                id: hotArea
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: Metrics.hotCornerSize
                height: Metrics.hotCornerSize
            }
            // On the whole surface, the mask keeping it to the square: a
            // handler on the small item alone never saw the pointer (the
            // notch's strip, testing.md pitfall 100).
            Item {
                anchors.fill: parent
                HoverHandler {
                    id: cornerHover
                    enabled: screenScope.hot
                    onHoveredChanged: {
                        if (hovered) { dwell.restart(); return }
                        dwell.stop()
                        bottomStrip.armed = true
                    }
                }
                // A click into the corner is a target, not a dead spot
                // (round 22, HotCornerLogic.tapOpens).
                TapHandler {
                    enabled: screenScope.hot
                    acceptedButtons: Qt.LeftButton
                    onTapped: {
                        if (!Hot.tapOpens({ enabled: screenScope.hot, panelOpen: PanelService.active.length > 0,
                                            editing: LayoutService.editMode,
                                            fullscreen: corners.coveredOn(screenScope.modelData),
                                            sinceClose: Date.now() - bottomStrip.closedAt }))
                            return
                        dwell.stop()
                        bottomStrip.openPanel()
                    }
                }
            }
            // When the last panel went: the press that ends a panel's grab
            // reaches the corner right after (tapOpens). Written on a close
            // only, which is rare.
            property real closedAt: 0
            Connections {
                target: PanelService
                enabled: screenScope.hot
                function onActiveChanged() { if (!PanelService.active.length) bottomStrip.closedAt = Date.now() }
            }
            function openPanel() {
                bottomStrip.armed = false
                const screen = screenScope.modelData
                PanelService.open("controlCenter", Hot.openArgs(screen.name, screen.width, screen.height,
                                                                Metrics.hotCornerSize, Metrics.screenMargin))
            }
            Timer {
                id: dwell
                interval: Animations.hotCornerDelay
                onTriggered: {
                    if (!Hot.mayOpen({ enabled: screenScope.hot, hovered: cornerHover.hovered, armed: bottomStrip.armed,
                                       panelOpen: PanelService.active.length > 0, editing: LayoutService.editMode,
                                       fullscreen: corners.coveredOn(screenScope.modelData) }))
                        return
                    bottomStrip.openPanel()
                }
            }
        }
    }
}
