import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.theme
import qs.services
import "../../services/notch/NotchLogic.js" as NotchLogic
import "NavLogic.js" as Nav
import "PanelPlaceLogic.js" as Place

// An overlay hosting one floating panel card: focus, Escape, click-outside and
// the open/close transition. The surface is the card's size, `stage` the screen.
PanelWindow {
    id: window
    required property string panelId
    property string placement: "top-right"   // top-right, center, top-center, right
    // The height a centred card is placed by (-1: its own); a card that follows
    // its list gives its tallest, so its top stays put.
    property real placeHeight: -1
    property real cardWidth: Metrics.controlCenterWidth
    property real cardHeight: -1               // -1 follows content height
    // Growing up out of something, the card stops below the notch (`topClear`),
    // not at the screen margin.
    property real maxCardHeight: Math.max(0, anchorBottom >= 0 ? anchorBottom - topClear
        : dockAnchored ? screenH - topClear - bottomOffset
        : screenH - (anchorTop >= 0 ? anchorTop : Metrics.screenMargin) - bottomOffset)
    // The room really left below where the card starts, capped by `maxCardHeight`.
    // Not folded into `maxCardHeight`: content sized by it would make a binding loop.
    readonly property real roomBelowTop: dockAnchored ? maxCardHeight
        : Math.max(0, Math.min(screenH - topOffset - bottomOffset, maxCardHeight))
    property color scrimColor: Colors.scrim
    // What a panel's own size may be, for ArrangeLogic.panelBox.
    property var sizeBounds: ({})

    // A panel casts a shadow so it reads as lifted off the desktop; one over a
    // strong scrim (session menu, dialogs) needs a deeper one to stay separate.
    // It is cast once from the settled geometry and transformed during the
    // morph instead of blurred again every frame.
    readonly property bool shadowFromTarget: hasOrigin
    readonly property bool overScrim: scrimColor === Colors.scrimStrong
    readonly property int elevationMax: overScrim ? Effects.elevation3Max : Effects.elevation2Max
    readonly property real elevationBlur: overScrim ? Effects.elevation3Blur : Effects.elevation2Blur
    readonly property real elevationOpacity: overScrim ? Effects.elevation3Opacity : Effects.elevation2Opacity
    readonly property int elevationOffset: overScrim ? Effects.elevation3Offset : Effects.elevation2Offset
    // Opened by a hotkey, top-right panels follow the clock (the notch): below
    // it, centred on it unless it sits in the right third.
    readonly property var clockRect: LayoutService.notchRect(screen ? screen.name : "")
    // How far the notch reaches into this screen, and from which edge.
    readonly property real notchInset: LayoutService.notchInset(screen ? screen.name : "")
    readonly property string notchEdge: LayoutService.notchEdge(screen ? screen.name : "")
    readonly property bool notchAtLeft: notchEdge === "left"
    readonly property bool notchAtRight: notchEdge === "right"
    // A notch's tab on a side is no clock above the panels and takes nothing off the top.
    readonly property bool notchSideHere: NotchService.sideOn(placeScreen)
    readonly property real notchBottom: notchAtLeft || notchAtRight ? -1 : notchInset
    readonly property real clockBottom: clockRect && !notchSideHere ? clockRect.y + clockRect.height + Metrics.spaceSm
        : notchHidden ? Metrics.screenMargin : -1
    // A notch hidden under a fullscreen window reports no rect; the panel still
    // opens centred at the top, where it would be.
    readonly property bool notchHidden: !clockRect && screenW > 0
        && NotchService.onScreen(placeScreen)
    readonly property real clockCentre: clockRect ? clockRect.x + clockRect.width / 2 : notchHidden ? screenW / 2 : -1
    property real topOffset: clockBottom >= 0 || notchBottom >= 0
        ? Math.max(clockBottom, notchBottom >= 0 ? notchBottom + Metrics.spaceSm : -1) : Metrics.panelTopOffset
    // Only the notch: where a panel growing up out of the dock or a widget stops.
    readonly property real topClear: notchBottom >= 0 ? notchBottom + Metrics.spaceSm : Metrics.screenMargin
    // The dock's reach in from each edge: panels are Overlay surfaces that ignore
    // reserved zones. Read only while the dock is on, so a panel never starts its
    // service; the whole edge, as a narrower one would loop via `roomBelowTop`.
    readonly property string placeScreen: screen ? screen.name : ""
    readonly property bool dockOn: SettingsService.value("dock.enabled") === true
    readonly property var dockState: dockOn
        ? ({ position: DockService.position, shown: DockService.shownOn[placeScreen] === true,
             reach: DockService.reachOn[placeScreen] || 0 })
        : null
    // What a panel stays clear of at the bottom: the dock, else the screen margin.
    readonly property real bottomOffset: Place.edgeClear(-1,
        Place.dockReach(dockState, "bottom"), Metrics.spaceSm, Metrics.screenMargin)
    // The same for the sides: a dock there, and the notch's tab on a side.
    readonly property real leftOffset: Place.edgeClear(notchAtLeft ? notchInset : -1,
        Place.dockReach(dockState, "left"), Metrics.spaceSm, Metrics.screenMargin)
    readonly property real rightOffset: Place.edgeClear(notchAtRight ? notchInset : -1,
        Place.dockReach(dockState, "right"), Metrics.spaceSm, Metrics.screenMargin)
    // Out of a pill near a side edge the card may stand as far out as the pill.
    readonly property real outerLeft: Place.outerClear(leftOffset, Metrics.screenMargin, originWidth > 0 ? originX : -1)
    readonly property real outerRight: Place.outerClear(rightOffset, Metrics.screenMargin,
        originWidth > 0 ? screenW - originX - originWidth : -1)
    // Panels opened from a pill are centred below it (screen x in PanelService.args).
    // Kept while closing: PanelService clears its args at once, which would
    // move the card during the animation.
    property var openArgs: ({})
    // The IPC client hands "nan" and "inf" on as numbers.
    function argNumber(name) {
        return openArgs && typeof openArgs[name] === "number" && isFinite(openArgs[name]) ? openArgs[name] : -1
    }
    // In notch mode the clock is the notch, dead centre; `followClock: false`
    // keeps a corner panel in its corner.
    property bool followClock: true
    // The notch's anchor is the clock again.
    readonly property bool notchAnchor: !!(openArgs && openArgs.fromNotch)
    // A panel that stands beside what opened it whatever the notch says.
    property bool outOfNotch: true
    // Beside a thing on a side edge (a side dock), with anchorY for its height.
    readonly property real anchorLeft: argNumber("anchorLeft")
    readonly property real anchorRight: argNumber("anchorRight")
    // Opened from the dock: the panel comes out of it whatever the notch says.
    readonly property bool fromDock: !!(openArgs && openArgs.fromDock)
    readonly property bool dockAnchored: fromDock && (argNumber("anchorX") >= 0 || anchorLeft >= 0 || anchorRight >= 0)
    readonly property real anchorX: argNumber("anchorX") >= 0 && (followClock || !notchAnchor) ? argNumber("anchorX")
        : followClock && placement === "top-right" && clockCentre >= 0 && clockCentre < screenW * 2 / 3
            ? clockCentre : -1
    readonly property real anchorTop: argNumber("anchorTop")
    readonly property real anchorBottom: argNumber("anchorBottom")
    // Beside a thing on a side: centred on this height; the side gives the x.
    readonly property real anchorY: argNumber("anchorY")
    // Panels grow out of what opened them: the notch, or a rect from openArgs.
    readonly property real originX: argNumber("originX")
    readonly property real originY: argNumber("originY")
    readonly property real originWidth: argNumber("originWidth")
    readonly property real originHeight: argNumber("originHeight")
    // The notch reports its collapsed rect, so a hotkey-opened panel grows out of it.
    readonly property var notchOrigin: clockRect
    // Out of the notch: glued to the top edge, centred on the notch, with
    // square top corners and the notch's ears. Opened from the bar: below the item.
    readonly property bool fromBar: !!(openArgs && openArgs.fromBar)
    readonly property bool fromNotch: outOfNotch && !fromDock && !fromBar && NotchService.panelsFromNotch && notchOrigin !== null && notchOrigin !== undefined
        && (placement === "top-right" || placement === "top-center")
    // Out of the notch on a side: the same, turned, glued to that edge.
    readonly property bool sideGlued: fromNotch && notchSideHere
    readonly property bool sideLeft: notchAtLeft
    // Out of a pill: the same grow, but the card starts where the floating
    // pill does, round all round and without ears.
    readonly property bool fromPill: fromNotch && NotchService.pillOn(placeScreen)
    // With panels set to open below the notch, a side tab puts the card beside it.
    readonly property bool fromSide: outOfNotch && !fromDock && notchOrigin !== null && notchOrigin !== undefined
        && !fromNotch && notchSideHere && (placement === "top-right" || placement === "top-center")
    readonly property bool gluedToEdge: fromNotch && !fromPill
    // The card's corners that meet the screen's edge: square.
    readonly property bool squareTopLeft: gluedToEdge && (!sideGlued || sideLeft)
    readonly property bool squareTopRight: gluedToEdge && (!sideGlued || !sideLeft)
    readonly property bool squareBottomLeft: sideGlued && sideLeft
    readonly property bool squareBottomRight: sideGlued && !sideLeft
    readonly property int earSize: Metrics.notchExpandedEar
    // How far the ears reach out beside a card glued to the top edge; a pill has none.
    readonly property real earClear: gluedToEdge && !sideGlued ? earSize : 0
    // The card's colour along its top edge, which the ears continue.
    readonly property color topColor: Colors.panelFor(panelId)
    readonly property bool hasOrigin: Animations.motionEnabled
        && (originWidth > 0 || (notchOrigin !== null && notchOrigin !== undefined))
    // An open notch's expanded shape, taken as this panel opens: the notch
    // stays open under the panel and closes unseen instead of shrinking first.
    property var heldOrigin: null
    // Set just before a close: the rect the card shrinks into instead of the
    // closed notch (NotchService.returnTo).
    property var closeInto: null
    // `heldOrigin` is the bar the notch grew into: the clock flies to its time.
    property bool heldIsBand: false
    readonly property var startOrigin: heldOrigin || notchOrigin
    readonly property real fromX: originWidth > 0 ? originX : startOrigin ? startOrigin.x : 0
    readonly property real fromY: originWidth > 0 ? originY : startOrigin ? startOrigin.y : 0
    readonly property real fromWidth: originWidth > 0 ? originWidth : startOrigin ? startOrigin.width : 0
    readonly property real fromHeight: originWidth > 0 ? originHeight : startOrigin ? startOrigin.height : 0

    // Focused by the panel itself on open; Escape still closes, since the card
    // carries the handler and is an ancestor of the content.
    property Item keyForward: null
    // Tab and arrows move between controls (NavLogic.js) for panels without a
    // form of their own; keys a control uses never get here.
    property bool keyNavigation: false
    function navigateKey(event) {
        if (!keyNavigation) return
        const back = event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))
        const step = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }[event.key]
        let target = null
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
            target = Nav.tabStep(body, body.Window.activeFocusItem, back)
        else if (step)
            target = Nav.arrowStep(body, body.Window.activeFocusItem, step[0], step[1])
        else
            return
        event.accepted = true
        if (!target) return
        if (typeof target.focusInput === "function") target.focusInput(Qt.TabFocusReason)
        else target.forceActiveFocus(Qt.TabFocusReason)
        // The walk finds controls scrolled out of sight too; scroll them in.
        Nav.reveal(target, Metrics.focusRingGap + Metrics.focusRingWidth + Metrics.spaceXs)
    }
    default property alias content: body.data
    readonly property alias card: card

    // ---- a pane beside the card ---------------------------------------------
    // The card can stand out to its left by `sideWidth` (the dashboard's day pane): it grows
    // to the left while its own content stays where it was, and what the content places at a
    // negative x shows there. `sideShown` follows on the in-panel spring. Near the screen's
    // left edge the card moves right as far as the pane needs.
    property real sideWidth: 0
    property real sideShown: sideWidth
    Behavior on sideShown {
        enabled: window.glidesHeight
        SpringMotion { kind: "standard" }
    }
    readonly property bool sideUsed: sideWidth > 0 || sideShown > 0
    // The room the surface keeps for the pane from the panel's open on: a surface that grows
    // to the left moves under a pointer that stands still, and the compositor tells the
    // client nothing until it moves - a second click on the same spot landed a pane's width
    // to the left.
    property real sideReserve: 0
    readonly property real sideRoom: Math.max(sideWidth, sideReserve)
    readonly property real sideClear: sideGlued && sideLeft ? 0 : gluedToEdge ? leftOffset + earSize : leftOffset
    // For content in a Loader, where a bare `progress` is the Loader's own.
    readonly property real openProgress: handedOver ? 0 : progress.value
    // Out of something that stood there the card is there at once; handed
    // over it is gone at once; otherwise it fades with the grow.
    readonly property real cardOpacity: handedOver ? 0 : heldOrigin ? 1 : progress.value
    // Open and done opening: what changes now is a page, not the morph.
    readonly property bool glidesHeight: Animations.motionEnabled && shown
        && progress.armed && progress.target === 1 && progress.value === 1
    readonly property real cardTargetWidth: card.targetWidth
    // Worked out from the request rather than read from the card: reading
    // `card.targetHeight` loops through the content's measurement. -1: none granted.
    readonly property real cardTargetHeight: cardHeight > 0 ? Math.min(cardHeight, maxCardHeight) : -1
    readonly property bool wanted: PanelService.active === panelId
    property bool shown: false
    readonly property bool releasable: !wanted && !shown
    onReleasableChanged: PanelService.reportIdle(panelId, releasable)
    // Set before `shown`, so rows made for this opening know it (Entrance.qml).
    property real openedAt: 0
    signal escapePressed()
    // Returns true when it took the Escape, which then keeps the panel open.
    property var escapeHandler: null

    function requestClose() { PanelService.close(panelId) }
    function escapeKey() {
        if (typeof escapeHandler === "function" && escapeHandler() === true) return
        escapePressed()
        requestClose()
    }
    function focusEntry() {
        if (!keyForward) return
        if (typeof keyForward.focusInput === "function") keyForward.focusInput()
        else keyForward.forceActiveFocus()
    }

    // Placement reads the screen's size, never the window's, which is the card's.
    readonly property real screenW: screen ? screen.width : 0
    readonly property real screenH: screen ? screen.height : 0
    // For a card that changes height while open: a screen-tall surface, as a
    // resize of the mapped surface lets one stale frame through.
    property bool stableSurfaceHeight: false
    // How far past its target an open's easing carries the card, as a share of the way:
    // OutBack (the bouncy preset) peaks at 1.1.
    readonly property real enterOvershoot: Animations.easingEnter === Easing.OutBack ? 0.1 : 0
    // The shadow's blur plus its drop; tooltips under the last row fit in it too.
    readonly property int surfacePad: elevationMax + elevationOffset
    readonly property rect surfaceRect: screenW <= 0 ? Qt.rect(0, 0, screenW, screenH) : heldRect
    // While open the surface only grows: shrinking a mapped surface lets one
    // frame at the old size through. Let go on close or a screen change.
    property rect heldRect
    function holdRect() {
        const r = compactRect, h = heldRect
        if (!shown || h.width <= 0 || h.height <= 0) { heldRect = r; return }
        const x0 = Math.min(h.x, r.x), y0 = Math.min(h.y, r.y)
        const x1 = Math.max(h.x + h.width, r.x + r.width), y1 = Math.max(h.y + h.height, r.y + r.height)
        if (x0 !== h.x || y0 !== h.y || x1 !== h.x + h.width || y1 !== h.y + h.height)
            heldRect = Qt.rect(x0, y0, x1 - x0, y1 - y0)
    }
    onCompactRectChanged: holdRect()
    onShownChanged: {
        holdRect()
        if (shown) return
        endClockFlight()
        PanelService.reportHidden()
    }
    onScreenChanged: heldRect = compactRect
    // Built while already active (a lazy loader): the change handler does not
    // run for a property's initial value.
    Component.onCompleted: {
        holdRect()
        if (wanted) opening()
        PanelService.reportPresent(panelId, true)
        PanelService.setClockFinder(panelId, () => window.clockPlace())
        // Built and not opened (an open dropped meanwhile): idle from the start.
        if (releasable) PanelService.reportIdle(panelId, true)
    }
    Component.onDestruction: {
        endClockFlight()
        PanelService.setClockFinder(panelId, null)
        PanelService.reportIdle(panelId, false)
        PanelService.reportPresent(panelId, false)
    }
    // Origin and target together, so the morph is never cut off.
    readonly property rect compactRect: {
        if (screenW <= 0) return Qt.rect(0, 0, screenW, screenH)
        const r = Place.cardSurface({ x: card.placedX - sideRoom, y: card.placedY, width: card.targetWidth + sideRoom, height: card.targetHeight },
            hasOrigin ? { x: fromX, y: fromY, width: fromWidth, height: fromHeight } : null,
            surfacePad, screenW, screenH, stableSurfaceHeight, enterOvershoot)
        return Qt.rect(r.x, r.y, r.width, r.height)
    }

    // Closing, it stays on the screen it opened on while the next panel opens on another.
    property string openedOn: ""
    screen: wanted || !shown ? PanelService.screen
        : Quickshell.screens.find(item => item.name === openedOn) || PanelService.screen
    visible: shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; left: true }
    margins { top: surfaceRect.y; left: surfaceRect.x }
    implicitWidth: surfaceRect.width
    implicitHeight: surfaceRect.height
    WlrLayershell.namespace: "buchhwin-" + panelId
    WlrLayershell.layer: WlrLayer.Overlay
    // The row it came out of keeps its clicks: left out of the input region, a
    // second click on the same icon reaches it instead of this new surface.
    readonly property var bandWindow: fromBar && openArgs && openArgs.onScreen
        ? (NotchService.barWindows[openArgs.onScreen] || null) : null
    readonly property bool passesOrigin: (fromBar || fromDock) && originWidth > 0 && originHeight > 0
    readonly property bool originColumn: argNumber("anchorY") >= 0
    mask: passesOrigin ? originPass : null
    Region {
        id: originPass
        item: inputAll
        Region { item: originSpot; intersection: Intersection.Subtract }
    }
    Item { id: inputAll; anchors.fill: parent }
    Item {
        id: originSpot
        x: window.originColumn ? window.originX - window.surfaceRect.x : 0
        y: window.originColumn ? 0 : window.originY - window.surfaceRect.y
        width: window.originColumn ? Math.max(0, window.originWidth) : window.surfaceRect.width
        height: window.originColumn ? window.surfaceRect.height : Math.max(0, window.originHeight)
    }
    // Hyprland's focus grab closes the panel on a press on any monitor, without
    // a surface per screen; it needs OnDemand focus, as Exclusive is never cleared.
    readonly property bool grabsOutside: wanted && shown
    WlrLayershell.keyboardFocus: !wanted ? WlrKeyboardFocus.None
        : grabsOutside ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
    // A handover also clears the grab (PanelService.grabCleared); then the
    // panel stays and grabs again one turn later.
    property bool regrab: false
    HyprlandFocusGrab {
        // Opened from the bar: the bar too, so a press on it is a click.
        windows: window.bandWindow ? [window, window.bandWindow] : [window]
        active: window.grabsOutside && !window.regrab
        // A grab let go of (a close, a handover) closes nothing.
        onCleared: {
            if (!PanelService.grabCleared(window.panelId)) return
            window.regrab = true
            Qt.callLater(() => { window.regrab = false })
        }
    }

    onWantedChanged: {
        if (wanted) {
            opening()
        } else {
            // Back into what it came out of: `closeInto`, the bar, else the closed notch.
            const band = !closeInto && fromNotch && screen ? NotchService.bandRect(screen.name) : null
            heldOrigin = closeInto || band
            heldIsBand = band !== null
            closeInto = null
            // A card taken by a panel still waiting for its first frame is let go.
            if (takenFrom.length) { PanelService.releaseCard(takenFrom); takenFrom = "" }
            // For a panel that opens in this one's place (PanelService.takeCard).
            if (shown && fromNotch && screen) {
                PanelService.leaveCard(panelId, screen.name, { x: card.x, y: card.y, width: card.width, height: card.height })
                // The open that takes it runs in this same turn.
                Qt.callLater(leaveSettled)
                return
            }
            progress.target = 0
            closeTimer.restart()
        }
    }
    // Its card was taken by the panel that opened over it: it stands untouched
    // until that panel's first frame is on screen, or neither card shows.
    property bool handedOver: false
    property bool holdingCard: false
    function leaveSettled() {
        if (wanted || holdingCard || handedOver) return
        clockHome()
        progress.target = 0
        closeTimer.restart()
    }
    function letCardGo() {
        if (!holdingCard) return
        holdingCard = false
        holdTimer.stop()
        handedOver = true
        // Its clock goes on in the panel that took the card.
        endClockFlight()
        if (wanted) return
        // Drawn at 0 from here, it keeps its geometry: animating the unseen
        // close costs a layout of all its content every frame.
        closeTimer.restart()
    }
    // Never longer than an open: a panel that does not draw lets it go.
    Timer { id: holdTimer; interval: Animations.popupOpen; onTriggered: window.letCardGo() }
    Connections {
        target: PanelService
        function onCardTaken(id) {
            if (id !== window.panelId) return
            window.holdingCard = true
            holdTimer.restart()
        }
        function onCardReleased(id) { if (id === window.panelId) window.letCardGo() }
    }
    // The panel whose card this one grew out of, until this one's first
    // frame is drawn.
    property string takenFrom: ""
    function opening() {
        // First: where it comes out of (`fromNotch`) is this open's, not the last one's.
        openArgs = PanelService.args
        openedOn = PanelService.screen ? PanelService.screen.name : ""
        // Still on screen and closing: it turns round where it stands.
        const closing = shown && !handedOver
        handedOver = false
        if (holdingCard) { holdingCard = false; holdTimer.stop() }
        // Out of what stands there: another panel's card, else the open notch.
        const left = fromNotch && screen ? PanelService.takeCard(panelId, screen.name) : null
        takenFrom = left ? PanelService.lastTakenFrom : ""
        const turning = closing && !left && Animations.enabled
        if (!turning) {
            // Out of the bar the notch grew into.
            const open = !left && fromNotch && screen ? NotchService.expandedRect(screen.name) : null
            const band = !left && !open && fromNotch && screen ? NotchService.bandRect(screen.name) : null
            heldOrigin = left || open || band
            heldIsBand = band !== null
            progress.armed = false
            progress.value = 0
        }
        openFrames = 0
        openWorstMs = 0
        // The scrim is drawn by ScrimLayer, one for all panels; this only says
        // how deep it should be.
        PanelService.reportScrim(panelId, scrimColor, fromNotch)
        closeTimer.stop()
        openedAt = Date.now()
        shown = true
        progress.target = 1
        // Without animations nothing arms it on a frame, and a target already 1 (a
        // card handed over keeps it) changes nothing.
        if (!Animations.enabled) { progress.armed = true; progress.value = 1 }
        // Turned round, it has been drawn all along: the notch makes way at once.
        else if (turning && fromNotch) PanelService.overNotchDrawn = true
        clockOut()
        Qt.callLater(focusEntry)
    }

    // ---- the clock that travels ---------------------------------------------
    // The notch's clock flies into the panel's own (`clockItem`) as the card
    // grows, and back as it shrinks; the real clocks hide for the flight.
    property Item clockItem: null
    // The clock's own let-through, as it stands at rest.
    property real clockOpacity: Effects.notchClockGlass
    property int clockFlight: 0     // 1 in, -1 home into the notch
    readonly property bool clockFlying: clockFlight !== 0
    property var clockSource: null
    property var clockTarget: null
    property string heldStripClock: ""
    readonly property bool clockTravels: Animations.motionEnabled && fromNotch && originWidth <= 0 && screen !== null
    function clockPlace() {
        const item = clockItem
        if (!item || !item.visible || !shown) return null
        const point = item.mapToItem(overlayLayer, 0, 0)
        return { x: point.x, y: point.y, size: item.pixelSize, color: item.color, weight: item.weight, alpha: clockOpacity }
    }
    function endClockFlight() {
        clockFlight = 0
        if (!wanted) awaitedClock = null
        if (heldStripClock.length) { NotchService.holdClock(heldStripClock, false); heldStripClock = "" }
    }
    function flyClock(direction, from, target, holdStrip) {
        endClockFlight()
        if (!from || typeof target !== "function") return
        clockSource = () => from
        clockTarget = target
        // The strip's time gives way once this surface draws the flying one.
        if (holdStrip) {
            heldStripClock = screen.name
            if (progress.armed) NotchService.holdClock(heldStripClock, true)
        }
        clockFlight = direction
    }
    function clockOut() {
        endClockFlight()
        awaitedClock = null
        if (!clockTravels) return
        const from = takenFrom.length ? PanelService.clockPlace(takenFrom)
            : NotchService.clockPlace(screen.name, heldOrigin && !heldIsBand ? "open" : "strip")
        const fromStrip = !takenFrom.length && (!heldOrigin || heldIsBand)
        // The notch's tab on a side shows no time: nothing to fly from.
        if (fromStrip && notchSideHere) return
        // A clock built with the panel's first open is not there yet: the
        // flight starts when it arrives.
        if (!clockItem) { if (from) awaitedClock = { from: from, strip: fromStrip }; return }
        flyClock(1, from, clockPlace, fromStrip)
    }
    property var awaitedClock: null
    onClockItemChanged: {
        const waiting = awaitedClock
        if (!waiting || !clockItem) return
        awaitedClock = null
        if (wanted && openProgress < 1) flyClock(1, waiting.from, clockPlace, waiting.strip)
    }
    function clockHome() {
        if (!clockTravels || !clockItem || !hasOrigin) { endClockFlight(); return }
        const name = screen.name
        const kind = heldOrigin && !heldIsBand ? "open" : "strip"
        // A side tab shows no time to land on.
        if (kind === "strip" && notchSideHere) { endClockFlight(); return }
        flyClock(-1, clockPlace(), () => NotchService.clockPlace(name, kind), kind === "strip")
    }
    function stepClockFlight() {
        if (clockFlight > 0 && (openProgress >= 1 || !wanted)) endClockFlight()
        // Home: the strip's time returns a frame before this surface goes, or
        // the two surfaces leave a frame with no time at all.
        if (clockFlight < 0 && openProgress <= 0 && heldStripClock.length) {
            NotchService.holdClock(heldStripClock, false)
            heldStripClock = ""
        }
    }

    Connections {
        target: PanelService
        function onArgsChanged() { if (window.wanted) window.openArgs = PanelService.args }
    }

    Timer {
        id: closeTimer
        interval: Animations.popupClose + 20
        onTriggered: if (!window.wanted) window.shown = false
    }

    QtObject {
        id: progress
        property real target: 0
        // Time-based, started on the first frame actually drawn: on the clock
        // alone the surface's round trip eats most of the open; on frames alone
        // the steps are uneven, as the client is not locked to the display.
        property bool armed: false
        // The notch stands aside from that frame on, not before it.
        onArmedChanged: {
            if (armed && progress.target === 1 && window.fromNotch && PanelService.active === window.panelId)
                PanelService.overNotchDrawn = true
            if (armed && window.heldStripClock.length) NotchService.holdClock(window.heldStripClock, true)
            // On screen: the card it grew out of may go now.
            if (armed && window.takenFrom.length) {
                PanelService.releaseCard(window.takenFrom)
                window.takenFrom = ""
            }
        }
        property real value: 0
        // Landed: the frames this open got, also when the last ones came slow.
        onValueChanged: if (value === 1 && target === 1 && window.openFrames > 0)
            PanelService.reportOpenFrames(window.panelId, window.openFrames, window.openWorstMs)
        Behavior on value {
            // Off until the first frame, so nothing runs before it can be drawn.
            enabled: progress.armed && Animations.enabled
            NumberAnimation {
                duration: progress.target > 0 ? Animations.popupOpen : Animations.popupClose
                easing.type: progress.target > 0 ? Animations.easingEnter : Animations.easingExit
            }
        }
        // Closing needs no wait: the surface has been on the screen all along.
        onTargetChanged: if (target === 0 || !Animations.enabled) { armed = true; value = target }
    }

    // How many frames the last open got, readable over IPC (`popup frames`).
    property int openFrames: 0
    // The longest gap between two of them in ms: whether it was drawn evenly.
    property int openWorstMs: 0
    FrameAnimation {
        // Only while something moves: ticking over a still picture wastes a
        // callback per refresh.
        running: Animations.enabled && window.shown
            && (!progress.armed || progress.value !== progress.target)
        onTriggered: {
            if (!progress.armed) {
                progress.armed = true
                progress.value = progress.target
                return
            }
            if (progress.value === progress.target) return
            window.openFrames += 1
            window.openWorstMs = Math.max(window.openWorstMs, Math.round(frameTime * 1000))
        }
    }

    // The screen, moved by the surface's offset, so children use screen coordinates.
    Item {
        id: stage
        x: -window.surfaceRect.x
        y: -window.surfaceRect.y
        width: window.screenW
        height: window.screenH

        MouseArea {
            anchors.fill: parent
            onClicked: window.requestClose()
        }

        // Holds the key focus while nothing in the card wants it; the content is
        // a sibling, so a key inside the card never reaches it.
        Item {
            id: keyScope
            anchors.fill: parent
            focus: window.wanted && !window.keyForward
            Keys.onEscapePressed: window.escapeKey()
            Keys.onPressed: event => window.navigateKey(event)
        }

        // The shadow is cast by an invisible twin of the card, so hovering inside
        // the card does not redraw the blur; while it morphs the twin sits
        // where the card settles and is transformed onto it while it morphs.
        // Loaded only while shown: a few hundred objects a closed panel never draws.
        Loader {
            anchors.fill: parent
            active: window.shown
            sourceComponent: Item {
                Rectangle {
                    id: shadowCaster
                    visible: false
                    x: window.shadowFromTarget ? card.placedX - window.sideWidth : card.x
                    y: window.shadowFromTarget ? card.placedY : card.y
                    width: window.shadowFromTarget ? card.targetWidth + window.sideWidth : card.width
                    height: window.shadowFromTarget ? card.targetHeight : card.height
                    radius: card.radius
                    topLeftRadius: window.squareTopLeft ? 0 : card.radius
                    topRightRadius: window.squareTopRight ? 0 : card.radius
                    bottomLeftRadius: window.squareBottomLeft ? 0 : card.radius
                    bottomRightRadius: window.squareBottomRight ? 0 : card.radius
                    color: Colors.shadow
                    layer.enabled: true
                }
                MultiEffect {
                    source: shadowCaster
                    // The caster's size: the effect's textures must not resize per frame.
                    anchors.fill: shadowCaster
                    opacity: window.cardOpacity
                    shadowEnabled: true
                    shadowColor: Colors.shadow
                    blurMax: window.elevationMax
                    shadowBlur: window.elevationBlur
                    shadowOpacity: window.elevationOpacity
                    shadowVerticalOffset: window.elevationOffset
                    // Masked by the caster, inverted, so the shadow does not darken the
                    // translucent panel; autoPadding stays on or the shadow is clipped.
                    maskEnabled: true
                    maskSource: shadowCaster
                    maskInverted: true
                    // Scale from the top-left, then Translate: `scale` works from the
                    // centre, which the padding moves off the card's.
                    transform: [
                        Scale {
                            origin.x: 0
                            origin.y: 0
                            xScale: window.shadowFromTarget ? card.width / Math.max(1, card.targetWidth + window.sideWidth) : 1
                            yScale: window.shadowFromTarget ? card.height / Math.max(1, card.targetHeight) : 1
                        },
                        Translate {
                            x: window.shadowFromTarget ? card.x - shadowCaster.x : 0
                            y: window.shadowFromTarget ? card.y - shadowCaster.y : 0
                        }
                    ]
                }
            }
        }

        Rectangle {
            id: card
            // A control finds the tooltip layer by walking up its parents; the
            // layer lives on the unclipped overlay.
            readonly property Item toolTipLayer: tips
            // The size and place the panel settles at; the card is smaller while it grows.
            readonly property real targetWidth: Math.min(window.cardWidth, window.screenW - Metrics.screenMargin * 2)
            readonly property real targetHeight: window.cardHeight > 0 ? Math.min(window.cardHeight, window.maxCardHeight)
                : Math.min(body.childrenRect.height + Metrics.panelPadding * 2, window.maxCardHeight)
            // A side dock pushes the panel sideways rather than down. Out of the
            // notch: centred on it, kept inside the screen.
            readonly property real targetX: window.sideGlued
                    ? (window.sideLeft ? 0 : window.screenW - targetWidth)
                : window.fromSide
                    ? Math.max(0, Math.min(window.screenW - targetWidth, window.notchAtLeft
                        ? window.notchOrigin.x + window.notchOrigin.width + Metrics.spaceSm
                        : window.notchOrigin.x - Metrics.spaceSm - targetWidth))
                : window.fromNotch ? Math.max(window.leftOffset + window.earClear,
                    Math.min(window.screenW - targetWidth - window.rightOffset - window.earClear, window.clockCentre - targetWidth / 2))
                : window.dockAnchored
                    ? (window.anchorLeft >= 0 ? Math.max(0, Math.min(window.screenW - targetWidth, window.anchorLeft))
                       : window.anchorRight >= 0 ? Math.max(0, Math.min(window.screenW - targetWidth, window.anchorRight - targetWidth))
                       : Math.max(window.leftOffset, Math.min(window.screenW - targetWidth - window.rightOffset, window.anchorX - targetWidth / 2)))
                : window.placement === "center" ? (window.screenW - targetWidth) / 2
                : window.anchorLeft >= 0 ? Math.max(0, Math.min(window.screenW - targetWidth, window.anchorLeft))
                // Never over a dock on the right.
                : window.anchorRight >= 0 ? Math.max(0, Math.min(window.screenW - targetWidth,
                    Math.min(window.anchorRight, window.screenW - window.rightOffset) - targetWidth))
                : window.anchorY >= 0
                    ? (window.notchAtRight ? Math.max(window.leftOffset, window.screenW - window.rightOffset - targetWidth)
                                         : window.leftOffset)
                : window.anchorX >= 0 && window.placement !== "right"
                    ? Math.max(window.outerLeft, Math.min(window.screenW - targetWidth - window.outerRight, window.anchorX - targetWidth / 2))
                : window.placement === "top-center" ? (window.screenW - targetWidth) / 2
                : window.screenW - targetWidth - window.rightOffset
            // Only this margin moves, never the anchor, which is what a mapped
            // layer surface accepts.
            readonly property real targetY: window.sideGlued
                    ? Math.max(window.earSize, Math.min(window.screenH - targetHeight - window.earSize,
                        window.notchOrigin.y + window.notchOrigin.height / 2 - targetHeight / 2))
                : window.fromSide
                    ? Math.max(Metrics.screenMargin, Math.min(window.screenH - targetHeight - window.bottomOffset,
                        window.notchOrigin.y + window.notchOrigin.height / 2 - targetHeight / 2))
                : window.fromPill ? Math.max(0, window.notchOrigin.y)
                : window.fromNotch ? 0
                : window.dockAnchored && window.anchorBottom >= 0 ? Math.max(window.topClear, window.anchorBottom - targetHeight)
                : window.dockAnchored && window.anchorY >= 0
                    ? Math.max(window.topClear, Math.min(window.screenH - targetHeight - window.bottomOffset, window.anchorY - targetHeight / 2))
                : window.placement === "center" ? (window.screenH - (window.placeHeight > 0
                    ? Math.min(window.placeHeight, window.maxCardHeight) : targetHeight)) / 2
                : window.placement === "right" ? Metrics.screenMargin
                // Centred on the pill that opened it, above a bottom dock.
                : window.anchorY >= 0
                    ? Math.max(Metrics.screenMargin,
                               Math.min(window.screenH - targetHeight - window.bottomOffset, window.anchorY - targetHeight / 2))
                // Standing on the dock, never over it.
                : window.anchorBottom >= 0 ? Math.max(window.topClear,
                    Math.min(window.anchorBottom, window.screenH - window.bottomOffset) - targetHeight)
                : window.anchorTop >= 0 ? Math.min(window.anchorTop, window.screenH - targetHeight - window.bottomOffset)
                : window.topOffset
            // Linear in the eased progress, so the grow follows the fade's curve.
            function grow(from, to) { return window.hasOrigin ? from + (to - from) * progress.value : to }

            // Centred on the interpolated centre, so it widens out of the notch; reads
            // `growing`, not `width`, so the x binding does not depend on itself.
            readonly property real growing: grow(window.fromWidth, targetWidth)
            // A card centred on something (the notch, the screen) is centred with its pane:
            // it moves right by half the pane, so the two stand as one; near the left edge
            // it moves on as far as the pane needs (PanelPlaceLogic.sideX).
            readonly property bool sideCentred: !window.sideGlued && !window.fromSide
                && (window.fromNotch || window.placement === "center" || window.placement === "top-center")
            readonly property real placedX: Place.sideX(targetX, targetWidth, window.sideWidth, sideCentred,
                                                         window.screenW, window.rightOffset + window.earClear, window.sideClear)
            readonly property real placedY: targetY
            // Moved aside for a pane at the screen's edge on the same spring as the pane.
            property real shownX: placedX
            Behavior on shownX {
                enabled: window.glidesHeight && window.sideUsed
                SpringMotion { kind: "standard" }
            }
            // A page change inside an open panel glides to the new height (Full
            // motion, after the open morph); the surface already covers the way.
            property real shownHeight: targetHeight
            Behavior on shownHeight {
                enabled: window.glidesHeight
                SpringMotion { kind: "standard" }
            }
            // The top on the same spring, so a card standing on the dock keeps
            // its bottom edge instead of sliding over it.
            property real shownY: placedY
            Behavior on shownY {
                enabled: window.glidesHeight
                SpringMotion { kind: "standard" }
            }
            // The pane grows with the card out of what opened it, so card and pane widen out
            // of the notch as one; settled, it is the pane's whole width.
            readonly property real sideNow: grow(0, window.sideShown)
            width: growing + sideNow
            height: grow(window.fromHeight, shownHeight)
            x: grow(window.fromX + window.fromWidth / 2, shownX + (targetWidth - window.sideShown) / 2) - width / 2
            y: grow(window.fromY, shownY)
            radius: Metrics.radiusPanel
            // Escape from inside the panel: the card is an ancestor of the content.
            Keys.onEscapePressed: window.escapeKey()
            Keys.onPressed: event => window.navigateKey(event)
            color: "transparent"
            clip: true
            opacity: window.cardOpacity

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                // Out of the notch the top edge is the screen's: square.
                topLeftRadius: window.squareTopLeft ? 0 : parent.radius
                topRightRadius: window.squareTopRight ? 0 : parent.radius
                bottomLeftRadius: window.squareBottomLeft ? 0 : parent.radius
                bottomRightRadius: window.squareBottomRight ? 0 : parent.radius
                // No outline either, like the notch: it would seam into the ears.
                border.width: window.gluedToEdge ? 0 : Metrics.borderWidth
                border.color: Colors.panelBorder
                color: window.topColor
            }
            scale: Animations.motionEnabled && !window.hasOrigin
                ? Effects.hoverScaleFrom + (1 - Effects.hoverScaleFrom) * progress.value : 1
            transform: Translate {
                y: Animations.motionEnabled && !window.hasOrigin ? (1 - progress.value) * -Metrics.spaceSm : 0
            }

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: event => event.accepted = false }

            Item {
                id: body
                // Above optional card backgrounds (PopupPanel backdrop).
                z: 1
                // Not anchors.fill: the content keeps its settled size while the card
                // grows, so no layout runs per frame; centred, so it stands still.
                x: Metrics.panelPadding + card.sideNow + (card.width - card.sideNow - card.targetWidth) / 2
                y: Metrics.panelPadding
                // Out of something that stood there, the content comes up with the grow.
                opacity: window.heldOrigin ? progress.value : 1
                width: Math.max(0, card.targetWidth - Metrics.panelPadding * 2)
                // A stored height gets the granted figure, never `card.targetHeight`,
                // which would loop; otherwise the room, and the card clips.
                height: Math.max(0, (window.cardHeight > 0 ? window.cardTargetHeight : window.maxCardHeight)
                                    - Metrics.panelPadding * 2)
            }
        }

        // The notch's ears: concave cuts joining the card to the screen edge.
        Loader {
            anchors.fill: parent
            active: window.shown && window.gluedToEdge
            sourceComponent: Item {
                Shape {
                    visible: !window.sideGlued
                    x: card.x - window.earSize
                    y: 0
                    width: window.earSize
                    height: window.earSize
                    opacity: window.cardOpacity
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: window.topColor
                        strokeWidth: -1
                        startX: 0; startY: 0
                        PathArc { x: window.earSize; y: window.earSize; radiusX: window.earSize; radiusY: window.earSize; direction: PathArc.Clockwise }
                        PathLine { x: window.earSize; y: 0 }
                    }
                }
                Shape {
                    visible: !window.sideGlued
                    x: card.x + card.width
                    y: 0
                    width: window.earSize
                    height: window.earSize
                    opacity: window.cardOpacity
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: window.topColor
                        strokeWidth: -1
                        startX: 0; startY: window.earSize
                        PathArc { x: window.earSize; y: 0; radiusX: window.earSize; radiusY: window.earSize; direction: PathArc.Clockwise }
                        PathLine { x: 0; y: 0 }
                    }
                }
                // On a side: above and below the card, against the edge.
                Shape {
                    visible: window.sideGlued
                    x: window.sideLeft ? card.x : card.x + card.width - window.earSize
                    y: card.y - window.earSize
                    width: window.earSize
                    height: window.earSize
                    opacity: window.cardOpacity
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: window.topColor
                        strokeWidth: -1
                        startX: window.sideLeft ? 0 : window.earSize; startY: 0
                        PathLine { x: window.sideLeft ? 0 : window.earSize; y: window.earSize }
                        PathLine { x: window.sideLeft ? window.earSize : 0; y: window.earSize }
                        PathArc {
                            x: window.sideLeft ? 0 : window.earSize; y: 0
                            radiusX: window.earSize; radiusY: window.earSize
                            direction: window.sideLeft ? PathArc.Clockwise : PathArc.Counterclockwise
                        }
                    }
                }
                // Below the card: on the left edge the fillet's centre is the
                // ear's far bottom corner, on the right its near one.
                Shape {
                    visible: window.sideGlued
                    x: window.sideLeft ? card.x : card.x + card.width - window.earSize
                    y: card.y + card.height
                    width: window.earSize
                    height: window.earSize
                    opacity: window.cardOpacity
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: window.topColor
                        strokeWidth: -1
                        startX: 0; startY: 0
                        PathLine { x: window.earSize; y: 0 }
                        PathLine { x: window.earSize; y: window.sideLeft ? 0 : window.earSize }
                        PathArc {
                            x: 0; y: window.sideLeft ? window.earSize : 0
                            radiusX: window.earSize; radiusY: window.earSize
                            direction: PathArc.Counterclockwise
                        }
                    }
                }
            }
        }

        // After the card, so tooltips and the flying clock paint above it unclipped.
        Item {
            id: overlayLayer
            anchors.fill: parent
            z: 10

            ToolTipLayer { id: tips; z: 1 }

            // The clock in flight, made for the flight only.
            Loader {
                active: window.clockFlying && window.shown
                sourceComponent: ClockFlight {
                    progress: window.clockFlight > 0 ? window.openProgress : 1 - window.openProgress
                    source: window.clockSource
                    target: window.clockTarget
                    text: NotchLogic.timeText(WallClock.minute, SettingsService.twelveHourClock)
                    onStepped: window.stepClockFlight()
                }
            }
        }
    }
}
