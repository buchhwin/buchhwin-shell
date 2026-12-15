import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.theme
import qs.services
import qs.shell.bar
import "../../services/notch/NotchLogic.js" as Logic

// The notch grown into a bar (SUPER+R, round 26): a band across the whole top
// edge that grows out of the notch's sides. The notch itself stays where it
// is and as it is - its clock is the bar's, to the pixel - so this surface
// draws only what lies beside it: the workspaces and what is playing on the
// left, the tray and the status on the right, each opening the popup it
// opens anywhere else.
//
// Only while it is out: a window per screen whose band is open
// (NotchService.barShownOn), held until it has closed again (holdBar). Two
// shapes, one either side of the notch, each reaching a little under the
// notch's body so the two edges never meet in a seam; whichever of the two
// surfaces the compositor stacks on top, black meets black. The input region
// is the two shapes, so the notch keeps its own clicks.
Variants {
    model: LayoutService.loaded ? Quickshell.screens.filter(screen => NotchService.barShownOn(screen.name)) : []

    PanelWindow {
        id: window
        required property var modelData
        readonly property string screenName: modelData.name
        readonly property real screenW: modelData.width
        readonly property bool fullscreenOn: HyprlandService.fullscreenOn(modelData)
        readonly property bool hiddenForFullscreen: NotchService.fullscreen === "hide" && fullscreenOn
        readonly property bool fullscreenShown: NotchService.fullscreen === "show" && fullscreenOn
        readonly property bool active: !hiddenForFullscreen

        // ---- the notch it grows out of --------------------------------------
        // Its closed shape as it reports it (Notch.reportPlace). The hole's
        // sides follow on the notch's own springs, as the body does, so a
        // strip that widens (a timer's chip) widens the gap in step.
        readonly property var rect: LayoutService.notchRect(screenName)
        readonly property bool known: rect !== null && rect !== undefined && rect.width > 0
        readonly property real notchTop: known ? rect.y : 0
        readonly property real bandHeight: known ? rect.y + rect.height : NotchService.bodyHeight
        readonly property bool pill: NotchService.pillOn(screenName)
        // Black under black: the hole is the body less this on its sides
        // and its top, never on its bottom, which both share.
        readonly property real overlap: 2
        NotchValue { id: holeLeft; instant: window.instant; to: window.known ? window.rect.x + window.overlap : window.screenW / 2 }
        NotchValue { id: holeRight; instant: window.instant
                     to: window.known ? window.rect.x + window.rect.width - window.overlap : window.screenW / 2 }
        readonly property real bodyRadius: pill
            ? Logic.pillRadius(known ? rect.height : 0, NotchService.drawnBodyRadius, Metrics.notchExpandedRadius, false)
            : Logic.collapsedRadius(NotchService.drawnBodyRadius, NotchService.bodyHeight)
        readonly property real holeTop: pill ? notchTop + overlap : 0
        readonly property real holeTopRadius: pill ? Math.max(0, bodyRadius - overlap) : 0

        // ---- out and back ----------------------------------------------------
        // `open`: the band reaches the screen's edges; the content fades in
        // after it and out before it goes back (the notch's own staging).
        // A band stored open is there at once when the shell starts; only
        // SUPER+R animates (NotchService.barToggledAt).
        readonly property bool wanted: NotchService.barWanted(screenName)
        property bool open: false
        property bool contentShown: false
        property bool instant: true
        readonly property bool animated: Date.now() - NotchService.barToggledAt < 1500
        NotchValue { id: edgeLeft; instant: window.instant
                     to: window.open ? 0 : (window.known ? window.rect.x + window.overlap : window.screenW / 2) }
        NotchValue { id: edgeRight; instant: window.instant
                     to: window.open ? window.screenW : (window.known ? window.rect.x + window.rect.width - window.overlap : window.screenW / 2) }
        readonly property var span: ({ left: Math.min(edgeLeft.value, holeLeft.value), right: Math.max(edgeRight.value, holeRight.value) })
        // Round at the band's far ends while it grows, square once it meets
        // the screen's own.
        readonly property real leftEndRadius: Math.max(0, Math.min(bodyRadius, span.left, holeLeft.value - span.left))
        readonly property real rightEndRadius: Math.max(0, Math.min(bodyRadius, screenW - span.right, span.right - holeRight.value))

        // A notch that stood elsewhere goes home first (NotchService.shownPlace
        // maps it there): the band grows once it has landed.
        property bool waiting: false
        Connections {
            target: NotchService
            function onPlaceSettled(name) { if (name === window.screenName && window.waiting) window.goOut() }
        }
        Timer { id: waitGuard; interval: 600; onTriggered: if (window.waiting) window.goOut() }
        function goOut() {
            waiting = false
            waitGuard.stop()
            closeTimer.stop()
            closeGuard.stop()
            open = true
            contentTimer.restart()
        }
        function goIn() {
            waiting = false
            waitGuard.stop()
            contentTimer.stop()
            contentShown = false
            closeTimer.restart()
            closeGuard.restart()
        }
        onWantedChanged: wanted ? goOut() : goIn()
        Timer { id: contentTimer; interval: Animations.notchContentDelay; onTriggered: window.contentShown = window.wanted }
        Timer {
            id: closeTimer
            interval: Math.round(Animations.notchContentFade * 0.6)
            onTriggered: { window.open = false; Qt.callLater(window.checkClosed) }
        }
        // Back in: the screen is let go, and this window with it.
        function checkClosed() {
            if (open || wanted) return
            const left = known ? rect.x + overlap : screenW / 2
            const right = known ? rect.x + rect.width - overlap : screenW / 2
            if (edgeLeft.value >= left - 0.5 && edgeRight.value <= right + 0.5) NotchService.holdBar(screenName, false)
        }
        Connections {
            target: edgeLeft
            function onValueChanged() { if (!window.open) Qt.callLater(window.checkClosed) }
        }
        Connections {
            target: edgeRight
            function onValueChanged() { if (!window.open) Qt.callLater(window.checkClosed) }
        }
        // Never stuck half-closed.
        Timer { id: closeGuard; interval: 2000; onTriggered: if (!window.wanted) NotchService.holdBar(window.screenName, false) }

        // The hold is taken and given back a turn later: both run while
        // Variants works out its model, which reads the holds.
        Component.onCompleted: {
            const name = screenName
            Qt.callLater(() => NotchService.holdBar(name, true))
            if (!wanted) { goIn(); return }
            if (!animated) {
                open = true
                contentShown = true
                Qt.callLater(() => { window.instant = false })
                return
            }
            instant = false
            if (!Logic.isHome(NotchService.storedPlace(screenName))) {
                waiting = true
                waitGuard.restart()
            } else {
                Qt.callLater(window.goOut)
            }
        }
        Component.onDestruction: {
            const name = screenName
            Qt.callLater(() => NotchService.holdBar(name, false))
        }

        screen: modelData
        color: "transparent"
        anchors.top: true
        anchors.left: true
        anchors.right: true
        implicitHeight: Math.ceil(bandHeight + Metrics.spaceXl)
        // Over the band the notch keeps (or none): the windows stay put.
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: -1
        WlrLayershell.namespace: "buchhwin-notch-bar"
        WlrLayershell.layer: fullscreenShown ? WlrLayer.Overlay : WlrLayer.Top
        mask: Region {
            item: window.active && window.known ? bandArea : null
            Region { item: holeArea; intersection: Intersection.Subtract }
        }
        Item { id: bandArea; x: window.span.left; width: Math.max(0, window.span.right - window.span.left); height: window.bandHeight }
        Item { id: holeArea; x: holeLeft.value; width: Math.max(0, holeRight.value - holeLeft.value); height: window.bandHeight }

        // ---- the band --------------------------------------------------------
        // Its shadow as the notch casts its own (which steps back meanwhile,
        // Notch.barred): one rectangle the size of the band, the notch
        // included, masked to what falls outside it.
        Rectangle {
            id: shadowCaster
            visible: false
            x: window.span.left
            y: -window.bodyRadius
            width: Math.max(0, window.span.right - window.span.left)
            height: window.bandHeight + window.bodyRadius
            bottomLeftRadius: window.leftEndRadius
            bottomRightRadius: window.rightEndRadius
            color: Colors.shadow
            layer.enabled: window.active && window.known
        }
        MultiEffect {
            visible: window.active && window.known
            source: shadowCaster
            anchors.fill: shadowCaster
            shadowEnabled: true
            shadowColor: Colors.shadow
            blurMax: Effects.elevation2Max
            shadowBlur: Effects.elevation2Blur
            shadowOpacity: Effects.elevation2Opacity
            shadowVerticalOffset: Effects.elevation2Offset
            maskEnabled: true
            maskSource: shadowCaster
            maskInverted: true
        }

        Shape {
            anchors.fill: parent
            visible: window.active && window.known
            preferredRendererType: Shape.CurveRenderer
            // The left half: from the band's far end to the middle of the
            // notch, round the notch's left side (its corners) and back.
            ShapePath {
                id: leftPath
                readonly property real mid: (holeLeft.value + holeRight.value) / 2
                readonly property real rb: Math.min(window.bodyRadius, Math.max(0, window.bandHeight - window.holeTop - window.holeTopRadius))
                fillColor: Colors.notch
                strokeWidth: -1
                strokeColor: "transparent"
                startX: window.span.left
                startY: 0
                PathLine { x: leftPath.mid + 0.5; y: 0 }
                PathLine { x: leftPath.mid + 0.5; y: window.holeTop }
                PathLine { x: holeLeft.value + window.holeTopRadius; y: window.holeTop }
                PathArc {
                    x: holeLeft.value; y: window.holeTop + window.holeTopRadius
                    radiusX: window.holeTopRadius; radiusY: window.holeTopRadius
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: holeLeft.value; y: window.bandHeight - leftPath.rb }
                PathArc {
                    x: holeLeft.value + leftPath.rb; y: window.bandHeight
                    radiusX: leftPath.rb; radiusY: leftPath.rb
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: window.span.left + window.leftEndRadius; y: window.bandHeight }
                PathArc {
                    x: window.span.left; y: window.bandHeight - window.leftEndRadius
                    radiusX: window.leftEndRadius; radiusY: window.leftEndRadius
                    direction: PathArc.Clockwise
                }
                PathLine { x: window.span.left; y: 0 }
            }
            // The right half, mirrored.
            ShapePath {
                id: rightPath
                fillColor: Colors.notch
                strokeWidth: -1
                strokeColor: "transparent"
                startX: window.span.right
                startY: 0
                PathLine { x: leftPath.mid - 0.5; y: 0 }
                PathLine { x: leftPath.mid - 0.5; y: window.holeTop }
                PathLine { x: holeRight.value - window.holeTopRadius; y: window.holeTop }
                PathArc {
                    x: holeRight.value; y: window.holeTop + window.holeTopRadius
                    radiusX: window.holeTopRadius; radiusY: window.holeTopRadius
                    direction: PathArc.Clockwise
                }
                PathLine { x: holeRight.value; y: window.bandHeight - leftPath.rb }
                PathArc {
                    x: holeRight.value - leftPath.rb; y: window.bandHeight
                    radiusX: leftPath.rb; radiusY: leftPath.rb
                    direction: PathArc.Clockwise
                }
                PathLine { x: window.span.right - window.rightEndRadius; y: window.bandHeight }
                PathArc {
                    x: window.span.right; y: window.bandHeight - window.rightEndRadius
                    radiusX: window.rightEndRadius; radiusY: window.rightEndRadius
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: window.span.right; y: 0 }
            }
        }

        // ---- what it carries ---------------------------------------------------
        // Built while the band is out and gone once it is back (nothing at
        // rest). Fixed: the types the notch's strip does not show already,
        // nor a taskbar beside it (NotchLogic.barTypes).
        readonly property var takenTypes: NotchService.collapsedTypes.concat(NotchService.dockDuplicatesOn(screenName, false))
        readonly property real sideMargin: Math.max(Metrics.spaceXl, AppearanceService.screenCornerRadius)
        readonly property real innerGap: Metrics.notchExpandedEar + Metrics.spaceLg
        function itemsOf(side) {
            return Logic.barTypes(side, takenTypes).map(type => ({ type: type, display: Logic.barDisplay(type) }))
        }
        Loader {
            id: content
            active: window.open || opacity > 0
            visible: window.active && window.known
            opacity: window.contentShown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Animations.notchContentFade; easing.type: Animations.easing } }
            width: window.screenW
            height: window.bandHeight
            sourceComponent: Item {
                // Each side clipped to the room beside the notch.
                Item {
                    x: window.sideMargin
                    width: Math.max(0, holeLeft.value - window.innerGap - x)
                    height: window.bandHeight
                    clip: true
                    Pill {
                        pill: ({ id: "notchBar-left", items: window.itemsOf("left") })
                        screenName: window.screenName
                        surface: "notchBar"
                        flat: true
                        darkInk: true
                        scaleFactor: NotchService.sizeScale
                        barThickness: window.bandHeight - window.notchTop
                        y: window.notchTop
                        height: window.bandHeight - window.notchTop
                    }
                }
                Item {
                    x: holeRight.value + window.innerGap
                    width: Math.max(0, window.screenW - window.sideMargin - x)
                    height: window.bandHeight
                    clip: true
                    Pill {
                        pill: ({ id: "notchBar-right", items: window.itemsOf("right") })
                        screenName: window.screenName
                        surface: "notchBar"
                        flat: true
                        darkInk: true
                        scaleFactor: NotchService.sizeScale
                        barThickness: window.bandHeight - window.notchTop
                        x: parent.width - width
                        y: window.notchTop
                        height: window.bandHeight - window.notchTop
                    }
                }
            }
        }
    }
}
