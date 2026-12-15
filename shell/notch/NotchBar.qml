import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.theme
import qs.services
import qs.shell.bar
import "../../services/notch/NotchLogic.js" as Logic

// The notch grown into a bar (SUPER+R, round 26): the notch made wider on
// both sides at once, as far as what it carries needs and no further - the
// workspaces and what is playing on the left, the tray and the status on the
// right, each opening the popup it opens anywhere else. It keeps the notch's
// form: hanging from the top edge with its ears, or the pill floating below
// it. The notch itself stays where it is and as it is - its clock is the
// bar's, to the pixel - so this surface draws only what lies beside it.
//
// Only while it is out: a window per screen whose band is open
// (NotchService.barShownOn), held until it has closed again (holdBar), and
// made only once that screen's notch stands at home and is drawn there - made
// after it, it is stacked above it, and its two halves reach over the notch's
// ends: black over black, the pill's outline running on round them. The
// input region is the two halves, so the notch keeps its own clicks.
Variants {
    model: LayoutService.loaded ? Quickshell.screens.filter(screen => NotchService.barShownOn(screen.name)
        && (NotchService.barHolds[screen.name] === true || (NotchService.states[screen.name] || {}).home === true)) : []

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
        // Its closed shape as it reports it (Notch.reportPlace).
        readonly property var rect: LayoutService.notchRect(screenName)
        readonly property bool known: rect !== null && rect !== undefined && rect.width > 0
        readonly property bool pill: NotchService.pillOn(screenName)
        readonly property real top: known ? rect.y : 0
        readonly property real bottom: known ? rect.y + rect.height : NotchService.bodyHeight
        readonly property real thickness: bottom - top
        // Attached: the notch's bottom corners and its ears. A pill: round
        // at both ends.
        readonly property real cornerRadius: pill ? thickness / 2
            : Logic.collapsedRadius(NotchService.drawnBodyRadius, NotchService.bodyHeight)
        readonly property real ear: pill ? 0 : Metrics.notchEar
        // Where the halves stop: a little past the attached notch's sides
        // (under its body, so no seam shows), and on a pill where its round
        // ends begin, so the band's own ends and outline take their place.
        readonly property real reach: pill ? cornerRadius : 2
        readonly property real centre: known ? rect.x + rect.width / 2 : screenW / 2
        readonly property real innerLeft: known ? rect.x + reach : centre
        readonly property real innerRight: known ? rect.x + rect.width - reach : centre

        // ---- how wide ---------------------------------------------------------
        // The same on both sides, so the clock stays in the middle of it: as
        // wide as the wider side's content, its gap to the notch and its end.
        readonly property real contentLeft: content.item ? content.item.leftWidth : 0
        readonly property real contentRight: content.item ? content.item.rightWidth : 0
        readonly property real innerGap: Metrics.spaceLg
        readonly property real endPad: Math.max(Metrics.spaceLg, cornerRadius + Metrics.spaceXs)
        readonly property real widest: Math.max(contentLeft, contentRight)
        readonly property real wing: widest > 0 ? widest + innerGap + endPad : 0
        readonly property real edgeMargin: pill ? Metrics.notchPillMargin : ear
        readonly property real outerLeft: known ? Math.max(edgeMargin, rect.x - wing) : centre
        readonly property real outerRight: known ? Math.min(screenW - edgeMargin, rect.x + rect.width + wing) : centre

        // ---- out and back ----------------------------------------------------
        // `open`: the halves spring out to their width; the content fades in
        // as they go and out before they come back (the notch's staging). A
        // band stored open is there at once when the shell starts; only
        // SUPER+R animates (NotchService.barToggledAt).
        readonly property bool wanted: NotchService.barWanted(screenName)
        property bool open: false
        property bool contentShown: false
        property bool instant: true
        readonly property bool animated: Date.now() - NotchService.barToggledAt < 1500
        NotchValue { id: edgeLeft; instant: window.instant
                     to: window.open ? window.outerLeft : window.innerLeft }
        NotchValue { id: edgeRight; instant: window.instant
                     to: window.open ? window.outerRight : window.innerRight }
        // Never inside the notch, whatever a spring's overshoot says.
        readonly property real left: Math.min(edgeLeft.value, innerLeft)
        readonly property real right: Math.max(edgeRight.value, innerRight)
        readonly property bool drawn: active && known && innerLeft - left > 0.5
        // The ends' round corners, never rounder than a half is wide.
        readonly property real endRadius: Math.max(0, Math.min(cornerRadius, innerLeft - left))

        function goOut() {
            closeTimer.stop()
            closeGuard.stop()
            open = true
            contentTimer.restart()
        }
        // The content is built and measured first, unseen, and the window
        // drawn once: sprung out at once, the halves ran on before the
        // surface was on screen and to a width the content had not settled
        // to yet (seen nested: the first frame already wide, then shrinking).
        Timer { id: outTimer; interval: 16; onTriggered: if (window.wanted) window.goOut() }
        function goIn() {
            contentTimer.stop()
            contentShown = false
            closeTimer.restart()
            closeGuard.restart()
        }
        onWantedChanged: if (wanted) outTimer.restart(); else { outTimer.stop(); goIn() }
        Timer { id: contentTimer; interval: Animations.notchContentDelay; onTriggered: window.contentShown = window.wanted }
        Timer {
            id: closeTimer
            interval: Math.round(Animations.notchContentFade * 0.6)
            onTriggered: { window.open = false; Qt.callLater(window.checkClosed) }
        }
        // Back in: the screen is let go, and this window with it.
        function checkClosed() {
            if (open || wanted) return
            if (edgeLeft.value >= innerLeft - 0.5 && edgeRight.value <= innerRight + 0.5) NotchService.holdBar(screenName, false)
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
            outTimer.restart()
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
        implicitHeight: Math.ceil(bottom + Metrics.spaceXl)
        // Over the band the notch keeps (or none): the windows stay put.
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: -1
        WlrLayershell.namespace: "buchhwin-notch-bar"
        WlrLayershell.layer: fullscreenShown ? WlrLayer.Overlay : WlrLayer.Top
        mask: Region {
            item: window.drawn ? bandArea : null
            Region { item: notchArea; intersection: Intersection.Subtract }
        }
        Item { id: bandArea; x: window.left; y: window.top; width: Math.max(0, window.right - window.left); height: window.thickness }
        Item { id: notchArea; x: window.known ? window.rect.x : 0; y: window.top; width: window.known ? window.rect.width : 0; height: window.thickness }

        // ---- the band --------------------------------------------------------
        // Its shadow as the notch casts its own (which steps back meanwhile,
        // Notch.barred): one rounded rectangle, the notch included, masked to
        // what falls outside it. Attached it reaches above the edge, so its
        // square top casts nothing.
        Rectangle {
            id: shadowCaster
            visible: false
            readonly property real lift: window.pill ? 0 : window.cornerRadius
            x: window.left
            y: window.top - lift
            width: Math.max(0, window.right - window.left)
            height: window.thickness + lift
            topLeftRadius: window.pill ? window.endRadius : 0
            topRightRadius: topLeftRadius
            bottomLeftRadius: window.endRadius
            bottomRightRadius: window.endRadius
            color: Colors.shadow
            layer.enabled: window.drawn
        }
        MultiEffect {
            visible: window.drawn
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

        // The two halves, each from its end to the notch. Attached: an ear
        // into the top edge, the round bottom corner, along the bottom and
        // round the notch's own corner (whose cut it fills) up its side. A
        // pill: round at its end, square where it meets the notch's straight
        // middle. `capY` is where the end's top starts: below the ear's
        // arc attached, below the round top corner on a pill.
        Shape {
            anchors.fill: parent
            visible: window.drawn
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                id: leftHalf
                readonly property real r: window.endRadius
                readonly property real inner: window.pill ? 0 : window.cornerRadius
                readonly property real capY: window.top + (window.pill ? r : window.ear)
                fillColor: Colors.notch
                strokeWidth: -1
                strokeColor: "transparent"
                startX: window.pill ? window.left : window.left - window.ear
                startY: window.pill ? leftHalf.capY : window.top
                PathArc {
                    x: window.left; y: leftHalf.capY
                    radiusX: window.pill ? 0 : window.ear; radiusY: radiusX
                    direction: PathArc.Clockwise
                }
                PathLine { x: window.left; y: window.bottom - leftHalf.r }
                PathArc {
                    x: window.left + leftHalf.r; y: window.bottom
                    radiusX: leftHalf.r; radiusY: leftHalf.r
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: window.innerLeft + leftHalf.inner; y: window.bottom }
                PathArc {
                    x: window.innerLeft; y: window.bottom - leftHalf.inner
                    radiusX: leftHalf.inner; radiusY: leftHalf.inner
                    direction: PathArc.Clockwise
                }
                PathLine { x: window.innerLeft; y: window.top }
                PathLine { x: window.pill ? window.left + leftHalf.r : window.left - window.ear; y: window.top }
                PathArc {
                    x: window.pill ? window.left : window.left - window.ear; y: window.pill ? leftHalf.capY : window.top
                    radiusX: window.pill ? leftHalf.r : 0; radiusY: radiusX
                    direction: PathArc.Counterclockwise
                }
            }
            ShapePath {
                id: rightHalf
                readonly property real r: window.endRadius
                readonly property real inner: window.pill ? 0 : window.cornerRadius
                readonly property real capY: window.top + (window.pill ? r : window.ear)
                fillColor: Colors.notch
                strokeWidth: -1
                strokeColor: "transparent"
                startX: window.pill ? window.right : window.right + window.ear
                startY: window.pill ? rightHalf.capY : window.top
                PathArc {
                    x: window.right; y: rightHalf.capY
                    radiusX: window.pill ? 0 : window.ear; radiusY: radiusX
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: window.right; y: window.bottom - rightHalf.r }
                PathArc {
                    x: window.right - rightHalf.r; y: window.bottom
                    radiusX: rightHalf.r; radiusY: rightHalf.r
                    direction: PathArc.Clockwise
                }
                PathLine { x: window.innerRight - rightHalf.inner; y: window.bottom }
                PathArc {
                    x: window.innerRight; y: window.bottom - rightHalf.inner
                    radiusX: rightHalf.inner; radiusY: rightHalf.inner
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: window.innerRight; y: window.top }
                PathLine { x: window.pill ? window.right - rightHalf.r : window.right + window.ear; y: window.top }
                PathArc {
                    x: window.pill ? window.right : window.right + window.ear; y: window.pill ? rightHalf.capY : window.top
                    radiusX: window.pill ? rightHalf.r : 0; radiusY: radiusX
                    direction: PathArc.Clockwise
                }
            }
        }
        // A pill's outline (the look's, notchPillOutline), round the band's
        // ends and on into the notch's own along the top and the bottom.
        Shape {
            anchors.fill: parent
            visible: window.drawn && window.pill && Colors.notchPillOutline.a > 0
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                id: outline
                readonly property real h: Metrics.borderWidth / 2
                readonly property real r: Math.max(0, window.endRadius - h)
                fillColor: "transparent"
                strokeWidth: Metrics.borderWidth
                strokeColor: Colors.notchPillOutline
                startX: window.innerLeft
                startY: window.top + outline.h
                PathLine { x: window.left + outline.h + outline.r; y: window.top + outline.h }
                PathArc {
                    x: window.left + outline.h; y: window.top + outline.h + outline.r
                    radiusX: outline.r; radiusY: outline.r
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: window.left + outline.h; y: window.bottom - outline.h - outline.r }
                PathArc {
                    x: window.left + outline.h + outline.r; y: window.bottom - outline.h
                    radiusX: outline.r; radiusY: outline.r
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: window.innerLeft; y: window.bottom - outline.h }
                PathMove { x: window.innerRight; y: window.top + outline.h }
                PathLine { x: window.right - outline.h - outline.r; y: window.top + outline.h }
                PathArc {
                    x: window.right - outline.h; y: window.top + outline.h + outline.r
                    radiusX: outline.r; radiusY: outline.r
                    direction: PathArc.Clockwise
                }
                PathLine { x: window.right - outline.h; y: window.bottom - outline.h - outline.r }
                PathArc {
                    x: window.right - outline.h - outline.r; y: window.bottom - outline.h
                    radiusX: outline.r; radiusY: outline.r
                    direction: PathArc.Clockwise
                }
                PathLine { x: window.innerRight; y: window.bottom - outline.h }
            }
        }

        // ---- what it carries ---------------------------------------------------
        // Built while the band is out and gone once it is back (nothing at
        // rest); measured first, so the halves spring out to its width.
        // Fixed: the types the notch's strip does not show already, nor a
        // taskbar beside it (NotchLogic.barTypes). Each side's content stands
        // in the middle of its half, as the strip pads its lighter side.
        readonly property var takenTypes: NotchService.collapsedTypes.concat(NotchService.dockDuplicatesOn(screenName, false))
        function itemsOf(side) {
            return Logic.barTypes(side, takenTypes).map(type => ({ type: type, display: Logic.barDisplay(type) }))
        }
        Loader {
            id: content
            active: window.open || window.wanted || opacity > 0
            visible: window.active && window.known
            opacity: window.contentShown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Animations.notchContentFade; easing.type: Animations.easing } }
            width: window.screenW
            height: window.bottom
            sourceComponent: Item {
                readonly property real leftWidth: leftPill.visible ? leftPill.width : 0
                readonly property real rightWidth: rightPill.visible ? rightPill.width : 0
                Item {
                    x: window.left
                    width: Math.max(0, window.innerLeft - window.reach - x)
                    height: window.bottom
                    clip: true
                    Pill {
                        id: leftPill
                        pill: ({ id: "notchBar-left", items: window.itemsOf("left") })
                        screenName: window.screenName
                        surface: "notchBar"
                        flat: true
                        darkInk: true
                        scaleFactor: NotchService.sizeScale
                        barThickness: window.thickness
                        x: window.endPad + (parent.width - window.endPad - window.innerGap - width) / 2
                        y: window.top
                        height: window.thickness
                    }
                }
                Item {
                    x: window.innerRight + window.reach
                    width: Math.max(0, window.right - x)
                    height: window.bottom
                    clip: true
                    Pill {
                        id: rightPill
                        pill: ({ id: "notchBar-right", items: window.itemsOf("right") })
                        screenName: window.screenName
                        surface: "notchBar"
                        flat: true
                        darkInk: true
                        scaleFactor: NotchService.sizeScale
                        barThickness: window.thickness
                        x: window.innerGap + (parent.width - window.endPad - window.innerGap - width) / 2
                        y: window.top
                        height: window.thickness
                    }
                }
            }
        }
    }
}
