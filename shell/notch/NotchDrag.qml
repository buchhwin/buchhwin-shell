import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.theme
import qs.services
import "../../services/notch/NotchLogic.js" as Logic
import "../../services/appearance/EdgeShapeLogic.js" as EdgeShape

// Moving the notch (round 25): SUPER and the left button pressed on the notch
// (hypr/hyprland.lua decides it was the notch and not a window, `notch
// dragStart`); the drag lasts while both are held. Hyprland takes the press, so no surface ever sees it; this overlay
// maps on every screen with a notch, the one under the pointer takes the drag
// and the others go at once - for as long as the drag runs and not a frame
// longer.
//
// While dragged the notch floats free over the whole screen: a copy drawn
// here, the closed notch as a pill, follows the pointer (pressed on the
// notch it keeps the place under the hand; pressed elsewhere it comes to the
// pointer). Let go it flies to the nearest edge (NotchLogic.dropPlace: the
// top, the left or the right side) and turns into what it is there - a pill
// along the top, the attached notch at home, the half-round tab with its dot
// on a side. The notch's own surface stands still out of sight meanwhile
// (Notch.qml `covered`); the place is written once, on the drop, the notch
// maps again there (a new anchor or zone takes a remap) and says so
// (NotchService.placeSettled), and only once the copy has landed and the
// notch is back does the copy go: the hand-back happens under it.
//
// The drop: the button let go, or SUPER let go first (both told by
// hyprland.lua through NotchService.dragSignalPath), or a second press.
// Escape (also hyprland.lua's) and a pointer that never arrives put it back.
Variants {
    model: NotchService.dragArmed
        ? Quickshell.screens.filter(screen => NotchService.notchScreens.indexOf(screen.name) >= 0) : []

    PanelWindow {
        id: window
        required property var modelData
        readonly property string screenName: modelData.name
        readonly property real screenW: modelData.width
        readonly property real screenH: modelData.height

        property bool grabbed: false
        // Let go: the copy flies to its place, the notch maps there.
        property bool landing: false
        property bool landed: false
        property bool settled: false
        // The pointer is not on this screen, or another screen took the
        // drag: this overlay is out of the way.
        property bool declined: false
        readonly property bool mine: NotchService.dragScreen === screenName
        // The pointer's distance from the notch's middle, kept for the whole
        // drag so it does not jump under the hand.
        property real grabDx: 0
        property real grabDy: 0
        // The closed top notch's width (its strip), and where the copy's
        // middle stands while it floats.
        property real ghostWidth: 0
        property real floatX: 0
        property real floatY: 0
        // Where it lands, once let go (a place), and the copy is drawn.
        property var target: null
        property bool ghostShown: false
        // Picked up: the copy's first frame is the notch as it stands, then
        // it lifts into the floating pill (animated, `lifting`) and from
        // there follows the pointer at once.
        property bool lifted: false
        property bool lifting: false

        function begin(x, y) {
            if (grabbed || landing || declined) return
            if (NotchService.dragScreen.length && !mine) { declined = true; return }
            const closed = LayoutService.notchRect(screenName)
            // No notch on this screen (left out, or hidden by a fullscreen
            // window): nothing to move here.
            if (!closed) { declined = true; return }
            const open = NotchService.expandedRect(screenName)
            const rect = open || closed
            const slack = Metrics.notchExpandedEar
            // Pressed on it: it keeps the place under the hand. Anywhere else
            // on the screen (live 01.12.: the press landed 560 px beside the
            // notch, and a strict hit test refused every try) it comes to the
            // pointer.
            const onNotch = x >= rect.x - slack && x <= rect.x + rect.width + slack
                && y >= rect.y - slack && y <= rect.y + rect.height + slack
            NotchService.dragScreen = screenName
            NotchService.collapse(screenName)
            const state = NotchService.states[screenName] || null
            ghostWidth = state && state.stripWidth > 0 ? state.stripWidth : Metrics.notchMinWidth
            grabDx = onNotch ? x - (closed.x + closed.width / 2) : 0
            grabDy = onNotch ? y - (closed.y + closed.height / 2) : 0
            target = NotchService.storedPlace(screenName)
            landing = false
            lifted = false
            grabbed = true
            ghostShown = true
            liftTimer.restart()
            NotchService.setDragPlace(screenName, target)
            move(x, y)
            // The notch steps out once the copy is on screen.
            coverTimer.restart()
        }
        function move(x, y) {
            floatX = x - grabDx
            floatY = y - grabDy
            idle.restart()
        }
        function finish(drop) {
            if (!grabbed) { if (!landing) release(); return }
            grabbed = false
            const stored = NotchService.storedPlace(screenName)
            target = drop ? Logic.dropPlace(floatX, floatY, screenW, screenH, Metrics.notchHomeSnap,
                                            NotchService.blockedSides(screenName)) : stored
            landing = true
            landed = false
            const moved = JSON.stringify(target) !== JSON.stringify(stored)
            settled = !moved
            landTimer.restart()
            handBack.restart()
            if (moved) NotchService.commitPlace(screenName, target)
        }
        function handOver() {
            if (landing && landed && settled) release()
        }
        // The notch is back: shown under this copy first, the copy gone a
        // few frames later.
        function release() {
            grabbed = false
            landing = false
            coverTimer.stop()
            NotchService.setDragCover(screenName, false)
            NotchService.setDragPlace(screenName, null)
            closeTimer.restart()
        }
        Connections {
            target: NotchService
            function onDragEndRequested() { if (window.mine) window.finish(true) }
            function onDragCancelRequested() { if (window.mine) window.finish(false) }
            function onPlaceSettled(name) {
                if (name !== window.screenName || !window.landing) return
                window.settled = true
                window.handOver()
            }
        }
        Timer {
            id: liftTimer
            interval: 16
            onTriggered: { window.lifting = true; window.lifted = true; liftEnd.restart() }
        }
        Timer { id: liftEnd; interval: Animations.hover; onTriggered: window.lifting = false }
        Timer {
            id: coverTimer
            interval: 50
            onTriggered: if (window.grabbed) NotchService.setDragCover(window.screenName, true)
        }
        Timer {
            id: landTimer
            interval: (Animations.enabled ? Animations.notchMorph : 0) + 30
            onTriggered: { window.landed = true; window.handOver() }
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
        // Never stuck: no notch taken within a second, left resting for long,
        // or a notch that never says it settled.
        Timer {
            interval: 1000
            running: true
            onTriggered: if (!NotchService.dragScreen.length) NotchService.endDrag()
                         else window.declined = !window.mine
        }
        Timer { id: idle; interval: 15000; onTriggered: window.finish(false) }
        Timer { id: handBack; interval: 1500; onTriggered: if (window.landing) window.release() }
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
        // No keyboard: a surface that takes it ends the button's press for
        // Hyprland, and the release bind that drops the notch never fired
        // (probed). SUPER and Escape are hyprland.lua's (`end`, `cancel`).
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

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
        // One body that changes form: floating (a pill at the pointer), a
        // pill along the top, the attached notch at home (its top edge past
        // the screen's, so only its bottom corners round), or the tab on a
        // side (its edge side past the screen's). It moves and morphs between
        // them; the ears of the attached forms fade in as it lands.
        Item {
            id: ghost
            anchors.fill: parent
            visible: window.ghostShown

            readonly property var place: window.target || Logic.HOME
            readonly property bool floating: window.grabbed && window.lifted
            readonly property bool onSide: !floating && Logic.sideEdge(place.edge)
            readonly property bool attached: !floating && !onSide
                && Logic.placedShape(NotchService.shape, place) === "notch"
            readonly property bool leftSide: place.edge === "left"

            readonly property real bodyHeight: NotchService.bodyHeight
            readonly property var tab: Logic.sideTab(bodyHeight)
            readonly property real notchRadius: Logic.collapsedRadius(NotchService.drawnBodyRadius, bodyHeight)
            readonly property real pillRadius: Logic.pillRadius(bodyHeight, NotchService.drawnBodyRadius, Metrics.notchExpandedRadius, false)
            readonly property real tabRadius: Math.min(tab.depth - Metrics.notchEar, tab.length / 2)
            // Where the top notch's middle stands along the top, and the
            // tab's along its side, as Notch.qml clamps them.
            readonly property real topCentre: Logic.bodyCentre(place.offset * window.screenW,
                window.ghostWidth + (attached ? Metrics.notchEar * 2 : 0), Metrics.notchPillMargin, window.screenW)
            readonly property real sideCentre: Logic.bodyCentre(place.offset * window.screenH,
                tab.length + Metrics.notchEar * 2, NotchService.sideMargin, window.screenH)

            // The body's rectangle and radius for the form it is in.
            readonly property real bodyX: floating ? window.floatX - window.ghostWidth / 2
                : onSide ? (leftSide ? -tabRadius : window.screenW - tab.depth)
                : topCentre - window.ghostWidth / 2
            readonly property real bodyY: floating ? window.floatY - bodyHeight / 2
                : onSide ? sideCentre - tab.length / 2
                : attached ? -notchRadius : Metrics.notchPillMargin
            readonly property real bodyW: onSide ? tab.depth + tabRadius : window.ghostWidth
            readonly property real bodyH: onSide ? tab.length : attached ? bodyHeight + notchRadius : bodyHeight
            readonly property real bodyR: onSide ? tabRadius : attached ? notchRadius : pillRadius

            // Following the pointer it hangs on a soft spring (the user: it
            // should swing after a little, sweetly): it trails the hand,
            // leans into the pull and settles with a small overshoot. Full
            // motion only; Reduced and Off follow the pointer at once.
            readonly property bool swings: floating && Animations.motionEnabled
            property real fx: bodyX
            property real fy: bodyY
            Behavior on fx { enabled: ghost.swings; SpringAnimation { spring: 4.2; damping: 0.28; mass: 1; epsilon: 0.2 } }
            Behavior on fy { enabled: ghost.swings; SpringAnimation { spring: 4.2; damping: 0.28; mass: 1; epsilon: 0.2 } }
            // The lean: how far it trails sideways, as a tilt about its middle.
            readonly property real lean: swings ? Math.max(-12, Math.min(12, (bodyX - fx) * 0.12)) : 0
            property real tilt: lean
            Behavior on tilt { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }

            // On the way to its place (and lifting off it) the form glides;
            // floating it is where its spring is.
            readonly property bool glides: (window.landing || window.lifting) && Animations.enabled
            property real x0: floating ? fx : bodyX
            property real y0: floating ? fy : bodyY
            property real w0: bodyW
            property real h0: bodyH
            property real r0: bodyR
            Behavior on x0 { enabled: window.landing && Animations.enabled; NumberAnimation { duration: Animations.notchMorph; easing.type: Animations.easingEnter } }
            Behavior on y0 { enabled: window.landing && Animations.enabled; NumberAnimation { duration: Animations.notchMorph; easing.type: Animations.easingEnter } }
            Behavior on w0 { enabled: ghost.glides; NumberAnimation { duration: Animations.notchMorph; easing.type: Animations.easing } }
            Behavior on h0 { enabled: ghost.glides; NumberAnimation { duration: Animations.notchMorph; easing.type: Animations.easing } }
            Behavior on r0 { enabled: ghost.glides; NumberAnimation { duration: Animations.notchMorph; easing.type: Animations.easing } }

            // The ears and the outline of the attached forms, once there.
            readonly property bool earsShown: window.landing && (attached || onSide)
            property real earsOpacity: earsShown && window.landed ? 1 : 0
            Behavior on earsOpacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }

            // The anchor at the top centre: where it would snap home, shown
            // while it floats near enough to land there.
            readonly property bool overHome: floating && Logic.isHome(Logic.dropPlace(window.floatX, window.floatY,
                window.screenW, window.screenH, Metrics.notchHomeSnap, NotchService.blockedSides(window.screenName)))
            readonly property bool homeAttached: Logic.placedShape(NotchService.shape, Logic.HOME) === "notch"
            Rectangle {
                readonly property real centre: Logic.bodyCentre(window.screenW / 2,
                    window.ghostWidth + (ghost.homeAttached ? Metrics.notchEar * 2 : 0), Metrics.notchPillMargin, window.screenW)
                x: centre - window.ghostWidth / 2
                y: ghost.homeAttached ? -ghost.notchRadius : Metrics.notchPillMargin
                width: window.ghostWidth
                height: ghost.homeAttached ? ghost.bodyHeight + ghost.notchRadius : ghost.bodyHeight
                radius: ghost.homeAttached ? ghost.notchRadius : ghost.pillRadius
                color: Qt.alpha(Colors.notch, 0.35)
                border.width: Metrics.borderWidth
                border.color: Qt.alpha(Colors.notchPillOutline, 0.8)
                opacity: ghost.overHome ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            }

            RectangularShadow {
                transform: Rotation {
                    origin.x: ghost.w0 / 2
                    origin.y: ghost.h0 / 2
                    angle: ghost.tilt
                }
                x: ghost.x0
                y: ghost.y0
                width: Math.max(0, ghost.w0)
                height: Math.max(0, ghost.h0)
                radius: Math.min(ghost.r0, width / 2, height / 2)
                blur: Effects.elevation2Max
                offset.y: ghost.onSide ? 0 : Effects.elevation2Offset
                offset.x: !ghost.onSide ? 0 : ghost.leftSide ? Effects.elevation2Offset : -Effects.elevation2Offset
                color: Qt.alpha(Colors.shadow, Effects.elevation2Opacity)
            }
            Rectangle {
                id: body
                transform: Rotation {
                    origin.x: ghost.w0 / 2
                    origin.y: ghost.h0 / 2
                    angle: ghost.tilt
                }
                x: ghost.x0
                y: ghost.y0
                width: Math.max(0, ghost.w0)
                height: Math.max(0, ghost.h0)
                radius: Math.min(ghost.r0, width / 2, height / 2)
                color: Colors.notch
                border.width: ghost.floating || (!ghost.attached && !ghost.onSide) ? Metrics.borderWidth : 0
                border.color: Colors.notchPillOutline
            }

            // The ears where the attached notch meets the top edge.
            Shape {
                anchors.fill: parent
                visible: ghost.attached && ghost.earsOpacity > 0
                opacity: ghost.earsOpacity
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    id: topOutline
                    readonly property var shape: Logic.geometry(ghost.topCentre, window.ghostWidth, ghost.bodyHeight,
                                                                Metrics.notchEar, ghost.notchRadius)
                    fillColor: Colors.notch
                    strokeWidth: -1
                    strokeColor: "transparent"
                    startX: topOutline.shape.left - topOutline.shape.ear
                    startY: 0
                    PathArc {
                        x: topOutline.shape.left; y: topOutline.shape.ear
                        radiusX: topOutline.shape.ear; radiusY: topOutline.shape.ear
                        direction: PathArc.Clockwise
                    }
                    PathLine { x: topOutline.shape.left; y: topOutline.shape.bottom - topOutline.shape.radius }
                    PathArc {
                        x: topOutline.shape.left + topOutline.shape.radius; y: topOutline.shape.bottom
                        radiusX: topOutline.shape.radius; radiusY: topOutline.shape.radius
                        direction: PathArc.Counterclockwise
                    }
                    PathLine { x: topOutline.shape.right - topOutline.shape.radius; y: topOutline.shape.bottom }
                    PathArc {
                        x: topOutline.shape.right; y: topOutline.shape.bottom - topOutline.shape.radius
                        radiusX: topOutline.shape.radius; radiusY: topOutline.shape.radius
                        direction: PathArc.Counterclockwise
                    }
                    PathLine { x: topOutline.shape.right; y: topOutline.shape.ear }
                    PathArc {
                        x: topOutline.shape.right + topOutline.shape.ear; y: 0
                        radiusX: topOutline.shape.ear; radiusY: topOutline.shape.ear
                        direction: PathArc.Clockwise
                    }
                }
            }
            // The tab's outline with its ears on a side.
            Shape {
                anchors.fill: parent
                visible: ghost.onSide && ghost.earsOpacity > 0
                opacity: ghost.earsOpacity
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    id: sideOutline
                    readonly property var shape: EdgeShape.outline(ghost.place.edge, ghost.sideCentre - ghost.tab.length / 2,
                        ghost.sideCentre + ghost.tab.length / 2, ghost.tab.depth, Metrics.notchEar,
                        ghost.tab.depth, window.width, window.height, true)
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

            // What it carries: the strip, or on a side the dot alone.
            NotchStrip {
                id: ghostStrip
                transform: Rotation {
                    origin.x: body.x + body.width / 2 - ghostStrip.x
                    origin.y: body.y + body.height / 2 - ghostStrip.y
                    angle: ghost.tilt
                }
                x: body.x + (body.width - width) / 2
                y: (ghost.attached ? body.y + ghost.notchRadius : body.y) + (ghost.bodyHeight - height) / 2
                opacity: ghost.onSide ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                visible: opacity > 0
                scaleFactor: NotchService.sizeScale
                // Reports nothing: the notch's own strip does.
                screenName: ""
                widgetScreen: window.screenName
                ownerScreen: window.screenName
            }
            Rectangle {
                opacity: ghost.onSide ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                visible: opacity > 0
                width: Metrics.notchEdgeDot
                height: width
                radius: width / 2
                x: (ghost.leftSide ? body.x + ghost.tabRadius + ghost.tab.depth / 2 : body.x + ghost.tab.depth / 2) - width / 2
                y: body.y + body.height / 2 - height / 2
                color: Colors.accent // style: the tab's one sign, as Notch.qml draws it
            }
        }
    }
}
