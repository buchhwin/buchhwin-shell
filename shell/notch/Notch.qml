import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.theme
import qs.services
import qs.shell.components
import "../../services/notch/NotchLogic.js" as Logic
import "../../services/dock/RevealLogic.js" as Reveal
import "../../services/appearance/DateFormat.js" as DateFormat
import "../../services/appearance/FlightLogic.js" as Flight
import "../../services/appearance/EdgeShapeLogic.js" as EdgeShape

// Desktop mode "notch": a black notch at the top centre of every screen, like
// a MacBook notch, showing what its strip is given (the time, by default).
// Dragged with SUPER+ALT held (NotchDrag) it stands anywhere along the top
// edge of its screen, a pill there; back at the top centre it is what it was
// (round 25, NotchService.storedPlace, NotchDrag).
// Hovering or clicking it - as notch.hoverMode says -
// morphs the shape into a small overview (NotchOverview). The surface is
// sized for the expanded shape; input only reaches the shape, so clicks next
// to it go to the windows below. Panels opened by hotkeys appear centred
// below the collapsed notch (LayoutService.clockRect).
//
// Built only while the desktop mode shows a notch, as the pill bar is: in the
// widgets and bar modes every screen used to carry a hidden notch anyway - the
// strip and its widget loaders, the springs, the shadow and its effect, the
// timers - following workspaces, the minute and the network behind a surface
// that never mapped. Leaving notch mode destroys them (each reports its
// rectangle away on the way out) and coming back builds them again.
//
// On every screen unless `notch.screens` names some (a machine setting, a
// comma list like `dock.screens`; empty - the default - is every screen, and a
// list that matches no screen here is every screen too, never none). A notch
// left out of a screen is a window, a render thread and its buffers less;
// that screen's panels and displays do what they do on a screen without one.
Variants {
    model: {
        if (!LayoutService.loaded || !LayoutService.notchShown) return []
        const names = NotchService.notchScreens
        return Quickshell.screens.filter(screen => names.indexOf(screen.name) >= 0)
    }

    PanelWindow {
        id: window
        required property var modelData
        readonly property string screenName: modelData.name
        readonly property bool fullscreenOn: HyprlandService.fullscreenOn(modelData)
        readonly property bool hiddenForFullscreen: NotchService.fullscreen === "hide" && fullscreenOn
        readonly property bool fullscreenShown: NotchService.fullscreen === "show" && fullscreenOn
        // Mapped for as long as the mode shows a notch; drawn and taking input
        // only while no fullscreen window hides it.
        //
        // A fullscreen window used to unmap it, and Quickshell destroys a
        // hidden layer window: every fullscreen toggle, and every switch to or
        // from a workspace with a fullscreen window (a remote desktop), built
        // a new window, render thread and GL context on the way back, and the
        // reserved zone went to 0 and came back, so the app was laid out twice
        // on its way out of fullscreen. Now the surface stays and only its
        // content goes: nothing is drawn (`active` hides every visual part
        // below), the input mask is empty, and the zone stays what it is -
        // a real fullscreen window covers the whole monitor whatever is
        // reserved, and Hyprland does not draw the Top layer over one either.
        readonly property bool mapped: LayoutService.loaded && SettingsService.loaded && LayoutService.notchShown
        readonly property bool active: mapped && !hiddenForFullscreen
        // A mapped layer surface keeps its exclusive zone and its anchors, so
        // a change of "Reserve space", of the zone's height or of home maps
        // the surface again.
        property bool remapping: false

        // ---- where it stands (round 25) ------------------------------------
        // The stored place of this screen's notch (NotchService.storedPlace).
        // At home - the top centre - the surface is what it always was:
        // anchored at the top, centred by the compositor, keeping its band
        // free. Anywhere else it is anchored at the top left, moved by its
        // margin, and keeps nothing. A mapped layer surface takes neither new
        // anchors nor a new zone, so going home or leaving it maps the surface
        // again (`remap`) - only ever on a drop, under the drag's own copy of
        // the notch (NotchDrag), which stands in for it while it is dragged.
        // Off home the band is kept by NotchReserve, which exists only then:
        // a second surface for the zone at home too was 2 threads and 1.7 MB
        // per screen at rest (measured round 25).
        // At home while its band is out (round 26, NotchService.shownPlace).
        readonly property var place: NotchService.shownPlace(screenName)
        readonly property bool home: Logic.isHome(place)
        // Grown into a bar (SUPER+R, NotchBar): the notch stays at home and is
        // not picked up; the band, which casts the shadow for both, stands
        // round it. Everything else it does as ever - and while it does
        // (`busy`), the band goes back into it.
        readonly property bool barred: NotchService.barShownOn(screenName)
        onBarredChanged: if (barred) {
            hoverExpanded = false
            openTimer.stop()
            page = 0
            if (!NotchService.arranging) NotchService.collapse(screenName)
        }
        // Dragged: NotchDrag draws it, and this one is not on screen while
        // the copy covers it (NotchService.dragCovers, given back after
        // `placeSettled`). Its springs jump meanwhile: nobody sees them.
        readonly property bool dragging: NotchService.dragPlaces[screenName] !== undefined
        readonly property bool covered: NotchService.dragCovers[screenName] === true
        // Where the surface is anchored, taken from `home` while it is
        // unmapped (remap), never while it is on screen.
        property bool anchoredHome: home
        onHomeChanged: remap()
        // The edge it stands on. A side turns the surface round (its width
        // and height swap), so it is mapped again for that too.
        readonly property string edge: place.edge
        readonly property bool side: Logic.sideEdge(edge)
        onEdgeChanged: remap()
        // The shape it is drawn as: the user's at home, a pill elsewhere on
        // the top, the half-round tab on a side.
        readonly property string drawnShape: Logic.placedShape(NotchService.shape, place)
        readonly property bool pill: drawnShape === "pill"
        readonly property real screenW: modelData ? modelData.width : 0
        readonly property real screenH: modelData ? modelData.height : 0
        // Along its edge: the screen's width on the top, its height on a side.
        readonly property real screenAlong: side ? screenH : screenW
        // The closed tab on a side (NotchLogic.sideTab): its depth from the
        // edge and its length along it.
        readonly property var tab: Logic.sideTab(NotchService.bodyHeight)
        // How far it keeps from the screen's ends: a pill its top margin, the
        // tab from the screen's corners and the hot corner.
        readonly property real endMargin: side ? NotchService.sideMargin : Metrics.notchPillMargin
        // Where its middle was put, and where the body's middle stands: kept
        // inside the screen for the shape it is heading for, so an overview
        // opened at the edge opens into the screen (NotchLogic.bodyCentre).
        // Along the edge: x on the top, y on a side (`placeX` keeps its name).
        readonly property real placeX: place.offset * screenAlong
        NotchValue { id: bodyCentre
                     instant: window.settlesAtOnce || window.dragging || window.covered
                     to: Logic.bodyCentre(window.placeX, bodyWidth.to + (window.pill ? 0 : bodyEar.to * 2),
                                          window.endMargin, window.screenAlong) }
        // At rest exactly where it is heading: a spring settles to within its
        // epsilon, and a body a fraction of a pixel off is drawn soft - home
        // would not be what it was before the drag.
        readonly property real centreX: Math.abs(bodyCentre.value - bodyCentre.to) < 0.5 ? bodyCentre.to : bodyCentre.value
        // Where the surface starts along its edge (x on the top, y on a side).
        readonly property real surfaceX: side ? Logic.surfaceStart(placeX, height, screenH)
            : anchoredHome ? Math.round((screenW - width) / 2) : Logic.surfaceStart(placeX, width, screenW)
        // The collapsed shape's middle, which panels and popups align to.
        // A pill keeps the margin it keeps from the top from the side too; an
        // attached notch (only ever at home) its ears.
        readonly property real collapsedCentre: Logic.bodyCentre(placeX, closedLength + (pill ? 0 : Metrics.notchEar * 2),
                                                                 endMargin, screenAlong)
        // The closed body along its edge: the strip's width on the top, the
        // tab's length on a side.
        readonly property real closedLength: side ? tab.length : collapsedWidth
        onCollapsedCentreChanged: reportPlace()
        // Attached -> pill and back, as it is pulled off home or snaps in:
        // the pill fades in over the outline, which loses its ears and moves
        // down by the pill's margin under it.
        property real pillProgress: pill ? 1 : 0
        // Whether the side's shapes or the top's are drawn.
        Behavior on pillProgress {
            enabled: Animations.enabled && !window.settlesAtOnce && !window.dragging && !window.covered
            NumberAnimation { duration: Animations.hover; easing.type: Animations.easing }
        }

        // ---- hidden until the pointer reaches the edge ----------------------
        // notch.visibility "autohide": the notch reserves nothing and sits off
        // the top edge, with a two-pixel strip there as its input (RevealLogic,
        // the dock's rule and the dock's waits). The pointer resting on the
        // strip arms it (dockRevealDelay) and it slides in; a click on it opens
        // the overview; with the pointer gone from it and its overview it
        // slides out again (dockHideDelay). A display - a level, a
        // notification, a track -, a panel out of it, the layout editor and an
        // expansion asked over IPC bring it in by themselves. Never through
        // remap(): a remap destroys the layer window and its GL context; only
        // the setting's own change of `reserve` does that, once.
        readonly property bool autoHide: NotchService.autoHide
        property bool armed: false
        property bool revealed: !NotchService.autoHide
        readonly property bool pointerHolds: (stripHover.hovered || hover.hovered) && armed
        readonly property bool wantRevealed: Reveal.wantRevealed({
            enabled: true, fullscreen: !active, mode: autoHide ? "hidden" : "always", pointer: pointerHolds,
            menuOpen: wantExpanded || expanded || displaying || madeWay || NotchService.arranging || barred })
        onWantRevealedChanged: {
            if (wantRevealed) {
                hideTimer.stop()
                revealed = true
            } else if (revealed) {
                hideTimer.restart()
            }
        }
        Timer {
            id: hideTimer
            interval: Animations.dockHideDelay
            onTriggered: if (!window.wantRevealed) { window.revealed = false; window.armed = false }
        }
        Timer {
            id: revealTimer
            interval: Animations.dockRevealDelay
            onTriggered: if (stripHover.hovered || hover.hovered) window.armed = true
        }
        // 0 off the edge, 1 in place: a slide in Full, a fade in Reduced,
        // nothing in Off. The shadow, the body and the content follow it.
        property real revealProgress: !autoHide || revealed ? 1 : 0
        Behavior on revealProgress {
            NumberAnimation {
                duration: Animations.motionEnabled ? Animations.dockSlide : Animations.hover
                easing.type: window.revealed ? Animations.easingEnter : Animations.easingExit
            }
        }
        readonly property real hiddenShift: Animations.motionEnabled && !side
            ? -(1 - revealProgress) * (shapeTop + bodyShape.bottom + Metrics.spaceLg) : 0
        // On a side it slides out sideways.
        readonly property real hiddenShiftX: Animations.motionEnabled && side
            ? (edge === "left" ? -1 : 1) * (1 - revealProgress) * (bodyHeight.value + Metrics.spaceLg) : 0

        // ---- the third shape: the notch *is* the display -------------------
        // Volume, a notification or a track change, shown in the notch instead
        // of in a surface below it. It is a strip the height of the notch, only
        // wider - not a second overview, which is the thing it replaces.
        //
        // Only the screen the display was raised on takes it, and only while
        // the overview is not open: the arbitration itself is NotchDisplay.
        readonly property bool displaying: NotchService.displayKind.length > 0
            && NotchService.displayScreen === screenName && !expanded
            && NotchService.takesDisplay(NotchService.displayKind, screenName)
        readonly property var displayContent: NotchService.display ? NotchService.display.content : null
        // A notification in the notch opens up on a click (Tide-island's
        // idea): the body wraps, the notch grows to fit it and the popup's
        // timer waits until a second click closes it again.
        property bool displayOpen: false
        readonly property bool showingNotification: displaying && NotchService.displayKind === "notification"
        onShowingNotificationChanged: if (!showingNotification) closeDisplay()
        // A notification or a level on display holds the hover back
        // (Logic.hoverMayOpen): either would jump out into a surface of its
        // own the moment the overview took the notch. A track change does
        // not - it has no surface to jump to, and a browser's tab title
        // ("(47) …") changes it every few seconds. When the display ends the
        // hover opens the overview, if the pointer stayed.
        readonly property bool holdsHover: displaying
            && (NotchService.displayKind === "notification" || NotchService.displayKind === "osd")
        onHoldsHoverChanged: if (!holdsHover && hover.hovered && NotchService.expandOnHover && !hoverExpanded) openTimer.restart()
        onDisplayContentChanged: if (displayOpen) closeDisplay()
        function closeDisplay() {
            displayOpen = false
            NotificationService.heldPopup = null
        }
        function toggleDisplay() {
            if (displayOpen) { closeDisplay(); return }
            displayOpen = true
            NotificationService.heldPopup = NotificationService.notchPopup
        }
        // ---- pages: scrolled or swiped to on the collapsed notch -----------
        // -1 the date and the next event, 0 the strip, +1 what is playing
        // (only while something is). NotchLogic.swipeSettle decides.
        property int page: 0
        property bool swiped: false
        property real swipePosition: 0
        readonly property var pages: MprisService.hasPlayer ? [-1, 0, 1] : [-1, 0]
        onPagesChanged: if (pages.indexOf(page) < 0) page = 0
        readonly property bool paging: page !== 0 && !expanded && !displaying
        readonly property var pageContent: page > 0
            ? { kind: "page", icon: MprisService.artUrl.length ? "" : (MprisService.playing ? Icons.play : Icons.pause),
                iconSource: MprisService.artUrl, title: MprisService.title, subtitle: MprisService.artist }
            : page < 0 ? Object.assign({ kind: "page", icon: "\u{f00ed}" }, window.dayPage(WallClock.minute))
            : null
        function dayPage(now) {
            const next = CalendarService.remainingToday(now).find(event => !event.allDay)
            // A meeting about to start or running (MeetingLogic.soonJoin): the
            // page says Join, and a click on it joins (below).
            const meeting = CalendarService.nextJoin(now)
            const found = meeting ? CalendarService.meetingFor(meeting) : null
            const page = { title: DateFormat.date(now, SettingsService.locale, "long"),
                           subtitle: found ? found.label + " \u00b7 " + meeting.title + " \u00b7 " + CalendarService.formatRange(meeting)
                               : next ? next.title + " \u00b7 " + CalendarService.formatRange(next) : "Nothing else today",
                           join: meeting }
            if (found) page.icon = Icons.join
            return page
        }
        readonly property CalendarDemand calendarDemand: CalendarDemand { active: window.page < 0 }
        readonly property real pageWidth: Math.max(collapsedWidth,
            Math.min(Metrics.notchMaxExpandedWidth, pageLoader.item ? pageLoader.item.implicitWidth : collapsedWidth))
        Timer {
            id: swipeSettle
            interval: Logic.SWIPE.idleMs
            onTriggered: {
                window.page = Logic.swipeSettle(window.page, window.swipePosition, window.pages)
                window.swipePosition = 0
            }
        }
        // Back to the strip a while after the pointer has left a page
        // (NotchLogic.SWIPE.returnMs); a pointer that comes back keeps it.
        // Started by the leave and by a page settling after it - the settle
        // runs 150 ms after the last scroll, which can be past the edge.
        onPageChanged: if (page !== 0 && !hover.hovered) pageReturn.restart()
        Timer {
            id: pageReturn
            interval: Logic.SWIPE.returnMs
            onTriggered: if (!hover.hovered) window.page = 0
        }

        // The content's own height, opened or not: a notification in the
        // collapsed notch has two lines, more than the body (round 23).
        readonly property real displayHeight: displayLoader.item
            ? Math.min(maxBodyHeight, displayLoader.item.implicitHeight) : NotchService.bodyHeight
        readonly property real displayWidth: Math.max(collapsedWidth,
            Math.min(Metrics.notchMaxExpandedWidth,
                     displayLoader.item ? displayLoader.item.implicitWidth : collapsedWidth))

        // A panel that came out of the notch stands in for it (Settings:
        // "Panels open: Out of the notch"), so the notch on that screen makes
        // way while it is open and comes back as the panel shrinks into it.
        readonly property bool madeWay: PanelService.overNotch && PanelService.overNotchDrawn
            && PanelService.active.length > 0 && PanelService.screen === modelData
        // Open, showing something, paged, or a panel coming out of it on this
        // screen (from the moment it opens, not only once it is drawn): the
        // band (NotchBar) goes back into it meanwhile.
        readonly property bool busy: wantExpanded || expanded || displaying || paging || madeWay
            || (PanelService.overNotch && PanelService.active.length > 0 && PanelService.screen === modelData)
        property real bodyOpacity: madeWay ? 0 : 1
        // What every drawn part is shown at: made way, slid in, and not while
        // NotchDrag's copy stands in for it.
        readonly property real shownOpacity: covered ? 0 : bodyOpacity * revealProgress
        // Made way and faded out: nothing of the notch is on screen, so what
        // it does under the panel - closing an open notch behind the card
        // that took its place, the strip's content fading back - happens at
        // once. Sprung and faded unseen it drew 40 frames of a surface nobody
        // saw on every panel opened out of the open notch (round 24).
        readonly property bool unseen: madeWay && bodyOpacity === 0
        readonly property bool settlesAtOnce: returning || unseen
        Behavior on bodyOpacity {
            // At once while an open notch hands over to a panel: the panel
            // stands where it stood, and a fade would show both.
            enabled: Animations.enabled && !window.handingOver && !window.returning
            NumberAnimation {
                duration: window.madeWay ? Animations.hover : Animations.popupClose
                easing.type: Animations.easing
            }
        }

        // Expansion: hover (after a short delay) or IPC; a panel opening closes it.
        property bool hoverExpanded: false
        readonly property bool wantExpanded: active && (hoverExpanded || NotchService.forcedScreens.indexOf(screenName) >= 0)
        // Shape target and content visibility, staged so the content fades in
        // after the shape grows and out before it shrinks.
        property bool expanded: false
        property bool contentShown: false

        // Measured from the strip the user arranged, never below the minimum
        // and never wider than the expanded shape.
        readonly property real collapsedWidth: Logic.collapsedWidth(strip.implicitWidth,
            NotchService.storedCollapsedWidth, Metrics.notchMinWidth, expandedWidth, NotchService.bodyPadding)
        readonly property real contentHeight: overviewLoader.item ? overviewLoader.item.implicitHeight : NotchService.bodyHeight
        // The size the overview was dragged to, bounded by the surface. The
        // height is a floor: what the grid needs always wins, or an item would
        // be cut off with no way to reach it.
        // The simple look (notch.overviewStyle, NotchSimple) is one fixed
        // line: its own width, and as tall as it is - the dragged size is the
        // arranged overview's.
        readonly property bool simple: NotchService.overviewStyle === "simple"
        readonly property var expandedSize: Logic.expandedSize(
            simple ? Metrics.notchSimpleWidth : NotchService.expandedWidth,
            simple ? 0 : NotchService.storedExpandedHeight, contentHeight,
            { minWidth: Metrics.notchMinExpandedWidth, maxWidth: Metrics.notchMaxExpandedWidth,
              maxHeight: maxBodyHeight, width: Metrics.notchExpandedWidth })
        readonly property int expandedWidth: expandedSize.width
        readonly property real overviewHeight: expandedSize.height

        // The floor is the collapsed width the body last came to rest at, not
        // the one it is heading for: with the new one a strip that grew - a
        // workspace opened, one more dot - snapped wider in a single frame
        // and only its shrinking was animated, which read as the notch
        // jumping about (measured live on 15.10.: 254 -> 302 px in one frame,
        // back over twelve). Collapsing still never springs below the strip.
        property real restingCollapsedWidth: 0
        // Later, not inside the change: the floor is part of `value`'s own
        // binding, and moving it from its change handler was a binding loop.
        function settleCollapsedWidth() {
            if (!expanded && !displaying && !paging && Math.abs(bodyWidth.value - collapsedWidth) < 0.5)
                restingCollapsedWidth = collapsedWidth
        }
        Connections {
            target: bodyWidth
            function onValueChanged() { Qt.callLater(window.settleCollapsedWidth) }
        }
        // The body along its edge (`bodyWidth`) and away from it
        // (`bodyHeight`): the width and the height on the top, the height and
        // the width on a side, where the tab opens into a card as narrow as
        // the stacked overview (NotchSimple `vertical`) and as tall.
        readonly property real sideOpenAcross: Math.max(Metrics.notchSideMinWidth, Math.min(Metrics.notchSideMaxWidth,
            overviewLoader.item ? overviewLoader.item.implicitWidth : Metrics.notchSideMinWidth))
        readonly property real sideOpenAlong: Math.min(maxBodyHeight, overviewLoader.item ? overviewLoader.item.implicitHeight : tab.length)
        NotchValue { id: bodyWidth
                     instant: window.settlesAtOnce
                     minimum: window.side ? Math.min(window.tab.length, to)
                         : Math.min(window.collapsedWidth, window.restingCollapsedWidth || window.collapsedWidth, to)
                     to: window.side ? (window.expanded ? window.sideOpenAlong : window.tab.length)
                         : window.expanded ? window.expandedWidth
                         : window.displaying ? window.displayWidth
                         : window.paging ? window.pageWidth : window.collapsedWidth }
        // The body may use the whole surface but its bottom margin, so the
        // clamp and the surface can never drift apart.
        readonly property real maxBodyHeight: Metrics.notchSurfaceHeight - Metrics.spaceXl
        // The collapsed height and radius are the user's (NotchService.body*:
        // the theme's tokens unless a preset - Classic - says otherwise); the
        // expanded shape keeps the theme's own.
        NotchValue { id: bodyHeight; instant: window.settlesAtOnce
                     minimum: window.side ? Math.min(window.tab.depth, to) : NotchService.bodyHeight
                     to: window.side ? (window.expanded ? window.sideOpenAcross : window.tab.depth)
                         : window.expanded ? window.overviewHeight
                         : window.displaying ? window.displayHeight : NotchService.bodyHeight }
        NotchValue { id: bodyEar; minimum: Metrics.notchEar; instant: window.settlesAtOnce; to: window.expanded ? Metrics.notchExpandedEar : Metrics.notchEar }
        // The collapsed corners at no more than half the body's height (the
        // height is a slider, the radius its own number; Logic.collapsedRadius
        // says why clamped and not scaled). The outline and the shadow both
        // take it from here; the pill is round at its ends anyway.
        // On a side the tab is round on its far side (the outline caps it at
        // the depth less the ear).
        readonly property real collapsedRadius: side ? tab.depth
            : Logic.collapsedRadius(NotchService.drawnBodyRadius, NotchService.bodyHeight)
        NotchValue { id: bodyRadius; minimum: window.collapsedRadius; instant: window.settlesAtOnce; to: window.expanded ? Metrics.notchExpandedRadius : window.collapsedRadius }
        // The body's geometry, shared by the outline, the pill and the shadow.
        readonly property var bodyShape: Logic.geometry(window.centreX - window.surfaceX,
            bodyWidth.value, bodyHeight.value, bodyEar.value, bodyRadius.value)

        screen: modelData
        visible: mapped && !remapping
        color: "transparent"
        anchors.top: true
        anchors.left: !anchoredHome
        // On a side the surface is the top one turned: as tall as that one
        // is wide, at the left or the right edge.
        readonly property real topSurfaceWidth: Metrics.notchMaxExpandedWidth + Metrics.notchExpandedEar * 2 + Metrics.spaceXxl * 2
        margins.left: side ? (edge === "left" ? 0 : Math.max(0, screenW - width)) : anchoredHome ? 0 : surfaceX
        margins.top: side ? surfaceX : 0
        implicitWidth: side ? Metrics.notchSurfaceHeight : topSurfaceWidth
        implicitHeight: side ? topSurfaceWidth : Metrics.notchSurfaceHeight
        // Setting exclusiveZone switches Quickshell to ExclusionMode.Normal, so
        // "no reserve" is a zone of 0 rather than ExclusionMode.Ignore.
        // The gap Hyprland puts back is the mode's own (Settings > Appearance >
        // "Gap to screen edge", sent as gaps_out), not a fixed 12: at 0 a
        // window ran under the notch, at 60 it stood far below it. Off home
        // (round 25) the band is NotchReserve's: a surface anchored to a
        // corner keeps no zone.
        // Off home it stands at the very edge, over its own band (which
        // NotchReserve keeps), not pushed below it: a zone of -1 is the
        // protocol's "ignore the others' zones" (ExclusionMode.Ignore alone
        // was overridden by the zone this binds).
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: !anchoredHome ? -1 : NotchService.reserve
            ? Logic.reserveHeight(NotchService.shape, NotchService.bodyHeight,
                                  Metrics.notchPillMargin, SettingsService.gapsOut) : 0
        WlrLayershell.namespace: "buchhwin-notch"
        // Hyprland hides the Top layer under fullscreen windows; "Always show"
        // moves the notch to the Overlay layer while one is fullscreen.
        WlrLayershell.layer: fullscreenShown ? WlrLayer.Overlay : WlrLayer.Top

        // Nothing at all while hidden for a fullscreen window: an empty region
        // passes every click through to the window, whatever the compositor
        // does with the layer under it.
        mask: Region { item: !window.active ? null : window.autoHide && !window.revealed ? stripArea : maskArea }

        onWantExpandedChanged: {
            if (wantExpanded) {
                collapseTimer.stop()
                expanded = true
                // Under a panel that goes back into it: all there at once.
                if (returning) { contentTimer.stop(); contentShown = true }
                else contentTimer.restart()
            } else {
                contentTimer.stop()
                contentShown = false
                collapseTimer.restart()
            }
            startClockFlight(wantExpanded ? 1 : -1)
        }

        // ---- the clock that travels (round 24) ------------------------------
        // One clock: the strip's time grows into the open notch's (either
        // look's) and back, moving with the shape that carries it
        // (`progress` is how far the body's width has come), never fading
        // out and in. Both real clocks are hidden while `clockFlight` (1 out,
        // -1 back); the flying one is drawn above the content. Only in Full
        // motion; nothing of it runs at rest.
        property int clockFlight: 0
        property real flightFrom: 0
        readonly property bool clockTravels: Animations.motionEnabled && active && !side
            && strip.clockItem !== null && !NotchService.arranging
        function placeIn(item, target) {
            if (!item) return null
            const point = item.mapToItem(target, 0, 0)
            return { x: point.x, y: point.y, size: item.pixelSize, color: item.color, weight: item.weight,
                     alpha: Effects.notchClockGlass }
        }
        readonly property Item openClock: overviewLoader.item && overviewLoader.item.clock ? overviewLoader.item.clock : null
        function stripClockPlace() { return placeIn(strip.clockItem, hitArea) }
        function simpleClockPlace() { return placeIn(openClock, hitArea) }
        // On the screen, for a panel the clock flies into or out of
        // (NotchService.clockPlace): the strip's, or the open notch's while
        // it is open.
        function clockScreenPlace(kind) {
            // A tab on a side has no time in it, only its dot: a panel's clock
            // comes out of the open card's, or fades.
            const item = kind === "strip" ? (side ? null : strip.clockItem) : expanded ? openClock : null
            const place = placeIn(item, null)
            if (!place) return null
            place.x += reportOrigin.x
            place.y += reportOrigin.y
            return place
        }
        function startClockFlight(direction) {
            if (!clockTravels || settlesAtOnce || displaying || paging) { clockFlight = 0; return }
            // An open look without a clock (the arranged one, arranged so):
            // nothing to fly to.
            if (!openClock) { clockFlight = 0; return }
            // Turned round half-way: from where it is now.
            const was = clockFlight !== 0 ? clockFlyer.place() : null
            clockFlyer.source = was ? (() => was) : direction > 0 ? stripClockPlace : simpleClockPlace
            clockFlyer.target = direction > 0 ? simpleClockPlace : stripClockPlace
            flightFrom = bodyWidth.value
            clockFlight = direction
            flightGuard.restart()
        }
        function stepClockFlight() {
            const out = clockFlight > 0
            // A display or a page took the strip's place: nothing to land on.
            if (!out && (displaying || paging)) { clockFlight = 0; return }
            if (Flight.landed(bodyWidth.value, out ? expandedWidth : collapsedWidth,
                              out ? overviewLoader.opacity : collapsedContent.opacity))
                clockFlight = 0
        }
        // Never stuck in the air.
        Timer { id: flightGuard; interval: Animations.popupOpen * 3; onTriggered: window.clockFlight = 0 }
        onClockTravelsChanged: if (!clockTravels) clockFlight = 0

        // ---- back out of a panel (the control center's clock, clicked) -----
        // The notch opens at once, shape and content, underneath the panel
        // that shrinks into it (ShellPanel.closeInto); the panel carries the
        // clock down into this one's place.
        property bool returning: false
        Connections {
            target: NotchService
            function onReturnRequested(name) {
                if (name !== window.screenName) return
                window.clockFlight = 0
                window.returning = true
                returnTimer.restart()
            }
        }
        Timer { id: returnTimer; interval: Animations.popupClose + Animations.hover; onTriggered: window.returning = false }
        // A click on the open notch's time: the control center, out of the
        // notch, the clock flying on into its header.
        function clockToPanel() { openPanel("controlCenter") }

        // Hidden by a fullscreen window: an expansion asked for by a click or
        // over IPC goes with it (round 22), or the overview popped open again
        // by itself when the window left fullscreen.
        onActiveChanged: {
            if (!active) {
                hoverExpanded = false
                openTimer.stop()
                if (!NotchService.arranging) NotchService.collapse(screenName)
            }
            reportPlace()
        }
        onCollapsedWidthChanged: reportPlace()
        onTargetTopChanged: reportPlace()
        onSideChanged: reportPlace()
        Component.onCompleted: {
            restingCollapsedWidth = collapsedWidth
            reportPlace()
            NotchService.setClockFinder(screenName, kind => window.clockScreenPlace(kind))
            // Built while its screen is already held open (the editor
            // arranging, round 22): the handler above does not run for the
            // value a property starts with, and the notch stayed collapsed
            // under an expansion everything else believed in.
            if (wantExpanded) {
                expanded = true
                contentTimer.restart()
            }
        }
        // The screen's width is the other half of the sum, and it is the half
        // that arrives late. The notch is ready as soon as three FileViews
        // have loaded - a frame or two - while the saved display scaling takes
        // a file read, a `hyprctl monitors` process and a round trip to the
        // compositor (DisplayService). Until then Hyprland's `auto` scaling is
        // in force and the logical width is a different number, so a report
        // made at startup and never revisited describes a screen that no
        // longer exists. `collapsedWidth` will not save it either: it only
        // changes when the clock text changes width, and 14:32 to 14:33 does
        // not, so the stale value survives for hours.
        //
        // That is the whole of "after a reboot the notch outline sits too far
        // left": the editor draws the outline from this report while the notch
        // itself is centred by the compositor and stays right. A reload finds
        // the scaling already applied, which is why only a cold boot shows it.
        Connections {
            target: window.modelData
            function onWidthChanged() { window.reportPlace() }
        }
        // Its expansion goes with it (round 22): a screen unplugged, a mode
        // or profile switched with the overview open kept the name in
        // `forcedScreens`, and the notch built for it later started open.
        // The editor's hold stays - it holds every screen until it is done.
        Component.onDestruction: {
            // A notification open in it lets go of its hold too: only
            // closeDisplay gives it back, and a card left held had no expiry
            // in the popup stack or another notch.
            if (displayOpen) closeDisplay()
            LayoutService.reportNotchRect(screenName, null)
            // Its open shape too: shapeRest, which would clear it, dies with
            // the window, and a panel opened later grew out of a notch that
            // was not there (heldOrigin).
            NotchService.setExpandedRect(screenName, null)
            NotchService.setClockFinder(screenName, null)
            NotchService.forget(screenName)
            if (!NotchService.arranging) NotchService.collapse(screenName)
        }

        // The notch surface is only as wide as the notch, and it stands where
        // its margin puts it, so a rectangle mapped to the window is not where
        // the editor - which covers the whole screen - would draw it.
        // Everything the notch reports is offset by this.
        readonly property point reportOrigin: side ? Qt.point(Math.round(margins.left), Math.round(surfaceX))
                                                   : Qt.point(Math.round(surfaceX), 0)

        // The collapsed shape is what panels and notification popups align to,
        // so they do not move while the notch expands.
        //
        // A screen whose width is not known yet gets no rectangle at all. The
        // same lesson as OriginLogic.under, applied to the producer instead of
        // its consumers: a width of zero centres on the left-hand edge, and an
        // answer that is merely wrong is worse than no answer, because every
        // consumer already knows what to do with null and none of them can
        // tell a wrong rectangle from a right one.
        function reportPlace() {
            const screenWidth = modelData ? modelData.width : 0
            // On a side: the tab, against its edge.
            LayoutService.reportNotchRect(screenName, active && screenWidth > 0
                ? (side ? { x: edge === "left" ? 0 : Math.round(screenW - tab.depth), y: Math.round(collapsedCentre - tab.length / 2),
                            width: tab.depth, height: tab.length }
                        : { x: Math.round(collapsedCentre - collapsedWidth / 2), y: targetTop,
                            width: Math.round(collapsedWidth), height: NotchService.bodyHeight })
                : null)
        }

        // `rows` is what the overview's grid draws, by type: the smoke test
        // reads its length to catch an overview that filtered everything
        // away. It used to be the pre-grid overview's header and status rows,
        // which were always there, so that check could never fail.
        readonly property var reportState: ({
            shown: active, revealed: revealed, expanded: expanded, content: contentShown,
            rows: overviewLoader.item ? overviewLoader.item.bodyTypes : [],
            width: Math.round(bodyWidth.to), height: Math.round(bodyHeight.to),
            // The surface's own width and where it starts on the screen. A
            // rectangle the notch reports is in *its* coordinates, so these
            // two are what turn one into a place on the desktop - and a frame
            // in the wrong place is a wrong one of these, not a wrong
            // rectangle.
            surfaceWidth: Math.round(window.width),
            reportX: Math.round(reportOrigin.x),
            // Where it stands, and the strip's width whatever edge it is on
            // (the drag's copy draws the closed top notch from it).
            edge: window.edge, stripWidth: Math.round(window.collapsedWidth),
            // Mapped at home and drawn there: the band (NotchBar) is made only
            // then, so it stands above the notch, never under it.
            home: window.anchoredHome && !window.remapping && window.home,
            // Doing something beyond its closed form: the band goes in.
            busy: window.busy
        })
        // A turn later, not inside the change: the report rewrites
        // `NotchService.states`, `displaying` reads it back and the body's
        // `to` reads `displaying`, so a synchronous report closed the loop
        // that logged "Binding loop detected for property reportState"
        // (and "displaying", "display", "to"; one per start). A Timer and
        // not Qt.callLater: callLater folds calls of the same function, and
        // every screen's notch would share one report.
        onReportStateChanged: reportTimer.restart()
        Timer {
            id: reportTimer
            interval: 0
            onTriggered: NotchService.report(window.screenName, window.reportState)
        }

        // Collapse at once, then open a panel centred below the notch.
        // `args` is what the thing that was clicked wants to say beyond which
        // panel to open - a widget's `actionArgs`, which names the page. The
        // anchor is the notch's own and wins over the widget's; `fromNotch`
        // lets a panel that belongs in the corner (`followClock: false`, the
        // notification list) keep its corner and only grow out of the notch.
        function openPanel(panelId, args) {
            hoverExpanded = false
            openTimer.stop()
            NotchService.collapse(screenName)
            PanelService.open(panelId, Object.assign({}, args || {}, { anchorX: collapsedCentre, fromNotch: true }))
        }

        function buttonAction(action) {
            if (action === "none") return
            if (action === "playPause") { MprisService.togglePlaying(); return }
            window.openPanel(action)
        }

        function remap() {
            if (!visible) { anchoredHome = home; return }
            remapping = true
            remapTimer.restart()
        }
        Connections {
            target: NotchService
            function onReserveChanged() { if (window.anchoredHome) window.remap() }
            // The body height is part of the zone, so a preset that changes
            // it (Classic's 32 for Island's 34) or the Height row maps the
            // surface again too while space is reserved - and the rectangle
            // the panels align to is reported again either way.
            function onBodyHeightChanged() {
                if (NotchService.reserve && window.anchoredHome) window.remap()
                window.reportPlace()
            }
        }
        Timer {
            id: remapTimer
            interval: Animations.notchHoverDelay
            onTriggered: {
                window.anchoredHome = window.home
                window.remapping = false
            }
        }
        // Back at its (new) place and drawn: the drag's copy may go
        // (NotchService.placeSettled). A frame or two after the surface came
        // back, or after the margin alone moved it.
        onPlaceChanged: settleTimer.restart()
        onRemappingChanged: if (!remapping) settleTimer.restart()
        Timer {
            id: settleTimer
            interval: 50
            onTriggered: if (!window.remapping) NotchService.placeSettled(window.screenName)
        }

        // `notch collapse` (and every collapse of this screen) closes an
        // overview the hover opened too (round 22): nothing else but a click
        // does since leaving keeps it.
        Connections {
            target: NotchService
            function onCollapseRequested(name) {
                if (name.length && name !== window.screenName) return
                window.hoverExpanded = false
                openTimer.stop()
            }
        }
        Connections {
            target: PanelService
            function onActiveChanged() {
                if (PanelService.active.length === 0) return
                openTimer.stop()
                // The clock goes on with the panel (the control center's
                // own flight), not back into the strip.
                window.clockFlight = 0
                // Open: it stays as it is until the panel has taken its
                // place (`madeWay`), and closes unseen under it - shrinking
                // first and the panel growing after was two movements for
                // one. A panel that does not come out of the notch lets it
                // close a moment later (handTimer).
                if (window.expanded && !NotchService.arranging) {
                    window.handingOver = true
                    handTimer.restart()
                    return
                }
                window.hoverExpanded = false
                if (!NotchService.arranging) NotchService.collapse(window.screenName)
            }
        }
        property bool handingOver: false
        function finishHandover() {
            if (!handingOver) return
            handingOver = false
            handTimer.stop()
            hoverExpanded = false
            NotchService.collapse(screenName)
        }
        onMadeWayChanged: if (madeWay) Qt.callLater(finishHandover)
        Timer { id: handTimer; interval: Animations.popupOpen; onTriggered: window.finishHandover() }
        // The open shape, told to the panels (NotchService.expandedRects): as
        // it will stand, not frame by frame, and a moment longer than it is
        // open - a panel asks as it opens, which is when the notch closes.
        readonly property var openShape: expanded && active && modelData
            ? (side ? { x: edge === "left" ? 0 : Math.round(screenW - bodyHeight.to), y: Math.round(bodyCentre.to - bodyWidth.to / 2),
                        width: Math.round(bodyHeight.to), height: Math.round(bodyWidth.to) }
                    : { x: Math.round(bodyCentre.to - bodyWidth.to / 2), y: targetTop,
                        width: Math.round(bodyWidth.to), height: Math.round(bodyHeight.to) })
            : null
        onOpenShapeChanged: {
            if (openShape) { shapeRest.stop(); NotchService.setExpandedRect(screenName, openShape) }
            else shapeRest.restart()
        }
        Timer { id: shapeRest; interval: Animations.popupOpen; onTriggered: NotchService.setExpandedRect(window.screenName, null) }

        Timer {
            id: openTimer
            interval: NotchService.openDelay
            onTriggered: if (Logic.hoverMayOpen(hover.hovered, window.swiped, PanelService.active.length > 0, window.holdsHover))
                window.hoverExpanded = true
        }
        // The click that closes the overview (round 21, the user: not leaving
        // it, a click anywhere). Not while the editor arranges the notch (it
        // holds it open) or a panel is open (that closes the overview anyway
        // and catches its own clicks).
        //
        // A focus grab, not a surface (round 22). Round 21 caught the click
        // with a full-screen layer window made on every open and destroyed on
        // every close: a QQuickWindow, a render thread, a GL context and 4K
        // buffers per open (pitfall 50), built in the very turn the morph
        // starts, blended over the screen while open - and only on the notch's
        // own screen, so a click on another monitor left the overview open for
        // good. Hyprland ends a grab on a press outside its windows on any
        // monitor, and the press goes on to what was clicked (pitfall 83): the
        // click on a browser tab under an overview opened by hover now selects
        // the tab too, where the catcher ate it. The grab holds the keyboard
        // while it lasts, so Escape closes the overview as well (hitArea).
        //
        // Only for an overview opened by a click (round 22, the user): one the
        // hover opened closes as the pointer leaves it (`leaveTimer`), as it
        // did before round 21, and holds neither the keyboard nor the clicks.
        readonly property bool forcedHere: NotchService.forcedScreens.indexOf(screenName) >= 0
        readonly property bool catching: wantExpanded && forcedHere && !NotchService.arranging && PanelService.active.length === 0
        Timer {
            id: leaveTimer
            interval: NotchService.closeDelay
            onTriggered: if (window.hoverExpanded && !window.forcedHere && !hover.hovered && !stripHover.hovered
                             && !NotchService.arranging) window.collapseOverview()
        }
        function collapseOverview() {
            hoverExpanded = false
            openTimer.stop()
            NotchService.collapse(screenName)
        }
        HyprlandFocusGrab {
            windows: [window]
            active: window.catching
            onCleared: if (window.catching) window.collapseOverview()
        }

        Timer {
            id: contentTimer
            interval: Animations.notchContentDelay
            onTriggered: window.contentShown = window.wantExpanded
        }
        Timer {
            id: collapseTimer
            interval: Math.round(Animations.notchContentFade * 0.6)
            onTriggered: if (!window.wantExpanded) window.expanded = false
        }

        // A shadow under the notch, so it sits on the screen instead of being
        // painted onto it. Cast from a plain rounded rectangle rather than
        // from the outline itself: the springs move every frame, and putting
        // a Shape through a layer and a blur on each of them is the cost
        // ShellPanel avoids the same way. The ears are left out - they are
        // concave cuts into the top edge, where there is nothing to fall on.
        //
        // A plain rectangle that follows the springs is still a layer and a
        // blur per frame of the morph. So, as in ShellPanel, the caster takes
        // the shape the springs are *heading for* - the same target geometry
        // the input mask is cut from, which changes twice per morph rather
        // than once per frame - and the effect is scaled and moved onto the
        // body as it springs. The scale works from the caster's top-left
        // corner, and the top edge is the one edge the two shapes share, so
        // only x needs an offset: how far the body's left edge is from the
        // target's. At rest the two shapes are the same and the picture is
        // the one drawn before. `staticShadow: false` is the way back to the
        // per-frame shadow.
        property bool staticShadow: true
        readonly property var targetShape: Logic.geometry(bodyCentre.to - window.surfaceX,
            bodyWidth.to, bodyHeight.to, bodyEar.to, bodyRadius.to)
        readonly property var shadowShape: staticShadow ? targetShape : bodyShape
        // The caster reaches above the top edge by the corner radius, so the
        // notch's square top corners cast nothing onto the screen; the pill
        // is detached and rounded all the way round.
        readonly property real shadowReach: window.pill ? 0 : NotchService.drawnBodyRadius
        Rectangle {
            id: shadowCaster
            visible: false
            x: window.shadowShape.left
            y: window.targetTop - window.shadowReach
            width: Math.max(0, window.shadowShape.right - window.shadowShape.left)
            height: Math.max(0, window.shadowShape.bottom + window.shadowReach)
            topLeftRadius: window.pill ? window.shadowShape.radius : 0
            topRightRadius: window.pill ? window.shadowShape.radius : 0
            bottomLeftRadius: window.shadowShape.radius
            bottomRightRadius: window.shadowShape.radius
            color: Colors.shadow
            layer.enabled: true
        }
        MultiEffect {
            visible: window.active && !window.side && (!window.barred || window.busy)
            opacity: window.shownOpacity
            source: shadowCaster
            anchors.fill: shadowCaster
            shadowEnabled: true
            shadowColor: Colors.shadow
            blurMax: Effects.elevation2Max
            shadowBlur: Effects.elevation2Blur
            shadowOpacity: Effects.elevation2Opacity
            shadowVerticalOffset: Effects.elevation2Offset
            // Masked by the caster, inverted: only what falls outside the
            // notch is drawn, so the shape is not darkened from underneath.
            maskEnabled: true
            maskSource: shadowCaster
            maskInverted: true
            // Scale about the corner, then translate - not `scale`, which
            // works from the centre and so from the padding too (ShellPanel
            // has the whole of it): the body's rect over the caster's.
            transform: [
                Scale {
                    origin.x: 0
                    origin.y: 0
                    xScale: window.staticShadow
                        ? (window.bodyShape.right - window.bodyShape.left) / Math.max(1, shadowCaster.width) : 1
                    yScale: window.staticShadow
                        ? (window.bodyShape.bottom + window.shadowReach) / Math.max(1, shadowCaster.height) : 1
                },
                Translate { x: window.staticShadow ? window.bodyShape.left - shadowCaster.x : 0 },
                Translate { y: window.hiddenShift }
            ]
        }

        // The outline as path elements instead of a PathSvg: the springs move
        // every frame and an SVG string would be built and parsed again for
        // each one. NotchLogic.geometry stays the pure, unit-tested part.
        // A pill is the same thing detached from the top edge: a rounded
        // rectangle instead of an outline with concave ears. Everything else -
        // what it carries, how it expands, where panels open - is unchanged.
        // Where the shape's top settles (what the mask and the reports use),
        // and where it is drawn on the way between attached and a pill.
        readonly property int targetTop: Logic.pillTop(drawnShape, Metrics.notchPillMargin)
        readonly property real shapeTop: Metrics.notchPillMargin * pillProgress

        Rectangle {
            opacity: window.shownOpacity * window.pillProgress
            transform: Translate { y: window.hiddenShift }
            visible: window.pillProgress > 0 && window.active && !window.side
            x: window.bodyShape.left
            y: window.shapeTop
            width: Math.max(0, window.bodyShape.right - window.bodyShape.left)
            height: Math.max(0, window.bodyShape.bottom)
            radius: Logic.pillRadius(height, NotchService.drawnBodyRadius, Metrics.notchExpandedRadius, window.expanded)
            color: Colors.notch
            border.width: Metrics.borderWidth
            border.color: Colors.notchPillOutline
        }

        // The outline is built again each time the window is shown. A Shape
        // drawn by the CurveRenderer keeps its last geometry across an unmap
        // and map of the layer surface - remapped for a reserve change, and
        // until 16.10. unmapped for every fullscreen window - and paints the
        // body where it was when the window went away, until the next morph
        // changes the path. Seen as the notch coming back with its body half
        // off the left edge while the clock and the shadow, which read the
        // geometry directly, were in the right place; a hover (a morph) put
        // it right. A fullscreen window now hides the content and keeps the
        // surface, and the outline is still let go and built again with the
        // content: a Shape is cheap, a stale outline is not.
        Loader {
            opacity: window.shownOpacity
            transform: Translate { y: window.hiddenShift + window.shapeTop }
            active: window.pillProgress < 1 && window.visible && window.active && !window.side
            anchors.fill: parent
            sourceComponent: Shape {
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    id: outline
                    readonly property var shape: window.pillProgress > 0
                        ? Object.assign({}, window.bodyShape, { ear: window.bodyShape.ear * (1 - window.pillProgress) })
                        : window.bodyShape

                    fillColor: Colors.notch
                    strokeWidth: -1
                    strokeColor: "transparent"
                    startX: outline.shape.left - outline.shape.ear
                    startY: 0
                    // Concave ear into the top edge, down to the bottom corners.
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
        }

        // ---- on a side (stage 2): the tab and its card --------------------
        // The notch's outline on the left or right edge (EdgeShapeLogic, the
        // dock's on the edge), its far side round: closed a small half-round
        // tab with a dot, open a card as narrow as the stacked overview.
        // Along the edge from `sideStart` to `sideEnd`, `bodyHeight` deep.
        readonly property real sideStart: centreX - surfaceX - bodyWidth.value / 2
        readonly property real sideEnd: sideStart + bodyWidth.value
        // The shadow as the dock's on the edge casts it: a rectangle reaching
        // past the edge by the radius, masked to what falls outside the body,
        // offset away from the edge. It follows the body (a layer and a blur
        // per frame only while the tab opens or closes).
        Rectangle {
            id: sideShadowCaster
            visible: false
            readonly property real reach: bodyRadius.value
            x: window.edge === "left" ? -reach : window.width - bodyHeight.value
            y: window.sideStart
            width: bodyHeight.value + reach
            height: Math.max(0, bodyWidth.value)
            topLeftRadius: window.edge === "right" ? Math.min(bodyRadius.value, width / 2, height / 2) : 0
            bottomLeftRadius: topLeftRadius
            topRightRadius: window.edge === "left" ? Math.min(bodyRadius.value, width / 2, height / 2) : 0
            bottomRightRadius: topRightRadius
            color: Colors.shadow
            layer.enabled: window.side && window.active
        }
        MultiEffect {
            visible: window.side && window.active
            opacity: window.shownOpacity
            source: sideShadowCaster
            anchors.fill: sideShadowCaster
            shadowEnabled: true
            shadowColor: Colors.shadow
            blurMax: Effects.elevation2Max
            shadowBlur: Effects.elevation2Blur
            shadowOpacity: Effects.elevation2Opacity
            shadowHorizontalOffset: window.edge === "left" ? Effects.elevation2Offset : -Effects.elevation2Offset
            maskEnabled: true
            maskSource: sideShadowCaster
            maskInverted: true
            transform: Translate { x: window.hiddenShiftX }
        }
        Loader {
            opacity: window.shownOpacity
            transform: Translate { x: window.hiddenShiftX }
            active: window.side && window.visible && window.active
            anchors.fill: parent
            sourceComponent: Shape {
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    id: sideOutline
                    readonly property var shape: EdgeShape.outline(window.edge, window.sideStart, window.sideEnd,
                        bodyHeight.value, bodyEar.value, bodyRadius.value, window.width, window.height, true)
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
        }

        // The input region is handed to the compositor on every change, so it
        // follows the morph target instead of the springing value: it is
        // committed twice per morph rather than once per frame, and the
        // pointer is already inside the expanded shape while it grows.
        // On a side the same, turned: against the edge, the ears above and
        // below.
        Item {
            id: maskArea
            readonly property real along: Math.round(bodyWidth.to + bodyEar.to * 2)
            readonly property real across: window.side && !window.expanded
                ? Math.max(Metrics.notchSideGrab, Math.round(bodyHeight.to)) : Math.max(1, Math.round(bodyHeight.to))
            x: window.side ? (window.edge === "left" ? 0 : window.width - width) : bodyCentre.to - window.surfaceX - width / 2
            y: window.side ? bodyCentre.to - window.surfaceX - height / 2 : window.targetTop
            width: window.side ? across : along
            height: window.side ? along : across
        }
        // The strip at the top edge that brings a hidden notch in: as wide as
        // the collapsed shape with its ears, two pixels tall. It is the input
        // region while the notch is hidden, nothing more.
        Item {
            id: stripArea
            x: window.side && window.edge === "right" ? window.width - width : maskArea.x
            y: window.side ? maskArea.y : 0
            width: window.side ? Metrics.dockEdgeStrip : maskArea.width
            height: window.side ? maskArea.height : Metrics.dockEdgeStrip
        }
        // The pointer on the surface at all, wherever the mask lets it in: the
        // strip while hidden, the body while shown. On the whole surface, as
        // the dock's is (Dock.qml, pitfall 100): a handler on the two-pixel
        // strip alone never saw the pointer. Resting there arms the notch
        // after a moment; leaving lets go, unless the body itself holds it.
        Item {
            anchors.fill: parent
            HoverHandler {
                id: stripHover
                enabled: window.autoHide
                onHoveredChanged: {
                    if (hovered && window.revealed) window.armed = true
                    else if (hovered) revealTimer.restart()
                    else if (!hover.hovered) {
                        revealTimer.stop()
                        window.armed = false
                    }
                }
            }
        }

        // The shape including its ears: hover and clicks. The content items
        // are children so hovering them keeps the notch open.
        Item {
            id: hitArea
            // The keys while the overview's grab holds them (`catching`):
            // Escape closes it, from the overview's controls too.
            focus: true
            Keys.onEscapePressed: if (window.expanded) window.collapseOverview()
            visible: window.active
            opacity: window.shownOpacity
            transform: Translate { x: window.hiddenShiftX; y: window.hiddenShift }
            readonly property real along: Math.max(bodyWidth.value + bodyEar.value * 2, maskArea.along)
            readonly property real across: Math.max(1, bodyHeight.value, maskArea.across)
            x: window.side ? (window.edge === "left" ? 0 : window.width - width) : window.centreX - window.surfaceX - width / 2
            y: window.side ? window.centreX - window.surfaceX - height / 2 : window.shapeTop
            width: window.side ? across : along
            height: window.side ? along : across

            // Moving it (round 25): the left button held on it and moved -
            // a click stays a click. The press is the notch's own, so the
            // moves and the release come here wherever the pointer goes;
            // NotchDrag draws it meanwhile (NotchService.pickUp). Over the
            // arranged overview, whose blocks may be sliders, only while it
            // is closed; never while the editor arranges it.
            DragHandler {
                id: mover
                target: null
                acceptedButtons: Qt.LeftButton
                // Begun within a few pixels: the side's tab is narrow, and a
                // pointer that leaves it before the drag has begun is gone
                // (no grab for a layer surface). A click stays a click.
                dragThreshold: 4
                // Once dragging, it stays on whatever the notch turns into
                // under it (it closes as it is picked up).
                enabled: active || (window.active && !NotchService.arranging && !window.barred
                                    && (!window.expanded || window.simple || window.side))
                function screenPoint() {
                    const point = centroid.scenePosition
                    return { x: point.x + window.reportOrigin.x, y: point.y + window.reportOrigin.y }
                }
                // Only the pick-up: the pointer leaving the notch ends this
                // handler's grab (no pointer grab for a layer surface), so
                // the moves come from NotchDrag's overlay after that and the
                // drop from hyprland.lua's bind on the button's release.
                onActiveChanged: if (active) {
                    const point = screenPoint()
                    NotchService.pickUp(window.screenName, point.x, point.y)
                }
                onCentroidChanged: if (active && NotchService.dragHeld && NotchService.dragScreen === window.screenName) {
                    const point = screenPoint()
                    NotchService.dragTo(point.x, point.y)
                }
            }

            HoverHandler {
                id: hover
                onHoveredChanged: {
                    if (hovered) {
                        // On a revealed notch the pointer holds it; a hidden
                        // one is reached through its strip alone.
                        if (window.revealed) window.armed = true
                        pageReturn.stop()
                        leaveTimer.stop()
                        // On a side only a click opens it (the user: not
                        // under a pointer that passes while working).
                        if (NotchService.expandOnHover && !window.hoverExpanded && !window.side) openTimer.restart()
                    } else {
                        if (!stripHover.hovered) window.armed = false
                        window.swiped = false
                        openTimer.stop()
                        // Leaving closes an overview the hover opened (round
                        // 22, the user); one a click opened waits for a click
                        // elsewhere (`catching`).
                        if (window.hoverExpanded && !window.forcedHere) leaveTimer.restart()
                        if (window.page !== 0) pageReturn.restart()
                    }
                }
            }

            // Collapsed: a click opens the overview, or the dashboard where
            // the overview never opens (NotchLogic.clickResult).
            // The middle and the right button do what their own settings say,
            // nothing unless they are set; unset, they put away a notification
            // the notch shows.
            MouseArea {
                anchors.fill: parent
                enabled: !window.expanded
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    if (mouse.button === Qt.LeftButton && window.showingNotification) window.toggleDisplay()
                    else if (mouse.button === Qt.LeftButton && window.paging && window.page < 0
                             && window.pageContent && window.pageContent.join)
                        CalendarService.join(window.pageContent.join)
                    else if (mouse.button === Qt.LeftButton && window.paging)
                        window.openPanel(window.page > 0 ? "mediaPopup" : "dashboard")
                    // A notification in the notch goes on a right or middle
                    // click while that button has nothing else to do: a
                    // critical one has no timer and held the notch - clock,
                    // strip and pages - until it was dismissed in the centre.
                    // It stays in the history, the bell lit.
                    else if (window.showingNotification
                             && ((mouse.button === Qt.RightButton && NotchService.rightAction === "none")
                                 || (mouse.button === Qt.MiddleButton && NotchService.middleAction === "none")))
                        NotificationService.hidePopup(NotificationService.notchPopup)
                    else if (mouse.button === Qt.MiddleButton) window.buttonAction(NotchService.middleAction)
                    else if (mouse.button === Qt.RightButton) window.buttonAction(NotchService.rightAction)
                    // Grown into the band: its clock is the band's, and a
                    // click on it opens the time and the calendar, as a
                    // bar's clock does - out of the band (the user, 15.12.).
                    else if (window.barred) window.openPanel(WidgetRegistry.actionOf("clock"))
                    // A notch that came in from the edge opens on a click,
                    // whatever the click does on one that is always there.
                    else if (window.autoHide || window.side || NotchService.clickResult === "expand")
                        NotchService.expand(window.screenName)
                    else window.openPanel("dashboard")
                }
            }

            WheelHandler {
                enabled: NotchService.swipe && !window.expanded && !window.displaying && !window.side
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    // A hand that scrolls is paging, not resting: the hover
                    // does not open the overview under it until it leaves.
                    window.swiped = true
                    openTimer.stop()
                    window.swipePosition = Math.max(-1, Math.min(1, window.swipePosition
                        + Logic.swipeStep(event.pixelDelta.x, event.pixelDelta.y, event.angleDelta.x, event.angleDelta.y)))
                    swipeSettle.restart()
                }
            }

            // A page, in the strip's place: the same row the display uses.
            Loader {
                id: pageLoader
                x: (hitArea.width - width) / 2
                width: Math.max(0, bodyWidth.value)
                height: NotchService.bodyHeight
                clip: true
                active: window.paging || opacity > 0
                opacity: window.paging ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Animations.notchContentFade; easing.type: Animations.easing } }
                sourceComponent: NotchDisplayContent {
                    anchors.horizontalCenter: parent.horizontalCenter
                    content: window.pageContent || ({})
                }
            }

            // The display, in the notch's own place. It fades over the strip
            // rather than replacing it, so the clock is still there underneath
            // and comes back without a second morph.
            Loader {
                id: displayLoader
                x: (hitArea.width - width) / 2
                width: Math.max(0, bodyWidth.value)
                height: Math.max(NotchService.bodyHeight, bodyHeight.value)
                clip: true
                active: window.displaying || opacity > 0
                opacity: window.displaying ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Animations.notchContentFade; easing.type: Animations.easing } }
                sourceComponent: NotchDisplayContent {
                    anchors.horizontalCenter: parent.horizontalCenter
                    content: window.displayContent || ({})
                    open: window.displayOpen
                }
            }

            // Collapsed content: the strip the user arranged - the time by
            // default, and while a timer runs its chip leading it.
            Item {
                id: collapsedContent
                x: (hitArea.width - width) / 2
                width: window.collapsedWidth
                height: NotchService.bodyHeight
                opacity: window.expanded || window.displaying || window.paging ? 0 : 1
                // Kept laid out while the clock flies back into it: hidden,
                // the strip's row puts nothing in place, and the clock flew
                // to where its time was not. Never on a side, whose tab
                // shows its dot alone.
                visible: !window.side && (opacity > 0 || window.clockFlight !== 0)
                Behavior on opacity { enabled: !window.unseen; NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }

                NotchStrip {
                    id: strip
                    anchors.centerIn: parent
                    // The size step (Settings > Bar & notch > Size).
                    scaleFactor: NotchService.sizeScale
                    // While the notch is expanded the overview carries the
                    // strip and this one is not on screen. Both would report
                    // under the same keys, and this one - restarted by every
                    // frame of the morph - would win and report nothing.
                    screenName: window.expanded ? "" : window.screenName
                    // Its widgets' screen stays this window's, expanded or not.
                    widgetScreen: window.screenName
                    // No screen under a fullscreen window: the dock draws
                    // nothing there (Dock.qml), so a notch that stays over it
                    // (notch.fullscreen "show") keeps the time it would
                    // otherwise leave to the taskbar.
                    ownerScreen: window.fullscreenOn ? "" : window.screenName
                    reportOrigin: window.reportOrigin
                    clockHidden: window.clockFlight !== 0 || NotchService.heldClocks[window.screenName] === true
                }
            }

            // On a side, closed: the dot, in the accent, alone in its tab.
            Rectangle {
                visible: window.side
                opacity: window.expanded ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                width: Metrics.notchEdgeDot
                height: width
                radius: width / 2
                x: (window.edge === "left" ? bodyHeight.value / 2 : hitArea.width - bodyHeight.value / 2) - width / 2
                y: (hitArea.height - height) / 2
                color: Colors.accent // style: the tab's one sign
            }

            // Expanded content, clipped to the body while it grows; on a side
            // against the edge, the body turned.
            Item {
                x: window.side ? (window.edge === "left" ? 0 : hitArea.width - width) : (hitArea.width - width) / 2
                y: window.side ? (hitArea.height - height) / 2 : 0
                width: Math.max(0, window.side ? bodyHeight.value : bodyWidth.value)
                height: Math.max(0, window.side ? bodyWidth.value : bodyHeight.value)
                clip: true

                Loader {
                    id: overviewLoader
                    x: window.side ? (window.edge === "left" ? 0 : parent.width - width) : (parent.width - window.expandedWidth) / 2
                    y: window.side ? (parent.height - height) / 2 : 0
                    width: window.side ? window.sideOpenAcross : window.expandedWidth
                    active: window.expanded || opacity > 0
                    opacity: window.contentShown ? 1 : 0
                    Behavior on opacity {
                        enabled: !window.settlesAtOnce
                        NumberAnimation { duration: Animations.notchContentFade; easing.type: Animations.easing }
                    }
                    sourceComponent: window.side ? sideOverview : window.simple ? simpleOverview : arrangedOverview
                    Component { id: arrangedOverview; NotchOverview { notch: window; clockHidden: window.clockFlight !== 0 } }
                    Component {
                        id: simpleOverview
                        NotchSimple {
                            notch: window
                            clockHidden: window.clockFlight !== 0
                            onClockClicked: window.clockToPanel()
                        }
                    }
                    // On a side, either look: the simple one stacked (an
                    // arranged grid would not stand on its end).
                    Component {
                        id: sideOverview
                        NotchSimple {
                            notch: window
                            vertical: true
                            onClockClicked: window.clockToPanel()
                        }
                    }
                }
            }

            // The clock in flight between the strip and the open notch.
            ClockFlight {
                id: clockFlyer
                flying: window.clockFlight !== 0
                progress: Flight.progressOf(bodyWidth.value, window.flightFrom,
                    window.clockFlight > 0 ? window.expandedWidth : window.collapsedWidth)
                text: Logic.timeText(WallClock.minute, SettingsService.twelveHourClock)
                onStepped: window.stepClockFlight()
            }
        }
    }
}
