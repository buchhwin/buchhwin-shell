import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.theme
import qs.services
import "../../services/arrange/ArrangeLogic.js" as Arrange
import "../../services/dock/DockLogic.js" as DockLogic
import "../../services/notch/NotchLogic.js" as NotchLogic
import "NavLogic.js" as Nav
import "PanelPlaceLogic.js" as Place

// An overlay hosting one floating panel card. Handles focus, scrim, Escape,
// click-outside and the open/close transition.
//
// **The surface is the size of the card, not of the screen** (`compactSurface`,
// 2026-10-13). It used to be a full-screen Overlay surface per open: on a 4K
// output a 3840x2160 buffer allocated, configured and blended for a card of a
// few hundred pixels, and the first frames of every open paid for it. Now it
// covers the card where it settles, what it grows out of, and the shadow's
// reach, and it follows those with margins. Everything inside still works in
// screen coordinates: `stage` is a screen-sized item moved by the surface's
// own offset, so the placement below did not have to change. A click beside
// the card lands on the scrim (ScrimLayer), which closes the panel.
PanelWindow {
    id: window
    required property string panelId
    property string placement: "top-right"   // top-right, center, top-center, right
    // The height a centred card is placed by (-1: its own). A card whose
    // height follows what it lists (the simple launcher) gives its tallest
    // here, so it keeps its top and changes at its bottom.
    property real placeHeight: -1
    property real cardWidth: Metrics.controlCenterWidth
    property real cardHeight: -1               // -1 follows content height
    // The most the card may be. Growing up out of something (a widget in the
    // lower half, the dock's bell) it stops below the bar or the notch
    // (`topClear`) rather than at the screen margin, where a tall one covered
    // a top bar's end; beside a side dock it keeps clear of both.
    property real maxCardHeight: Math.max(0, anchorBottom >= 0 ? anchorBottom - topClear
        : dockAnchored ? screenH - topClear - bottomOffset
        : screenH - (anchorTop >= 0 ? anchorTop : Metrics.screenMargin) - bottomOffset)
    // What is really left below where the card starts, which without an anchor
    // is `topOffset` (under the notch or the bar) rather than the screen edge.
    // `maxCardHeight` measures from the edge and so promises more room than
    // there is; a panel that fills its budget runs past the bottom of the
    // screen and clips its last rows away with no way to reach them.
    //
    // This is not folded into `maxCardHeight` on purpose. Doing that clamps
    // every panel for the first time, and at least one of them has content
    // whose size follows the body height - which turns the clamp into a
    // binding loop on `targetHeight`. Panels that need the honest figure ask
    // for it; fixing the rest is its own piece of work.
    //
    // It is never more than the card may be, though: out of the dock the card
    // was capped at the room above the dock while a list sized by this figure
    // took the room below the bar, and its last rows were cut off with no
    // way to scroll to them. Out of the dock it is the
    // card's own bound - the card starts where that room starts.
    readonly property real roomBelowTop: dockAnchored ? maxCardHeight
        : Math.max(0, Math.min(screenH - topOffset - bottomOffset, maxCardHeight))
    property color scrimColor: Colors.scrim
    // A panel the user may resize, by a grip on the bottom-left corner of its
    // card. The panel says what it may be resized to (`sizeBounds`), when the
    // grip is reachable (`gripShown`) and where the result is kept (`resized`);
    // everything else is here, because the control center and the dashboard had
    // a copy of it each and the two had already drifted apart in their
    // comments.
    //
    // While the grip is pulled the card takes the size under the hand, so the
    // panel resizes live; the release is only when it is written down.
    property bool resizable: false
    property bool gripShown: false
    property var sizeBounds: ({})
    property bool sizing: false
    property real dragWidth: 0
    property real dragHeight: 0
    signal resized(real width, real height)

    property bool dismissOnOutsideClick: true
    property bool showCard: true
    // A panel casts a shadow so it reads as lifted off the desktop; one over a
    // strong scrim (session menu, dialogs) needs a deeper one to stay separate.
    property bool shadow: true
    // Cast from the geometry the card settles at and transformed onto the
    // card while it morphs, instead of blurred again on every frame of the
    // morph; the caster below has the whole of it. `false` is the way back to
    // the per-frame shadow. Only a panel that grows out of an origin morphs.
    property bool staticShadow: true
    readonly property bool shadowFromTarget: staticShadow && hasOrigin
    readonly property bool overScrim: scrimColor === Colors.scrimStrong
    readonly property int elevationMax: overScrim ? Effects.elevation3Max : Effects.elevation2Max
    readonly property real elevationBlur: overScrim ? Effects.elevation3Blur : Effects.elevation2Blur
    readonly property real elevationOpacity: overScrim ? Effects.elevation3Opacity : Effects.elevation2Opacity
    readonly property int elevationOffset: overScrim ? Effects.elevation3Offset : Effects.elevation2Offset
    // Panels open next to what opened them: centred below a pill or widget
    // (anchorX/anchorTop), above a widget in the lower half (anchorBottom).
    // Opened by a hotkey, top-right panels follow the desktop clock: below it,
    // centred on it unless it sits in the right third, and below the pill bar.
    readonly property var clockRect: LayoutService.clockRect(screen ? screen.name : "")
    // How far the bar reaches into this screen, and from which edge. A bar at
    // the bottom keeps a panel off the bottom of the screen instead of off the
    // top, so the one number turns into one of two offsets.
    readonly property real barInset: LayoutService.barBottom(screen ? screen.name : "")
    readonly property string barEdge: LayoutService.barEdge(screen ? screen.name : "")
    readonly property bool barAtBottom: barEdge === "bottom"
    readonly property bool barAtLeft: barEdge === "left"
    readonly property bool barAtRight: barEdge === "right"
    readonly property bool barVertical: barAtLeft || barAtRight
    // A vertical bar takes nothing off the top, so the panel's top offset
    // stops pretending it does.
    readonly property real barBottom: barAtBottom || barVertical ? -1 : barInset
    // A notch's tab on a side is no clock above the panels (round 25).
    readonly property bool notchSideHere: LayoutService.notchShown && NotchService.sideOn(placeScreen)
    readonly property real clockBottom: clockRect && !notchSideHere ? clockRect.y + clockRect.height + Metrics.spaceSm
        : notchHidden ? Metrics.screenMargin : -1
    // A notch hidden under a fullscreen window reports no rect; the panel
    // still opens where it would be - centred at the top - rather than in the
    // corner a desktop without a clock gets (round 20). A screen that
    // `notch.screens` leaves out reports none either, and is a screen without
    // a notch, not one with a hidden notch (round 22).
    readonly property bool notchHidden: !clockRect && LayoutService.notchShown && screenW > 0
        && NotchService.onScreen(placeScreen)
    readonly property real clockCentre: clockRect ? clockRect.x + clockRect.width / 2 : notchHidden ? screenW / 2 : -1
    property real topOffset: clockBottom >= 0 || barBottom >= 0
        ? Math.max(clockBottom, barBottom >= 0 ? barBottom + Metrics.spaceSm : -1) : Metrics.panelTopOffset
    // What every panel keeps clear of at the top, whatever opened it: the bar
    // there or the notch. Less than `topOffset`, which also starts a panel
    // without an anchor under a desktop clock; this is only where a panel
    // growing up out of the dock or a widget has to stop.
    readonly property real topClear: barBottom >= 0 ? barBottom + Metrics.spaceSm : Metrics.screenMargin
    // The dock, while it is on: how far it reaches in from each edge of this
    // screen while it is shown. Panels are Overlay surfaces that ignore every
    // reserved zone, so the taskbar's zone kept nothing off it - the
    // notification center ran down over the taskbar and hid the bell that
    // opens it. Read only while the dock is on, so a panel
    // never starts the dock's service (pitfall 101). The whole edge, not
    // only where the dock's body runs (the popups ask that): where the card
    // stands along the edge follows its width, and the resizable panels'
    // width follows `roomBelowTop` - a binding loop.
    readonly property string placeScreen: screen ? screen.name : ""
    readonly property bool dockOn: SettingsService.value("dock.enabled") === true
    readonly property var dockState: dockOn
        ? ({ position: DockService.position, shown: DockService.shownOn[placeScreen] === true,
             reach: DockService.reachOn[placeScreen] || 0 })
        : null
    // What a panel has to stay clear of at the bottom: the bar when it is
    // there and the dock beyond it, otherwise the screen margin every panel
    // already keeps.
    readonly property real bottomOffset: Place.edgeClear(barAtBottom ? barInset : -1,
        Place.dockReach(dockState, "bottom"), Metrics.spaceSm, Metrics.screenMargin)
    // The same pair for a bar (and a dock) that runs down one side. `under`
    // and `above` have a twin in `beside`, and so does this.
    readonly property real leftOffset: Place.edgeClear(barAtLeft ? barInset : -1,
        Place.dockReach(dockState, "left"), Metrics.spaceSm, Metrics.screenMargin)
    readonly property real rightOffset: Place.edgeClear(barAtRight ? barInset : -1,
        Place.dockReach(dockState, "right"), Metrics.spaceSm, Metrics.screenMargin)
    // Out of a pill near a side edge the card may stand as far out as the
    // pill does, so the two outer edges line up (PanelPlaceLogic.outerClear).
    readonly property real outerLeft: Place.outerClear(leftOffset, Metrics.screenMargin, originWidth > 0 ? originX : -1)
    readonly property real outerRight: Place.outerClear(rightOffset, Metrics.screenMargin,
        originWidth > 0 ? screenW - originX - originWidth : -1)
    // Panels opened from a pill are centred below it (screen x in PanelService.args).
    // The arguments are kept while closing: PanelService clears them at once,
    // which would move the card to its default place during the animation.
    property var openArgs: ({})
    // A NaN or an infinity is no number here either: the IPC client hands
    // "nan" and "inf" on as numbers, and a NaN origin kept the morph at NaN
    // for the whole open.
    function argNumber(name) {
        return openArgs && typeof openArgs[name] === "number" && isFinite(openArgs[name]) ? openArgs[name] : -1
    }
    // Opened by a key or over IPC, a panel whose widget the dock always shows
    // comes out of that widget, as a click on it would: Super+N above the
    // taskbar's bell, Super+O above its status group, not under a desktop
    // clock a screen away from them. Only while the dock is
    // always there (a hidden one would open the panel out of nothing) and
    // only when nothing else placed the panel. The widgets per panel are
    // PanelPlaceLogic.DOCK_ITEMS; a panel may name its own. The anchor is the
    // click's own (Pill.qml): the gap measured off the dock's body, not off
    // the item inside it.
    property var dockItems: Place.dockItems(panelId)
    function placedArgs(args) {
        if (!dockOn || !dockItems.length || Place.placed(args)
            || SettingsService.value("dock.visibility") !== "always") return args
        const name = PanelService.screen ? PanelService.screen.name : ""
        const rect = Place.firstRect(dockItems, type => LayoutService.dockItemRect(name, type))
        if (!rect) return args
        return Place.withDockItem(args, rect,
            DockLogic.panelAnchor(SettingsService.value("dock.position"), rect, Metrics.dockPanelGap, DockService.placeOf(name)))
    }
    // A top-right panel opened by a hotkey follows the desktop clock, so it
    // lands under the thing that told you the time. In notch mode the clock
    // *is* the notch, dead centre, so the panel ends up centred - which is
    // right for a panel about the notch and wrong for one that belongs in the
    // corner. `followClock` is how a panel says it belongs in the corner.
    property bool followClock: true
    // The notch's anchor is its centre, which is the clock again: a panel
    // that does not follow the clock does not follow that one either.
    readonly property bool notchAnchor: !!(openArgs && openArgs.fromNotch)
    // A panel that stands beside what opened it whatever the bar or the
    // notch say (the dock's menu): no bar spot, never out of the notch.
    property bool followBarSpot: true
    property bool outOfNotch: true
    // Beside a thing on the left or the right edge (a side dock): the card's
    // near edge, with anchorY for its height.
    readonly property real anchorLeft: argNumber("anchorLeft")
    readonly property real anchorRight: argNumber("anchorRight")
    // Opened from the dock (a widget on it, its start button, an app's menu):
    // the panel comes out of that place whatever the bar, the notch or the
    // panel's own placement say - the launcher, centred otherwise, opens
    // above the start button.
    readonly property bool fromDock: !!(openArgs && openArgs.fromDock)
    readonly property bool dockAnchored: fromDock && (argNumber("anchorX") >= 0 || anchorLeft >= 0 || anchorRight >= 0)
    readonly property real anchorX: spotAlong >= 0 && !barVertical && followBarSpot && !fromDock ? spotAlong
        : argNumber("anchorX") >= 0 && (followClock || !notchAnchor) ? argNumber("anchorX")
        : followClock && placement === "top-right" && clockCentre >= 0 && clockCentre < screenW * 2 / 3
            ? clockCentre : -1
    readonly property real anchorTop: argNumber("anchorTop")
    readonly property real anchorBottom: argNumber("anchorBottom")
    // The third anchor concept, for a bar that runs down the screen: "beside
    // me, centred on this height". The x follows from which side the bar is
    // on, so it needs no second number.
    readonly property real anchorY: spotAlong >= 0 && barVertical && followBarSpot && !fromDock ? spotAlong : argNumber("anchorY")

    // Where the bar says panels open, when it says anything: "widget" leaves
    // the pill's own anchor alone, the other three pin every panel to a place
    // along the bar whatever opened it. Wanting the control center under your
    // hand and wanting it always in the middle are both reasonable and only
    // the user knows which.
    readonly property string barSpot: LayoutService.barPanelSpot()
    readonly property real spotSpan: barVertical ? screenH : screenW
    readonly property real spotAlong: barSpot === "start" ? Metrics.screenMargin
        : barSpot === "centre" ? spotSpan / 2
        : barSpot === "end" ? spotSpan - Metrics.screenMargin
        : -1
    // Panels grow out of what opened them: the collapsed notch, or the pill or
    // widget that passes its rect in openArgs. `morph: false` is the escape
    // hatch for a panel where the grow does not read well.
    property bool morph: true
    readonly property real originX: argNumber("originX")
    readonly property real originY: argNumber("originY")
    readonly property real originWidth: argNumber("originWidth")
    readonly property real originHeight: argNumber("originHeight")
    // The notch reports its collapsed rect, so a hotkey-opened panel grows out
    // of it without the caller passing anything.
    readonly property var notchOrigin: LayoutService.notchShown ? clockRect : null
    // Out of the notch (Settings: "Panels open: Out of the notch"): a panel
    // that docks at the top is glued to the top edge, centred on the notch,
    // with square top corners and the notch's ears, and the notch makes way
    // for it while it is open. Dialogs in the middle of the screen, a panel
    // the user drags and the overview are left where they are.
    // Opened from the band the notch grows into (round 26): below the item
    // that was clicked, never out of the notch beside it.
    readonly property bool fromBar: !!(openArgs && openArgs.fromBar)
    readonly property bool fromNotch: outOfNotch && !fromDock && !fromBar && NotchService.panelsFromNotch && notchOrigin !== null && notchOrigin !== undefined
        && showCard && (!barVertical || notchSideHere)
        && (placement === "top-right" || placement === "top-center")
    // Out of the notch on a side (round 25): the same, turned - glued to the
    // left or right edge, centred on the notch, the edge's corners square
    // and the notch's ears above and below; it grows out of the tab (or the
    // open card) and goes back into it.
    readonly property bool sideGlued: fromNotch && notchSideHere
    readonly property bool sideLeft: barAtLeft
    // Out of a pill (round 21): the same place at the top and the same grow,
    // but the pill floats below the edge - the card starts where the pill
    // does, round all round and without the notch's ears.
    // Per screen: a notch dragged off home is a pill there (round 25).
    readonly property bool fromPill: fromNotch && NotchService.pillOn(placeScreen)
    // Out of the notch's tab on a side (round 25): a panel that would come
    // out of the notch at the top stands beside the tab instead, centred on
    // it, and grows out of it sideways (the notch reports the tab as its
    // rect, so the grow starts there).
    // With panels set to open below the notch: beside the tab instead.
    readonly property bool fromSide: outOfNotch && !fromDock && showCard && notchOrigin !== null && notchOrigin !== undefined
        && !fromNotch && notchSideHere && (placement === "top-right" || placement === "top-center")
    readonly property bool gluedToEdge: fromNotch && !fromPill
    // The card's corners that meet the screen's edge: square.
    readonly property bool squareTopLeft: gluedToEdge && (!sideGlued || sideLeft)
    readonly property bool squareTopRight: gluedToEdge && (!sideGlued || !sideLeft)
    readonly property bool squareBottomLeft: sideGlued && sideLeft
    readonly property bool squareBottomRight: sideGlued && !sideLeft
    readonly property int earSize: Metrics.notchExpandedEar
    // The card's colour along its top edge, which the ears continue: the
    // card is one flat fill (the sheen it once caught went in round 20).
    readonly property color topColor: Colors.panelFor(panelId)
    readonly property bool hasOrigin: morph && Animations.motionEnabled
        && (originWidth > 0 || (notchOrigin !== null && notchOrigin !== undefined))
    // Where the grow starts: the notch as it stands. Open, that is its
    // expanded shape, taken as this panel opens (`heldOrigin`,
    // NotchService.expandedRects) - the notch stays open under the panel and
    // closes unseen, instead of shrinking first. The way back is into the
    // closed notch.
    property var heldOrigin: null
    // Set just before a close: the rect (screen coordinates) the card
    // shrinks into instead of the closed notch - opaque to the end, as it
    // grew out of it (NotchService.returnTo).
    property var closeInto: null
    readonly property var startOrigin: heldOrigin || notchOrigin
    readonly property real fromX: originWidth > 0 ? originX : startOrigin ? startOrigin.x : 0
    readonly property real fromY: originWidth > 0 ? originY : startOrigin ? startOrigin.y : 0
    readonly property real fromWidth: originWidth > 0 ? originWidth : startOrigin ? startOrigin.width : 0
    readonly property real fromHeight: originWidth > 0 ? originHeight : startOrigin ? startOrigin.height : 0

    // The item that should have the keyboard when the panel opens, normally a
    // search field. Set it and the panel focuses it itself: keyScope steps
    // aside instead of racing it, and Escape still closes because the card
    // carries the same handler and *is* an ancestor of the content.
    property Item keyForward: null
    // Tab, Shift+Tab and the arrow keys move between the panel's controls
    // (NavLogic.js). For panels without a form of their own; a key a control
    // uses itself (a field's Left/Right, a slider's) never gets here.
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
        // The walk finds controls a list has scrolled out of sight too; the
        // list follows the focus to it, the ring's width of air around it.
        Nav.reveal(target, Metrics.focusRingGap + Metrics.focusRingWidth + Metrics.spaceXs)
    }
    default property alias content: body.data
    readonly property alias card: card
    // The open/close progress, for what lives in a Loader below: inside one,
    // a bare `progress` is the Loader's own loading progress, a number, and
    // `progress.value` was undefined (smoke test, 14.10.).
    readonly property real openProgress: handedOver ? 0 : progress.value
    // The card's opacity, which its ears and its shadow share: out of
    // something that stood there (heldOrigin) it is there at once - the ears
    // and the shadow faded in around an opaque card -, handed over to the
    // next panel it is gone at once, otherwise it fades with the grow.
    readonly property real cardOpacity: handedOver ? 0 : heldOrigin ? 1 : progress.value
    // Open and done opening: what changes now is a page, not the morph
    // (card.shownHeight).
    readonly property bool glidesHeight: Animations.motionEnabled && shown && showCard && !sizing
        && progress.armed && progress.target === 1 && progress.value === 1
    readonly property real cardTargetWidth: card.targetWidth
    // The height the card was granted, for content that sizes itself to it
    // (the control center's and the dashboard's lists). Worked out from the
    // request and the room rather than read back from the card: reading
    // `card.targetHeight` subscribed the content to the very property that
    // measures the content, and when a panel switched from a stored height
    // to measuring - the control center opening a page - the old
    // subscription fired inside the measurement and Qt reported a binding
    // loop on `targetHeight`. Without a stored height nothing is granted,
    // and -1 says so; readers already ask `cardHeight > 0` first.
    readonly property real cardTargetHeight: cardHeight > 0 ? Math.min(cardHeight, maxCardHeight) : -1
    readonly property bool wanted: PanelService.active === panelId
    property bool shown: false
    // Something typed that is not handed on yet and lives only in this panel
    // (the event editor's kept draft): a lazy panel that holds it is not let
    // go while closed (PanelService.reportIdle). Closed, its close animation
    // done and holding nothing, a lazy panel is idle, and PanelService lets
    // it go a few minutes later.
    property bool holdsInput: false
    readonly property bool releasable: !wanted && !shown && !holdsInput
    onReleasableChanged: PanelService.reportIdle(panelId, releasable)
    // When it last opened (Date.now()), for its rows' entrance
    // (shell/components/Entrance.qml): set before `shown`, so the rows made
    // for this opening know it as they are made.
    property real openedAt: 0
    // An unclipped layer over the card, anchored to the window rather than to
    // the card, which clips. What has to leave the card is drawn here: the
    // ghost an arrange surface drags, and its drop marker.
    readonly property alias overlay: overlayLayer
    signal escapePressed()
    // A panel with steps of its own to go back through first (the start
    // menu: its menu, then All apps): a function that returns true when it
    // took the Escape, which then keeps the panel open.
    property var escapeHandler: null

    function requestClose() { PanelService.close(panelId) }
    function escapeKey() {
        // A drag takes Escape for itself: it cancels the drag and keeps the
        // panel, which is what every other editor in the shell does.
        if (LayoutService.arrangeDragging.length) {
            LayoutService.arrangeDragging = ""
            return
        }
        if (typeof escapeHandler === "function" && escapeHandler() === true) return
        escapePressed()
        requestClose()
    }
    function focusEntry() {
        if (!keyForward) return
        if (typeof keyForward.focusInput === "function") keyForward.focusInput()
        else keyForward.forceActiveFocus()
    }

    // The screen this panel is placed on, in logical pixels. Every placement
    // reads these, never the window's own size, which is the card's now.
    readonly property real screenW: screen ? screen.width : 0
    readonly property real screenH: screen ? screen.height : 0
    // `false` keeps the whole screen, as before (the overview, which draws
    // the screen itself).
    property bool compactSurface: showCard
    // The surface goes full-screen while the card itself is being resized by
    // its grip, so it can grow under the hand. Only margins and size change, which a mapped layer surface
    // takes; its anchors (top and left) never do.
    //
    // Not for arranging. The arrange mode and its drags stay inside the card
    // (the grip sits in its corner, the tiles move within the grid, and the
    // shadow's pad holds what pokes out), but going full-screen for them
    // resized the mapped surface - 752 -> 1920 -> 752 -> 1920 px measured
    // nested on 15.10. - and the card jumped by its own offset for a frame
    // each time the arranging started or ended (pitfall 57).
    readonly property bool fullSurface: Place.fullSurface(compactSurface, sizing)
    // A panel whose card changes height while it stays open - the control
    // center going from its overview to a detail page - keeps a surface as
    // tall as the screen and only as wide as the card. Resizing the mapped
    // layer surface on such a switch let one more frame at the old size reach
    // the screen (measured nested: 868 -> 785 -> 868 -> 785 px within 40 ms),
    // and the overview flashed back after the network page had appeared.
    property bool stableSurfaceHeight: false
    // How far the shadow reaches past the card: its blur plus how far it is
    // dropped. Tooltips under the last row fit in it too.
    readonly property int surfacePad: elevationMax + elevationOffset
    // What the surface covers: the whole screen while `fullSurface`, else the
    // card's rect, held while the panel stays open (`heldRect`).
    readonly property rect surfaceRect: fullSurface || screenW <= 0 ? Qt.rect(0, 0, screenW, screenH) : heldRect
    // While the panel is open its surface only grows. A card that gets shorter
    // with the panel still open - a list filtering down, a page switch, a scan
    // dropping a network - keeps the surface it had: resizing the mapped layer
    // surface let one more frame at the old size reach the screen (pitfall 57,
    // the control center flash). Growing resizes, once. Let go when the panel
    // has closed (`shown` false, the surface is unmapped) or changes screen.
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
    // A panel built while it is already the active one (a lazy loader that
    // went off, came back and was opened within one turn) opens now: the
    // handler below does not run for the value a property starts with.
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
        const r = Place.cardSurface({ x: card.placedX, y: card.placedY, width: card.targetWidth, height: card.targetHeight },
            hasOrigin ? { x: fromX, y: fromY, width: fromWidth, height: fromHeight } : null,
            surfacePad, screenW, screenH, stableSurfaceHeight)
        return Qt.rect(r.x, r.y, r.width, r.height)
    }

    screen: PanelService.screen
    visible: shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; left: true }
    margins { top: surfaceRect.y; left: surfaceRect.x }
    implicitWidth: surfaceRect.width
    implicitHeight: surfaceRect.height
    WlrLayershell.namespace: "buchhwin-" + panelId
    WlrLayershell.layer: WlrLayer.Overlay
    // **The row it came out of keeps its clicks** (round 26). Grown out of a
    // band's or the dock's icon, the surface covers that icon and its
    // neighbours, and a second click on it without moving the pointer landed
    // on this new surface, which Hyprland had not handed the pointer yet:
    // nothing happened, and the popup stayed (nested: closed with a 2 px
    // move first, never without); a click on the icon beside only closed
    // it. Left out of the input region - the whole row the icon stands in,
    // a column beside a side dock - the icons stay under the pointer. The
    // band is in the focus grab (`bandWindow`), so a press on it is a click:
    // the same icon closes its popup, another opens its own. Beside a grab
    // the press only ends it (Hyprland 0.57 does not pass it on to a layer
    // surface): a dock icon closes the popup, and opens another with the
    // next click. Only for those two: out of a widget inside the open notch
    // the card stands over the place it grew from; here the card always
    // stands beside the row.
    readonly property var bandWindow: fromBar && openArgs && openArgs.onScreen
        ? (NotchService.barWindows[openArgs.onScreen] || null) : null
    readonly property bool passesOrigin: (fromBar || fromDock) && originWidth > 0 && originHeight > 0 && !fullSurface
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
    // **A click beside the panel on another monitor closes it too** (the
    // control center used to stay open on the first screen while the second
    // was clicked). The scrim catches such a click only on the panel's own
    // screen - it is one surface, there - and a catcher on every other screen
    // would be a full-screen buffer per monitor (33 MB at 4K) mapped with
    // every open. Hyprland's focus grab says the same with no surface at all:
    // a press anywhere outside the windows it holds, on any monitor, clears
    // it, and the press goes on to what was clicked.
    //
    // The grab does nothing for a layer with *exclusive* keyboard focus -
    // Hyprland keeps that one focused whatever is clicked (probed nested:
    // no `cleared` with Exclusive, `cleared` with OnDemand). So while a panel
    // grabs, it asks for keyboard focus on demand; the grab hands it the keys
    // itself, at once and without a click (probed too: keys arrived with an
    // application window focused before). A panel that stays open on an
    // outside click (`dismissOnOutsideClick: false`) keeps the exclusive focus
    // and no grab.
    readonly property bool grabsOutside: wanted && shown && PanelService.outsideCloses
    WlrLayershell.keyboardFocus: !wanted ? WlrKeyboardFocus.None
        : grabsOutside ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
    //
    // Not every `cleared` is such a press: the card a handover held going
    // away ends the new panel's grab too (PanelService.grabCleared, which
    // says how), and then the panel stays and grabs again (`regrab`, one
    // turn off so the binding hands Quickshell a new grab).
    property bool regrab: false
    HyprlandFocusGrab {
        // Opened from the band: the band too, so a press on it is a click.
        windows: window.bandWindow ? [window, window.bandWindow] : [window]
        active: window.grabsOutside && !window.regrab
        // A grab let go of (a close, a handover, a panel that keeps itself
        // open) closes nothing.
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
            // Back into what it came out of, standing open again
            // (`closeInto`, the open notch the control center's clock
            // returns to), into the band where it is out, else into the
            // closed notch.
            heldOrigin = closeInto || (fromNotch && screen ? NotchService.bandRect(screen.name) : null)
            closeInto = null
            // A card taken by a panel still waiting for its first frame
            // (`takenFrom`) is let go: nothing is going to draw it.
            if (takenFrom.length) { PanelService.releaseCard(takenFrom); takenFrom = "" }
            // For a panel that opens in this one's place (PanelService.takeCard).
            if (shown && showCard && fromNotch && screen) {
                PanelService.leaveCard(panelId, screen.name, { x: card.x, y: card.y, width: card.width, height: card.height })
                // Taken or not is known by the end of this turn: the open
                // that takes it runs in the same assignment.
                Qt.callLater(leaveSettled)
                return
            }
            progress.target = 0
            closeTimer.restart()
        }
    }
    // Its card was taken by the panel that opened over it (`holdingCard`):
    // it stands where it is, untouched, until that panel has put its first
    // frame on the screen, and is gone at once then (`handedOver`). Gone at
    // the take itself, the new panel's surface still needed its round trip,
    // and for those frames neither card was there - the overview and the
    // wallpaper picker blinked out between each other (25.11.).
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
        // Its clock goes on in the panel that took the card (if that one
        // has one); a flight of this one's own ends here.
        endClockFlight()
        if (wanted) return
        // Drawn at 0 from here, it keeps its geometry until its surface
        // goes: closing it moved and shrank the card nobody saw for the
        // whole close, every step laying out and walking all of its content
        // - 11-12 frames of the dashboard's surface under the control center
        // opening over it, now 2-3 (round 24).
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
        handedOver = false
        if (holdingCard) { holdingCard = false; holdTimer.stop() }
        // Out of what stands there: another panel's card, else the open notch.
        const left = fromNotch && screen ? PanelService.takeCard(panelId, screen.name) : null
        takenFrom = left ? PanelService.lastTakenFrom : ""
        // Out of the band the notch grew into, where it is out (round 26).
        heldOrigin = left || (fromNotch && screen ? NotchService.expandedRect(screen.name) || NotchService.bandRect(screen.name) : null)
        openFrames = 0
        openWorstMs = 0
        progress.armed = false
        progress.value = 0
        openArgs = placedArgs(PanelService.args)
        // The scrim is **not** drawn here: there is one for all panels, on
        // its own surface below them (shell/components/ScrimLayer.qml),
        // because two panels are on screen whenever one hands over to
        // another and two scrims fading past each other is a visible
        // flicker. Saying how deep this one wants it is all that is left.
        PanelService.reportScrim(panelId, scrimColor, dismissOnOutsideClick, fromNotch)
        closeTimer.stop()
        openedAt = Date.now()
        shown = true
        progress.target = 1
        clockOut()
        Qt.callLater(focusEntry)
    }

    // ---- the clock that travels (round 24) -----------------------------------
    // A panel with a clock of its own (`clockItem`: the control center's
    // header, the dashboard's) shows the one clock the notch carries: opening
    // out of the notch, the notch's time (the strip's, or the open notch's)
    // flies into it as the card grows; opening over another panel, that
    // panel's clock flies into it; closing into the notch, it flies back into
    // the strip's time (or into the open notch's, `closeInto`) as the card
    // shrinks. Never a fade out and in. The real clocks are hidden for the
    // flight (the panel's own by `clockFlying`, the strip's by
    // NotchService.holdClock); the flying one is made only for the flight,
    // on this panel's overlay, which is above the notch. Full motion only,
    // and only out of the notch (not out of a bar's pill).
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
        // The strip's time gives way once this surface draws the flying one
        // (its first frame, `progress.armed`), not before: a closing panel
        // has drawn long since.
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
            : NotchService.clockPlace(screen.name, heldOrigin ? "open" : "strip")
        const fromStrip = !takenFrom.length && !heldOrigin
        // A clock built with the panel's first open (the dashboard's cards)
        // is not there yet: the flight starts as it arrives, from where the
        // clock stood as the panel opened.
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
        const kind = heldOrigin ? "open" : "strip"
        flyClock(-1, clockPlace(), () => NotchService.clockPlace(name, kind), kind === "strip")
    }
    function stepClockFlight() {
        if (clockFlight > 0 && (openProgress >= 1 || !wanted)) endClockFlight()
        // Home: the strip's time comes back as the flying one lands on it,
        // a frame before this surface goes - the two surfaces draw apart,
        // and letting go only at the unmap left a frame with no time at all.
        if (clockFlight < 0 && openProgress <= 0 && heldStripClock.length) {
            NotchService.holdClock(heldStripClock, false)
            heldStripClock = ""
        }
    }

    Connections {
        target: PanelService
        function onArgsChanged() { if (window.wanted) window.openArgs = window.placedArgs(PanelService.args) }
    }

    Timer {
        id: closeTimer
        interval: Animations.popupClose + 20
        onTriggered: if (!window.wanted) window.shown = false
    }

    QtObject {
        id: progress
        property real target: 0
        // Time-based, and **started on the first frame that is actually
        // drawn**. Both halves of that were measured, and each one alone was
        // wrong:
        //
        // Time alone: a panel's layer surface is created at the moment it
        // opens, and the compositor needs a round trip to configure it before
        // anything can be drawn. The clock does not wait, so the first frame
        // that reached the screen was already most of the way through - six
        // open-and-close cycles rendered seven frames in total, measured with
        // QSG_RENDER_TIMING. An animation almost nobody saw.
        //
        // Frames alone: advancing by `frameTime` once per frame sounds
        // honest, but the client is not locked to the display. A 220 ms open
        // reported **18** frames on a 60 Hz screen, which is 13 refreshes -
        // so a third of them were drawn in about 11 ms, never shown, and the
        // motion took its step sizes from when the shell happened to render
        // rather than from when the screen happened to show. Uneven steps in
        // an even time is exactly what "not smooth" looks like.
        //
        // So: the curve runs on the clock, which is uniform, and the clock
        // does not start until the surface has put one frame on the screen.
        property bool armed: false
        // The notch stands aside from that frame on, not before it (round 21).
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
        Behavior on value {
            // Off until the first frame: an animation that is already running
            // while nothing can be drawn is the first mistake above.
            enabled: progress.armed && Animations.enabled
            NumberAnimation {
                duration: progress.target > 0 ? Animations.popupOpen : Animations.popupClose
                easing.type: progress.target > 0 ? Animations.easingEnter : Animations.easingExit
            }
        }
        // Closing needs no wait: the surface has been on the screen all along.
        onTargetChanged: if (target === 0 || !Animations.enabled) { armed = true; value = target }
    }

    // A sibling, not a child of `progress`: a QtObject holds properties and
    // takes no children at all. It runs only until the surface has drawn its
    // first frame; from there the clock carries the motion.
    // How many frames the last open actually got. Counts only, readable over
    // IPC (`editor get`): "the animation is choppy" and "the animation is
    // short of frames" are different claims, and this is the one that can be
    // checked on the machine the complaint came from rather than on a nested
    // session that was never the problem.
    property int openFrames: 0
    // The longest gap between two of them, in milliseconds. The count alone
    // says an animation was drawn; this says whether it was drawn *evenly*.
    // Thirteen frames with one 60 ms gap in the middle is a count of fourteen
    // and a stutter anybody can see.
    property int openWorstMs: 0
    FrameAnimation {
        // Only while something is actually moving: to start the clock on the
        // first frame, and to count the frames the motion is drawn in. Left
        // running for the whole time a panel is open it ticks on every frame
        // of a still picture, which is a callback per refresh for nothing.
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
            if (progress.target > 0 && Math.abs(progress.value - 1) < 0.02)
                PanelService.reportOpenFrames(window.panelId, window.openFrames, window.openWorstMs)
        }
    }

    // The screen, moved by where the surface starts on it: everything below
    // is placed in screen coordinates, whatever part of it the surface shows.
    Item {
        id: stage
        x: -window.surfaceRect.x
        y: -window.surfaceRect.y
        width: window.screenW
        height: window.screenH

        MouseArea {
            anchors.fill: parent
            enabled: window.dismissOnOutsideClick
            onClicked: window.requestClose()
        }

        // Holds the panel's key focus while nothing inside the card wants it. The
        // content is a sibling of this item, not a child, so a key pressed inside
        // the card never reaches it - a panel with a keyForward hands the focus to
        // that field instead and lets the card handle Escape.
        Item {
            id: keyScope
            anchors.fill: parent
            focus: window.wanted && !window.keyForward
            Keys.onEscapePressed: window.escapeKey()
            Keys.onPressed: event => window.navigateKey(event)
        }

        // The shadow is cast by an invisible twin of the card, not by putting the
        // card itself behind a MultiEffect: a lone rounded rectangle is a trivial
        // texture that is only redrawn when the geometry changes, while the card
        // would be re-rendered on every hover inside it.
        //
        // While the card grows out of what opened it the geometry changes on
        // every frame, and "redrawn when the geometry changes" then means the
        // caster's layer and the whole blur chain behind it (up to 72 px of it),
        // once per frame, for every one of the 14 to 20 frames of the morph.
        // With `staticShadow` the twin takes the size and the place the card
        // *settles* at, so it is drawn once, and the effect is scaled and moved
        // onto the card as it grows - the shadow still follows the card, from a
        // cached picture. A scaled blur is a little tighter than a re-blurred one
        // while the card is small, which is not visible at a tenth of a second
        // under a fading opacity. At rest the scale is 1 and the offset 0, so the
        // picture is the one drawn before. A panel without an origin never
        // morphs and keeps the live bindings.
        // Created while the panel is shown, not for each of the ~28 panels at
        // start: the caster, the effect and its blur chain are a few hundred
        // objects per panel that a closed panel never draws. Synchronous, so
        // the first frame of an open has its shadow as before. Not at all for
        // a panel that casts none (the overview draws no card): the effect
        // was hidden there, but its caster's texture and blur chain were
        // still made on every open.
        Loader {
            anchors.fill: parent
            active: window.shown && window.showCard && window.shadow
            sourceComponent: Item {
                Rectangle {
                    id: shadowCaster
                    visible: false
                    x: window.shadowFromTarget ? card.placedX : card.x
                    y: window.shadowFromTarget ? card.placedY : card.y
                    width: window.shadowFromTarget ? card.targetWidth : card.width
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
                    // The caster's size, whatever the card's: the effect's own textures
                    // are allocated for this size and must not be resized per frame
                    // either. Following the card is the transform's job.
                    anchors.fill: shadowCaster
                    visible: window.showCard && window.shadow
                    opacity: window.cardOpacity
                    shadowEnabled: true
                    shadowColor: Colors.shadow
                    blurMax: window.elevationMax
                    shadowBlur: window.elevationBlur
                    shadowOpacity: window.elevationOpacity
                    shadowVerticalOffset: window.elevationOffset
                    // The caster is painted too, and the panel is translucent, so an
                    // unmasked shadow would darken the panel from underneath. Masked by
                    // the caster itself, inverted, only what falls outside the card is
                    // drawn. autoPadding stays on, or the shadow is clipped to the rect it
                    // is supposed to spread beyond.
                    maskEnabled: true
                    maskSource: shadowCaster
                    maskInverted: true
                    // A Scale about the top-left corner and then a Translate, not the
                    // `scale` property: that one works from the centre, and with the
                    // padding the shadow spreads into, the item's centre is not the
                    // card's. Scaled from the corner, the caster's picture lands exactly
                    // on the card's rect: the caster is `targetWidth` wide and the card
                    // `width`, so the ratio maps one onto the other, and the offset is
                    // where the card is relative to where the caster is. The mask scales
                    // with it, so the cut-out stays under the card.
                    transform: [
                        Scale {
                            origin.x: 0
                            origin.y: 0
                            xScale: window.shadowFromTarget ? card.width / Math.max(1, card.targetWidth) : 1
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
            // The layer that draws a tooltip for any control inside this card. It
            // is named here, on an ancestor of the content, because a control finds
            // it by walking up its own parents - the layer itself lives on the
            // overlay, which is a sibling of the card and unclipped.
            readonly property Item toolTipLayer: tips
            // The size and place the panel settles at. The card itself may be
            // smaller while it grows out of what opened it.
            readonly property real targetWidth: Math.min(window.cardWidth, window.screenW - Metrics.screenMargin * 2)
            readonly property real targetHeight: window.cardHeight > 0 ? Math.min(window.cardHeight, window.maxCardHeight)
                : Math.min(body.childrenRect.height + Metrics.panelPadding * 2, window.maxCardHeight)
            // A vertical bar pushes the panel sideways rather than down, so a
            // panel opened from one of its pills comes out *beside* it and every
            // other panel simply keeps clear of it.
            // Out of the notch: centred on it, wherever it was dragged to
            // (round 25), and kept inside the screen.
            readonly property real targetX: window.sideGlued
                    ? (window.sideLeft ? 0 : window.screenW - targetWidth)
                : window.fromSide
                    ? Math.max(0, Math.min(window.screenW - targetWidth, window.barAtLeft
                        ? window.notchOrigin.x + window.notchOrigin.width + Metrics.spaceSm
                        : window.notchOrigin.x - Metrics.spaceSm - targetWidth))
                : window.fromNotch ? Math.max(window.leftOffset + window.earSize,
                    Math.min(window.screenW - targetWidth - window.rightOffset - window.earSize, window.clockCentre - targetWidth / 2))
                : window.dockAnchored
                    ? (window.anchorLeft >= 0 ? Math.max(0, Math.min(window.screenW - targetWidth, window.anchorLeft))
                       : window.anchorRight >= 0 ? Math.max(0, Math.min(window.screenW - targetWidth, window.anchorRight - targetWidth))
                       : Math.max(window.leftOffset, Math.min(window.screenW - targetWidth - window.rightOffset, window.anchorX - targetWidth / 2)))
                : window.placement === "center" ? (window.screenW - targetWidth) / 2
                : window.anchorLeft >= 0 ? Math.max(0, Math.min(window.screenW - targetWidth, window.anchorLeft))
                // Never over a bar or a dock on the right (round 22: the hot
                // corner anchors at the screen's own edge).
                : window.anchorRight >= 0 ? Math.max(0, Math.min(window.screenW - targetWidth,
                    Math.min(window.anchorRight, window.screenW - window.rightOffset) - targetWidth))
                : window.anchorY >= 0
                    ? (window.barAtRight ? Math.max(window.leftOffset, window.screenW - window.rightOffset - targetWidth)
                                         : window.leftOffset)
                : window.anchorX >= 0 && window.placement !== "right"
                    ? Math.max(window.outerLeft, Math.min(window.screenW - targetWidth - window.outerRight, window.anchorX - targetWidth / 2))
                : window.placement === "top-center" ? (window.screenW - targetWidth) / 2
                : window.screenW - targetWidth - window.rightOffset
            // A panel opened with no anchor sits under the bar when the bar is at
            // the top, and above it when it is at the bottom. Its anchor is fixed
            // for the panel's whole life and only this margin moves, which is what
            // a mapped layer surface will accept.
            // Out of the dock it stops below the bar or the notch rather than
            // at the screen margin (`topClear`; the notification center from
            // the taskbar's bell started 16 px from the top and covered a top
            // bar's end), and beside a side dock it keeps off a bottom bar.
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
                // Centred on the pill that opened it, clamped into the screen
                // and above a bottom dock (`bottomOffset` is the screen margin
                // beside a side bar without one).
                : window.anchorY >= 0
                    ? Math.max(Metrics.screenMargin,
                               Math.min(window.screenH - targetHeight - window.bottomOffset, window.anchorY - targetHeight / 2))
                // Standing on a bottom bar or the taskbar, never over them
                // (round 22: the hot corner's control center covered the
                // taskbar's clock and bell).
                : window.anchorBottom >= 0 ? Math.max(window.topClear,
                    Math.min(window.anchorBottom, window.screenH - window.bottomOffset) - targetHeight)
                : window.anchorTop >= 0 ? Math.min(window.anchorTop, window.screenH - targetHeight - window.bottomOffset)
                : window.barAtBottom ? window.screenH - targetHeight - window.bottomOffset
                : window.topOffset
            // Linear in the transition's own eased progress, so the grow follows
            // the same curve as the fade.
            function grow(from, to) { return window.hasOrigin ? from + (to - from) * progress.value : to }

            // The card stays centred on the interpolated centre, so it really does
            // widen out of the notch or the pill. Offsetting the start by the
            // *settled* width instead put the left edge at its final place on the
            // first frame and grew the card rightwards from there, which read as
            // "it starts on the left". `growing` is read instead of `width` so the
            // x binding does not depend on its own result.
            readonly property real growing: grow(window.fromWidth, targetWidth)
            // Where it really sits: the place the panel takes.
            readonly property real placedX: targetX
            readonly property real placedY: targetY
            // The height the card shows once it is open: the target, glided
            // to. A page change inside an open panel (the control center's
            // overview to its network page, the session menu's question, the
            // tour's next step) used to snap the card from one height to the
            // other in a frame while opening and closing glide. Only in Full
            // motion, after the open morph and not under the grip, which
            // follows the hand. The surface does not move for it: while the
            // panel is open it only grows, at once, to the target (`heldRect`),
            // which covers the way from the old place to the new one.
            property real shownHeight: targetHeight
            Behavior on shownHeight {
                enabled: window.glidesHeight
                SpringMotion { kind: "standard" }
            }
            // And its top, on the same spring: a card that stands on a bottom
            // bar or the dock, or sits in the middle of the screen, takes a
            // new place with a new height, and with only the height gliding
            // its top jumped there at once while its bottom slid over the bar
            // and back. Two equal springs that start together keep the edge
            // it stands on where it is. Not while the title drags it, which
            // follows the hand.
            property real shownY: placedY
            Behavior on shownY {
                enabled: window.glidesHeight
                SpringMotion { kind: "standard" }
            }
            width: growing
            height: grow(window.fromHeight, shownHeight)
            x: grow(window.fromX + window.fromWidth / 2, placedX + targetWidth / 2) - growing / 2
            y: grow(window.fromY, shownY)
            radius: Metrics.radiusPanel
            // Escape from inside the panel: the card is an ancestor of the content,
            // so a key the content did not take arrives here.
            Keys.onEscapePressed: window.escapeKey()
            Keys.onPressed: event => window.navigateKey(event)
            color: "transparent"
            clip: window.showCard
            // Out of something that stood there (heldOrigin) it is there at
            // once, in its place; handed over to the next panel it is gone
            // at once. Otherwise it fades with the grow.
            opacity: window.cardOpacity

            // The chrome is a child rather than the card itself, so `showCard:
            // false` can take the background, the border and the clipping away and
            // still leave the geometry, the focus and Escape in place. That is
            // what a panel that fills the screen and draws its own background
            // needs (the overview).
            Rectangle {
                anchors.fill: parent
                visible: window.showCard
                radius: parent.radius
                // Out of the notch the top edge is the screen's: square.
                topLeftRadius: window.squareTopLeft ? 0 : parent.radius
                topRightRadius: window.squareTopRight ? 0 : parent.radius
                bottomLeftRadius: window.squareBottomLeft ? 0 : parent.radius
                bottomRightRadius: window.squareBottomRight ? 0 : parent.radius
                // No outline either, like the notch: it would run up into
                // the ears and draw a seam where the two shapes meet.
                border.width: window.gluedToEdge ? 0 : Metrics.borderWidth
                border.color: Colors.panelBorder
                // One flat fill: the two-stop gradient of the sheen drew the
                // same colour twice since round 20 took the sheen away.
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
                // Not anchors.fill: the content keeps the size the panel settles
                // at while the card grows, so no layout runs per frame and the
                // card clips what does not fit yet.
                // In the middle of the card while it grows (or, out of an
                // open notch wider than the panel, narrows): the card grows
                // about its middle, so the content stands still on the screen
                // and is cut evenly at both sides. Kept at the left edge it
                // slid sideways for the length of the grow.
                x: Metrics.panelPadding + (card.width - card.targetWidth) / 2
                y: Metrics.panelPadding
                // Out of something that stood there the card is opaque at
                // once (heldOrigin), so its content comes up with the grow -
                // it used to hide the cut content behind the card's own fade.
                opacity: window.heldOrigin ? progress.value : 1
                width: Math.max(0, card.targetWidth - Metrics.panelPadding * 2)
                // With a stored height the content gets exactly that - the granted
                // figure, never `card.targetHeight`, which is what measures the
                // content when nothing is stored: a body that read it stayed
                // subscribed across the switch, and a child that filled its parent
                // then set the measurement that set its parent, which is the
                // binding loop again. Without a stored height the content is
                // given the room instead - the most the card can be - and the card
                // clips to what it settles at.
                height: Math.max(0, (window.cardHeight > 0 ? window.cardTargetHeight : window.maxCardHeight)
                                    - Metrics.panelPadding * 2)
            }
        }

        // The notch's ears, on the card's two top corners while it stands in
        // for the notch: concave cuts that join the card to the top edge.
        // Only made for a panel that comes out of the notch, while shown.
        Loader {
            anchors.fill: parent
            active: window.shown && window.gluedToEdge && window.showCard
            sourceComponent: Item {
                Shape {
                    visible: window.gluedToEdge && window.showCard && !window.sideGlued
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
                    visible: window.gluedToEdge && window.showCard && !window.sideGlued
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
                    visible: window.sideGlued && window.showCard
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
                    visible: window.sideGlued && window.showCard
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

        // After the card, so it paints above it. What it holds is usually a
        // picture - a drag ghost - but a grip on the card's corner lives here too,
        // because the card clips and a grip on its edge would be cut in half.
        Item {
            id: overlayLayer
            anchors.fill: parent
            z: 10

            Rectangle {
                id: gripDot
                visible: window.resizable && window.gripShown && window.showCard
                // Far enough in that a round grip clears a round corner. A circle
                // of radius g sits inside a corner of radius r only while its
                // centre is within r - g of the arc's centre, and the centre of a
                // grip inset by `i` on both edges is at √2 (r - i - g) from it. At
                // a flat 2 px the grip hung 2.1 px outside the card's bottom-left
                // corner at the default 20 px rounding, which reads as a stray dot
                // beside the panel rather than a handle on it.
                //
                // A corner smaller than the grip has no room to escape into, so
                // the term goes negative there and the plain inset stands. The
                // extra step is breathing room: the bare minimum has the grip
                // *touching* the arc, which still reads as a dot on the edge
                // rather than one inside the card.
                readonly property int inset: Math.max(Metrics.spaceXxs,
                    Math.ceil((card.radius - width / 2) * (1 - Math.SQRT1_2)) + Metrics.spaceXxs)
                x: card.x + inset
                y: card.y + card.height - height - inset
                width: Metrics.iconSm
                height: width
                radius: width / 2
                // Accent and opaque, like the handle on every tile: at 11.5 % white
                // it vanished on a light panel.
                color: grip.pulling || grip.containsMouse ? Colors.accentHover : Colors.accent // style: an editor handle, ringed by its 3:1 line
                border.width: Metrics.borderWidth
                border.color: Colors.accentLine

                MouseArea {
                    id: grip
                    anchors.fill: parent
                    anchors.margins: -Metrics.spaceXs
                    acceptedButtons: Qt.LeftButton
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.SizeBDiagCursor
                    readonly property bool pulling: window.sizing
                    // The corner the card is anchored by, taken once at the press.
                    // The live edge cannot be used: a panel anchored to the desktop
                    // clock has *both* edges move with the width, so the drag
                    // chased its own result - the gearing halved and it never
                    // landed where it was let go. A centred placement moves both
                    // edges by design, so for that axis the origin is the centre
                    // and the size is measured from it (ArrangeLogic.panelDragTo).
                    property var origin: ({})
                    property real pressX: 0
                    property real pressY: 0
                    property bool moved: false
                    onPressed: mouse => {
                        const point = mapToItem(overlayLayer, mouse.x, mouse.y)
                        const from = { right: card.x + card.width, top: card.y }
                        if (window.placement === "center" || window.placement === "top-center") from.centreX = card.x + card.width / 2
                        if (window.placement === "center") from.centreY = card.y + card.height / 2
                        origin = from
                        pressX = point.x
                        pressY = point.y
                        moved = false
                        window.dragWidth = card.width
                        window.dragHeight = card.height
                        window.sizing = true
                    }
                    onPositionChanged: mouse => {
                        if (!window.sizing) return
                        const point = mapToItem(overlayLayer, mouse.x, mouse.y)
                        if (!moved) {
                            if (Math.abs(point.x - pressX) + Math.abs(point.y - pressY) < Metrics.dragThreshold) return
                            moved = true
                        }
                        const wanted = Arrange.panelDragTo(point.x, point.y, grip.origin, window.sizeBounds)
                        window.dragWidth = wanted.width
                        window.dragHeight = wanted.height
                    }
                    onReleased: {
                        if (!window.sizing) return
                        window.sizing = false
                        // A press that never moved is not a resize. It used to
                        // write the size the card happened to be clamped to at that
                        // moment, which on a narrower screen silently shrank the
                        // stored one.
                        if (moved) window.resized(window.dragWidth, window.dragHeight)
                        moved = false
                    }
                    onCanceled: {
                        window.sizing = false
                        moved = false
                    }
                }
            }

            // Above the drag ghost: a tooltip explains a control, and a control is
            // never the thing being dragged.
            ToolTipLayer { id: tips; z: 1 }

            // The clock in flight (above), made for the flight only.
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
