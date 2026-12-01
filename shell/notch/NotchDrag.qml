import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.theme
import qs.services
import "../../services/notch/NotchLogic.js" as Logic
import "../../services/appearance/EdgeShapeLogic.js" as EdgeShape

// Moving the notch (round 25): SUPER+ALT and a left press on it. Hyprland
// takes the press (hypr/hyprland.lua, `notch dragStart`), so no surface ever
// sees it; this overlay maps on every screen with a notch, the one whose
// notch the pointer is on claims the drag and the others go at once - for
// as long as the drag runs and not a frame longer.
//
// It draws the notch itself while it is dragged - the closed body and its
// strip, a pill off home and attached again where it snaps home - and the
// notch's own surface stands still, out of sight (Notch.qml `dragging`). On
// the drop the place is written once; the notch maps again there (a new
// anchor or zone takes a remap) and says so (NotchService.placeSettled),
// and only then does this copy go: the hand-back happens under it. Moving a
// layer surface by its margin every frame would have asked the compositor
// for a new layout each time; this moves an item.
//
// The drop: the button let go (`notch dragEnd`), or either key let go - the
// release Hyprland misses when the keys go first (pitfall 146) is a key
// release here, the surface holding the keyboard. A click drops it too.
// Escape and a pointer that never arrives put it back. A press beside the
// notch takes it too: it comes to the pointer.
Variants {
    model: NotchService.dragArmed
        ? Quickshell.screens.filter(screen => NotchService.notchScreens.indexOf(screen.name) >= 0) : []

    PanelWindow {
        id: window
        required property var modelData
        readonly property string screenName: modelData.name
        readonly property real screenW: modelData.width

        // The press was on the notch: the pointer's distance from the notch's
        // middle, kept for the whole drag so it does not jump under the hand.
        property bool grabbed: false
        // Dropped, waiting for the notch to stand at the new place.
        property bool handing: false
        // The pointer is not on this screen's notch, or another screen took
        // the drag: this overlay is out of the way.
        property bool declined: false
        readonly property bool mine: NotchService.dragScreen === screenName
        property real grabDx: 0
        property real ghostWidth: 0
        // The copy is drawn from the grab until the overlay goes, at the last
        // place it had: it must not leave before the notch is back.
        property bool ghostShown: false
        property var lastPlace: null

        function begin(x, y) {
            if (grabbed || handing || declined) return
            if (NotchService.dragScreen.length && !mine) { declined = true; return }
            const open = NotchService.expandedRect(screenName)
            const closed = LayoutService.notchRect(screenName)
            const rect = open || closed
            const slack = Metrics.notchExpandedEar
            // No notch on this screen (left out, or hidden by a fullscreen
            // window): nothing to move here.
            if (!closed) { declined = true; return }
            // Pressed on it: it keeps the place under the hand. Anywhere else
            // on the screen (live 01.12.: the press landed 560 px beside the
            // notch, and a strict hit test refused every try) the notch comes
            // to the pointer and goes on from there.
            const onNotch = x >= rect.x - slack && x <= rect.x + rect.width + slack
                && y >= rect.y - slack && y <= rect.y + rect.height + slack
            NotchService.dragScreen = screenName
            NotchService.collapse(screenName)
            const state = NotchService.states[screenName] || null
            ghostWidth = state && state.stripWidth > 0 ? state.stripWidth : closed.width
            grabDx = onNotch ? x - (closed.x + closed.width / 2) : 0
            grabbed = true
            ghostShown = true
            move(x, y)
            // The notch steps out once the copy is on screen.
            coverTimer.restart()
        }
        function move(x, y) {
            // Near a side (and that side free of a dock) it goes there, at
            // the pointer's height; else along the top.
            lastPlace = Logic.dropPlace(x - grabDx, screenW, Metrics.notchHomeSnap, y, modelData.height,
                                        Metrics.notchSideReach, NotchService.blockedSides(screenName))
            NotchService.setDragPlace(screenName, lastPlace)
            idle.restart()
        }
        function finish(drop) {
            if (!grabbed) { if (!handing) release(); return }
            grabbed = false
            const place = NotchService.placeOn(screenName)
            const stored = NotchService.storedPlace(screenName)
            if (!drop || JSON.stringify(place) === JSON.stringify(stored)) { release(); return }
            handing = true
            handBack.restart()
            NotchService.commitPlace(screenName, place)
        }
        // The notch is back: shown under this copy first, the copy gone a
        // frame later.
        function release() {
            grabbed = false
            handing = false
            coverTimer.stop()
            NotchService.setDragCover(screenName, false)
            NotchService.setDragPlace(screenName, null)
            closeTimer.restart()
        }
        Connections {
            target: NotchService
            function onDragEndRequested() { if (window.mine) window.finish(true) }
            function onPlaceSettled(name) { if (window.handing && name === window.screenName) window.release() }
        }
        Timer {
            id: coverTimer
            interval: 50
            onTriggered: if (window.grabbed) NotchService.setDragCover(window.screenName, true)
        }
        // A few frames for the notch to draw itself again before the copy
        // over it goes.
        Timer {
            id: closeTimer
            interval: 100
            onTriggered: {
                window.ghostShown = false
                NotchService.endDrag()
            }
        }
        // Never stuck: no notch taken within a second (the press was not on
        // one), left resting for long, or a notch that never says it settled.
        Timer {
            interval: 1000
            running: true
            onTriggered: if (!NotchService.dragScreen.length) NotchService.endDrag()
                         else window.declined = !window.mine
        }
        Timer { id: idle; interval: 15000; onTriggered: window.finish(false) }
        Timer { id: handBack; interval: 1500; onTriggered: if (window.handing) window.release() }
        Component.onDestruction: {
            NotchService.setDragCover(screenName, false)
            NotchService.setDragPlace(screenName, null)
        }

        screen: modelData
        visible: !declined
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "buchhwin-notch-drag"
        WlrLayershell.layer: WlrLayer.Overlay
        // The keyboard (a key let go drops it, Escape puts it back) only on
        // the screen that has the drag.
        WlrLayershell.keyboardFocus: mine ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: window.finish(false)
            Keys.onReleased: event => {
                if (event.key === Qt.Key_Meta || event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R
                        || event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr)
                    window.finish(true)
            }
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            cursorShape: window.grabbed ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onContainsMouseChanged: if (containsMouse) window.begin(mouseX, mouseY)
            onPositionChanged: mouse => window.grabbed ? window.move(mouse.x, mouse.y) : window.begin(mouse.x, mouse.y)
            onPressed: window.finish(true)
        }

        // ---- the copy of the closed notch ----------------------------------
        // Along the top the closed notch, a pill off home; at a side the tab
        // with its dot. Going from one to the other the one fades into the
        // other where each last stood.
        Item {
            id: ghost
            anchors.fill: parent
            visible: window.ghostShown && place !== null
            readonly property var place: NotchService.dragPlaces[window.screenName] || window.lastPlace
            readonly property bool onSide: !!place && Logic.sideEdge(place.edge)
            property var topPlace: Logic.HOME
            property var sidePlace: null
            onPlaceChanged: {
                if (!place) return
                if (onSide) sidePlace = place
                else topPlace = place
            }

            Item {
                id: topGhost
                anchors.fill: parent
                opacity: ghost.onSide ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                readonly property bool pill: Logic.placedShape(NotchService.shape, ghost.topPlace) === "pill"
                // As the notch draws it: the pill fades in over the outline,
                // which loses its ears and moves down by the pill's margin.
                property real pillProgress: pill ? 1 : 0
                Behavior on pillProgress {
                    enabled: Animations.enabled
                    NumberAnimation { duration: Animations.hover; easing.type: Animations.easing }
                }
                readonly property real bodyHeight: NotchService.bodyHeight
                readonly property real cornerRadius: Logic.collapsedRadius(NotchService.drawnBodyRadius, bodyHeight)
                readonly property real centre: Logic.bodyCentre(ghost.topPlace.offset * window.screenW,
                    window.ghostWidth + (pill ? 0 : Metrics.notchEar * 2), Metrics.notchPillMargin, window.screenW)
                readonly property real bodyTop: Metrics.notchPillMargin * pillProgress
                readonly property var shape: Logic.geometry(centre, window.ghostWidth, bodyHeight,
                                                            Metrics.notchEar * (1 - pillProgress), cornerRadius)

                RectangularShadow {
                    x: topGhost.shape.left
                    y: topGhost.bodyTop
                    width: window.ghostWidth
                    height: topGhost.bodyHeight
                    radius: topGhost.pill ? height / 2 : topGhost.cornerRadius
                    blur: Effects.elevation2Max
                    offset.y: Effects.elevation2Offset
                    color: Qt.alpha(Colors.shadow, Effects.elevation2Opacity)
                }
                Shape {
                    anchors.fill: parent
                    visible: topGhost.pillProgress < 1
                    preferredRendererType: Shape.CurveRenderer
                    transform: Translate { y: topGhost.bodyTop }
                    ShapePath {
                        id: outline
                        readonly property var shape: topGhost.shape
                        fillColor: Colors.notch
                        strokeWidth: -1
                        strokeColor: "transparent"
                        startX: outline.shape.left - outline.shape.ear
                        startY: 0
                        PathArc {
                            x: outline.shape.left; y: outline.shape.ear
                            radiusX: outline.shape.ear; radiusY: outline.shape.ear
                            direction: PathArc.Clockwise
                        }
                        PathLine { x: outline.shape.left; y: outline.shape.bottom - outline.shape.radius }
                        PathArc {
                            x: outline.shape.left + outline.shape.radius; y: outline.shape.bottom
                            radiusX: outline.shape.radius; radiusY: outline.shape.radius
                            direction: PathArc.Counterclockwise
                        }
                        PathLine { x: outline.shape.right - outline.shape.radius; y: outline.shape.bottom }
                        PathArc {
                            x: outline.shape.right; y: outline.shape.bottom - outline.shape.radius
                            radiusX: outline.shape.radius; radiusY: outline.shape.radius
                            direction: PathArc.Counterclockwise
                        }
                        PathLine { x: outline.shape.right; y: outline.shape.ear }
                        PathArc {
                            x: outline.shape.right + outline.shape.ear; y: 0
                            radiusX: outline.shape.ear; radiusY: outline.shape.ear
                            direction: PathArc.Clockwise
                        }
                    }
                }
                Rectangle {
                    visible: topGhost.pillProgress > 0
                    opacity: topGhost.pillProgress
                    x: topGhost.shape.left
                    y: topGhost.bodyTop
                    width: window.ghostWidth
                    height: topGhost.bodyHeight
                    radius: Logic.pillRadius(height, NotchService.drawnBodyRadius, Metrics.notchExpandedRadius, false)
                    color: Colors.notch
                    border.width: Metrics.borderWidth
                    border.color: Colors.notchPillOutline
                }
                NotchStrip {
                    x: topGhost.centre - width / 2
                    y: topGhost.bodyTop + (topGhost.bodyHeight - height) / 2
                    scaleFactor: NotchService.sizeScale
                    // Reports nothing: the notch's own strip does.
                    screenName: ""
                    widgetScreen: window.screenName
                    ownerScreen: window.screenName
                }
            }

            // The tab on a side, as Notch.qml draws it closed.
            Item {
                id: sideGhost
                anchors.fill: parent
                visible: ghost.sidePlace !== null
                opacity: ghost.onSide ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                readonly property string edge: ghost.sidePlace ? ghost.sidePlace.edge : "left"
                readonly property var tab: Logic.sideTab(NotchService.bodyHeight)
                readonly property real centre: Logic.bodyCentre((ghost.sidePlace ? ghost.sidePlace.offset : 0.5) * window.height,
                    tab.length + Metrics.notchEar * 2, Metrics.notchSideMargin, window.height)
                RectangularShadow {
                    x: sideGhost.edge === "left" ? -sideGhost.tab.depth : window.width - sideGhost.tab.depth
                    y: sideGhost.centre - sideGhost.tab.length / 2
                    width: sideGhost.tab.depth * 2
                    height: sideGhost.tab.length
                    radius: sideGhost.tab.depth
                    blur: Effects.elevation2Max
                    offset.x: sideGhost.edge === "left" ? Effects.elevation2Offset : -Effects.elevation2Offset
                    color: Qt.alpha(Colors.shadow, Effects.elevation2Opacity)
                }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        id: sideOutline
                        readonly property var shape: EdgeShape.outline(sideGhost.edge, sideGhost.centre - sideGhost.tab.length / 2,
                            sideGhost.centre + sideGhost.tab.length / 2, sideGhost.tab.depth, Metrics.notchEar,
                            sideGhost.tab.depth, window.width, window.height, true)
                        readonly property var parts: sideOutline.shape.segments
                        fillColor: Colors.notch
                        strokeWidth: -1
                        strokeColor: "transparent"
                        startX: sideOutline.shape.start.x
                        startY: sideOutline.shape.start.y
                        PathArc {
                            x: sideOutline.parts[0].x; y: sideOutline.parts[0].y
                            radiusX: sideOutline.parts[0].radius; radiusY: sideOutline.parts[0].radius
                            direction: sideOutline.parts[0].clockwise ? PathArc.Clockwise : PathArc.Counterclockwise
                        }
                        PathLine { x: sideOutline.parts[1].x; y: sideOutline.parts[1].y }
                        PathArc {
                            x: sideOutline.parts[2].x; y: sideOutline.parts[2].y
                            radiusX: sideOutline.parts[2].radius; radiusY: sideOutline.parts[2].radius
                            direction: sideOutline.parts[2].clockwise ? PathArc.Clockwise : PathArc.Counterclockwise
                        }
                        PathLine { x: sideOutline.parts[3].x; y: sideOutline.parts[3].y }
                        PathArc {
                            x: sideOutline.parts[4].x; y: sideOutline.parts[4].y
                            radiusX: sideOutline.parts[4].radius; radiusY: sideOutline.parts[4].radius
                            direction: sideOutline.parts[4].clockwise ? PathArc.Clockwise : PathArc.Counterclockwise
                        }
                        PathLine { x: sideOutline.parts[5].x; y: sideOutline.parts[5].y }
                        PathArc {
                            x: sideOutline.parts[6].x; y: sideOutline.parts[6].y
                            radiusX: sideOutline.parts[6].radius; radiusY: sideOutline.parts[6].radius
                            direction: sideOutline.parts[6].clockwise ? PathArc.Clockwise : PathArc.Counterclockwise
                        }
                    }
                }
                Rectangle {
                    width: Metrics.notchEdgeDot
                    height: width
                    radius: width / 2
                    x: (sideGhost.edge === "left" ? sideGhost.tab.depth / 2 : window.width - sideGhost.tab.depth / 2) - width / 2
                    y: sideGhost.centre - height / 2
                    color: Colors.accent // style: the tab's one sign, as Notch.qml draws it
                }
            }
        }
    }
}
