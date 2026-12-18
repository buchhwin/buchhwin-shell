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
import "../../services/appearance/FlightLogic.js" as Flight
import "../../services/appearance/EdgeShapeLogic.js" as EdgeShape

// The notch at the top centre of every screen, showing its strip (the time by default). Dragged
// with ALT and the left button (NotchDrag) it stands anywhere along the top edge as a pill. A
// click morphs it into the open notch (NotchPages; NotchSimple stacked on a side). The surface
// is sized for the expanded shape; input reaches only the shape. Panels opened by hotkeys
// appear centred below the collapsed notch (LayoutService.notchRect).
Variants {
    model: LayoutService.loaded ? Quickshell.screens : []

    PanelWindow {
        id: window
        required property var modelData
        readonly property string screenName: modelData.name
        readonly property bool fullscreenOn: HyprlandService.fullscreenOn(modelData)
        readonly property bool hiddenForFullscreen: fullscreenOn
        // An expansion asked for while hidden (IPC) is dropped as well, or the notch popped
        // open by itself, with its focus grab, as the window left fullscreen.
        onHiddenForFullscreenChanged: NotchService.collapse(screenName)
        // Mapped once the layout and the settings are read; drawn and taking input only while
        // no fullscreen window hides it. The surface is never unmapped for a fullscreen window:
        // Quickshell destroys a hidden layer window (a new window, render thread and GL context
        // on every toggle) and the zone would go to 0 and back, laying the app out twice. Only
        // the content goes (`active`), the mask is empty, and the zone stays - Hyprland draws
        // no Top layer over a fullscreen window anyway.
        readonly property bool mapped: LayoutService.loaded && SettingsService.loaded
        readonly property bool active: mapped && !hiddenForFullscreen
        // A mapped layer surface keeps its exclusive zone and its anchors, so
        // a change of "Reserve space", of the zone's height (the body, the
        // window gap) or of home maps the surface again.
        property bool remapping: false

        // ---- where it stands ------------------------------------------------
        // The stored place of this screen's notch (NotchService.storedPlace). At home (top
        // centre) the surface is anchored at the top, centred by the compositor and keeps its
        // band free; elsewhere it is anchored top left, moved by its margin, and keeps nothing.
        // A mapped layer surface takes neither new anchors nor a new zone, so going home or
        // leaving it remaps the surface - only on a drop, under NotchDrag's copy. Off home the
        // band is kept by NotchReserve, which exists only then (a second surface everywhere
        // costs 2 threads and 1.7 MB per screen).
        readonly property var place: NotchService.shownPlace(screenName)
        readonly property bool home: Logic.isHome(place)
        // Grown into a bar (SUPER+R, NotchBar): the notch stays at home and is not picked up;
        // the band, which casts the shadow for both, stands round it. While the notch is
        // `busy`, the band goes back into it.
        readonly property bool barred: NotchService.barShownOn(screenName)
        onBarredChanged: if (barred) NotchService.collapse(screenName)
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
        // The shape it is drawn as: attached at home, a pill elsewhere on
        // the top, the half-round tab on a side.
        readonly property string drawnShape: Logic.placedShape(place)
        readonly property bool pill: drawnShape === "pill"
        readonly property real screenW: modelData ? modelData.width : 0
        readonly property real screenH: modelData ? modelData.height : 0
        // Along its edge: the screen's width on the top, its height on a side.
        readonly property real screenAlong: side ? screenH : screenW
        // The closed tab on a side (NotchLogic.sideTab): its depth from the
        // edge and its length along it.
        readonly property var tab: Logic.sideTab(NotchService.bodyHeight)
        // How far it keeps from the screen's ends: a pill its top margin, the
        // tab from the screen's corners.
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
        // Attached -> pill and back, as it is pulled off home or snaps in:
        // the pill fades in over the outline, which loses its ears and moves
        // down by the pill's margin under it.
        property real pillProgress: pill ? 1 : 0
        // Whether the side's shapes or the top's are drawn.
        Behavior on pillProgress {
            enabled: Animations.enabled && !window.settlesAtOnce && !window.dragging && !window.covered
            NumberAnimation { duration: Animations.hover; easing.type: Animations.easing }
        }

        // ---- the open notch's pages -----------------------------------------
        // The open notch is paged up and down (NotchPages): Start, and the pages that have
        // something to show (NotchLogic.shownPages). One wheel notch or touchpad gesture
        // is a page (NotchLogic.pageScroll); the dots go straight to one. Every open starts on
        // Start. Never on a side, whose card is Start alone.
        property string page: "start"
        // 1 when the page shown came from above (the next one), -1 from below.
        property int pageDirection: 1
        // Asked while its content is built, the fade out included: a page
        // left mid-fade turned to Start under it.
        readonly property var pageList: (wantExpanded || expanded || overviewLoader.active) && !side
            ? Logic.shownPages({ media: MprisService.hasPlayer || NotchService.mediaPreview, weather: WeatherService.hasData })
            : ["start"]
        // A page that leaves while it shows (the player gone) turns to Start.
        onPageListChanged: if (wantExpanded && pageList.indexOf(page) < 0) showPage("start")
        function showPage(name) {
            const to = pageList.indexOf(name)
            if (to < 0 || name === page) return
            // A page no longer in the list (the player gone) was below Start and every page
            // after it: what comes, comes from above.
            const from = pageList.indexOf(page)
            pageDirection = from >= 0 && to > from ? 1 : -1
            page = name
        }
        // A wheel or a touchpad over the open notch; not while it is being
        // moved (NotchService.dragArmed), and the move takes no wheel.
        property var pageScroll: Logic.pageScrollRest()
        function scrollPages(event) {
            const wheel = Logic.isWheelNotch(event.angleDelta.y, event.phase === Qt.NoScrollPhase)
            const next = wheel ? Logic.wheelPages(pageScroll, event.angleDelta.y)
                               : Logic.pageScroll(pageScroll, event.pixelDelta.y, event.angleDelta.y, event.phase === Qt.ScrollBegin)
            pageScroll = next
            pageScrollSettle.restart()
            let to = page
            for (let turned = 0; turned < Math.abs(next.step); ++turned) to = Logic.pageAfter(pageList, to, next.step)
            if (to !== page) showPage(to)
        }
        Timer {
            id: pageScrollSettle
            interval: Logic.PAGE_SCROLL.settleMs
            onTriggered: window.pageScroll = Logic.pageScrollRest()
        }
        Connections {
            target: NotchService
            function onPageRequested(name, which) { if (name === window.screenName) window.showPage(which) }
        }
        // The keys, for the Notes and the Timer page alone: while one shows, a click on it
        // gives the notch the keyboard (OnDemand), and turning away or closing gives it back.
        // `typing` is the page's: a field of it has the keys, and a press held and moved
        // selects text rather than turning the page. Read from the page shown alone
        // (NotchPages), so a page still sliding out never speaks for the one coming in.
        readonly property bool takesKeys: expanded && !side && (page === "notes" || page === "timer")
        WlrLayershell.keyboardFocus: takesKeys ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        readonly property bool typing: overviewLoader.item !== null && overviewLoader.item.typing === true

        // A panel that came out of the notch stands in for it (Settings:
        // "Panels open: Out of the notch"), so the notch on that screen makes
        // way while it is open and comes back as the panel shrinks into it.
        readonly property bool madeWay: PanelService.overNotch && PanelService.overNotchDrawn
            && PanelService.active.length > 0 && PanelService.screen === modelData
        // Open, or a panel coming out of it on this screen (from the moment
        // it opens, not only once it is drawn): the band (NotchBar) goes back
        // into it meanwhile.
        readonly property bool busy: wantExpanded || expanded || madeWay
            || (PanelService.overNotch && PanelService.active.length > 0 && PanelService.screen === modelData)
        property real bodyOpacity: madeWay ? 0 : 1
        // What every drawn part is shown at: made way, and not while
        // NotchDrag's copy stands in for it.
        readonly property real shownOpacity: covered ? 0 : bodyOpacity
        // Made way and faded out: nothing of the notch is on screen, so what happens under the
        // panel (closing, the strip fading back) happens at once instead of animating unseen.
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

        // Expansion: a click or IPC; a panel opening closes it.
        readonly property bool wantExpanded: active && NotchService.forcedScreens.indexOf(screenName) >= 0
        // Shape target and content visibility, staged so the content fades in
        // after the shape grows and out before it shrinks.
        property bool expanded: false
        property bool contentShown: false

        // Measured from the strip, never below the minimum and never wider
        // than the open notch.
        readonly property real collapsedWidth: Logic.collapsedWidth(strip.implicitWidth,
            Metrics.notchMinWidth, expandedWidth, NotchService.bodyPadding)
        readonly property real contentHeight: overviewLoader.item ? overviewLoader.item.implicitHeight : NotchService.bodyHeight
        // The open notch is its pages (NotchPages), all of one fixed size: that width, and as
        // tall as they are, bounded by the surface.
        readonly property int expandedWidth: Metrics.notchPageWidth
        readonly property real overviewHeight: Math.min(maxBodyHeight, Math.round(contentHeight))

        // The floor is the collapsed width the body last came to rest at, not the one it is
        // heading for: otherwise a strip that grew snapped wider in one frame and only
        // shrinking was animated.
        property real restingCollapsedWidth: 0
        // Later, not inside the change: the floor is part of `value`'s own
        // binding, and moving it from its change handler was a binding loop.
        function settleCollapsedWidth() {
            if (!expanded && Math.abs(bodyWidth.value - collapsedWidth) < 0.5)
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
                         : window.expanded ? window.expandedWidth : window.collapsedWidth }
        // The body may use the whole surface but its bottom margin, so the
        // clamp and the surface can never drift apart.
        readonly property real maxBodyHeight: Metrics.notchSurfaceHeight - Metrics.spaceXl
        // The collapsed height and radius are the user's (NotchService.body*:
        // the theme's tokens unless a preset - Classic - says otherwise); the
        // expanded shape keeps the theme's own.
        NotchValue { id: bodyHeight; instant: window.settlesAtOnce
                     minimum: window.side ? Math.min(window.tab.depth, to) : NotchService.bodyHeight
                     to: window.side ? (window.expanded ? window.sideOpenAcross : window.tab.depth)
                         : window.expanded ? window.overviewHeight : NotchService.bodyHeight }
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
        // is wide, at the left or the right edge. Its depth is the widest card
        // with the same room the top keeps beside its open body (the spring's
        // overshoot and the shadow), not the top's full height: the card is
        // never deeper than notchSideMaxWidth.
        readonly property real topSurfaceWidth: Metrics.notchMaxExpandedWidth + Metrics.notchExpandedEar * 2 + Metrics.spaceXxl * 2
        readonly property real sideSurfaceDepth: Math.min(Metrics.notchSurfaceHeight, Metrics.notchSideMaxWidth
            + topSurfaceWidth - Metrics.notchPageWidth - Metrics.notchExpandedEar * 2)
        margins.left: side ? (edge === "left" ? 0 : Math.max(0, screenW - width)) : anchoredHome ? 0 : surfaceX
        margins.top: side ? surfaceX : 0
        implicitWidth: side ? sideSurfaceDepth : topSurfaceWidth
        implicitHeight: side ? topSurfaceWidth : Metrics.notchSurfaceHeight
        // Setting exclusiveZone switches Quickshell to ExclusionMode.Normal, so "no reserve" is
        // a zone of 0 rather than ExclusionMode.Ignore. The gap Hyprland adds is the gaps_out
        // setting. Off home the band is NotchReserve's, and the notch stands at the very edge
        // over it: a zone of -1 is the protocol's "ignore the others' zones"
        // (ExclusionMode.Ignore alone was overridden by the zone this binds).
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: !anchoredHome ? -1 : NotchService.reserve
            ? Logic.reserveHeight(NotchService.bodyHeight, Metrics.notchPillMargin, SettingsService.gapsOut) : 0
        // The zone is the surface's own only from its next map (above).
        onExclusiveZoneChanged: if (anchoredHome && !remapping) remap()
        WlrLayershell.namespace: "buchhwin-notch"
        // Hyprland hides the Top layer under fullscreen windows.
        WlrLayershell.layer: WlrLayer.Top

        // Nothing at all while hidden for a fullscreen window: an empty region
        // passes every click through to the window, whatever the compositor
        // does with the layer under it.
        mask: Region { item: !window.active ? null : maskArea }

        onWantExpandedChanged: {
            if (wantExpanded) {
                // The weather page shows only what the service has, which nothing else may
                // have fetched for days: a forecast older than ten minutes is asked for again
                // (nothing without a place, at most one request per ten minutes).
                if (!side) WeatherService.refreshIfStale()
                collapseTimer.stop()
                // Every open starts on Start, the clock's page, unless it was
                // opened for a page of its own (the strip's timer chip).
                const asked = NotchService.takeOpenPage(screenName)
                pageDirection = -1
                page = asked && !side ? asked : "start"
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

        // ---- the clock that travels ------------------------------------------
        // One clock: the strip's time grows into the open notch's and back, moving with the
        // shape (`progress` is how far the body's width has come), never fading out and in.
        // Both real clocks are hidden while `clockFlight` (1 out, -1 back); the flying one is
        // drawn above the content. Only in Full motion.
        property int clockFlight: 0
        property real flightFrom: 0
        readonly property bool clockTravels: Animations.motionEnabled && active && !side
            && strip.clockItem !== null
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
            if (!clockTravels || settlesAtOnce) { clockFlight = 0; return }
            // An open look not built yet, or a page without the time (only
            // Start has it): nothing to fly to, the time fades as the rest.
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

        // Hidden by a fullscreen window: an expansion asked for by a click or over IPC goes
        // with it, or the overview popped open again when the window left fullscreen.
        onActiveChanged: if (!active) NotchService.collapse(screenName)
        Component.onCompleted: {
            restingCollapsedWidth = collapsedWidth
            LayoutService.reportNotchRect(screenName, placeRect)
            NotchService.setClockFinder(screenName, kind => window.clockScreenPlace(kind))
            // Built while its screen is already held open (IPC): the handler above does not run
            // for a property's initial value, so the notch would stay collapsed.
            if (wantExpanded) {
                expanded = true
                contentTimer.restart()
            }
        }
        // Its expansion goes with it: a screen unplugged with the overview open kept its name
        // in `forcedScreens`, and a notch built for it later started open.
        Component.onDestruction: {
            LayoutService.reportNotchRect(screenName, null)
            // Its open shape too: shapeRest, which would clear it, dies with
            // the window, and a panel opened later grew out of a notch that
            // was not there (heldOrigin).
            NotchService.setExpandedRect(screenName, null)
            NotchService.setClockFinder(screenName, null)
            NotchService.forget(screenName)
            NotchService.collapse(screenName)
        }

        // The notch surface is only as wide as the notch, and it stands where
        // its margin puts it, so a rectangle mapped to the window is not its
        // place on the screen.
        // Everything the notch reports is offset by this.
        readonly property point reportOrigin: side ? Qt.point(Math.round(margins.left), Math.round(surfaceX))
                                                   : Qt.point(Math.round(surfaceX), 0)
        // ALT's drag of this notch is held (NotchService.pickUp): a press
        // and its moves here are the drag's, not a swipe's (the drag follows
        // Hyprland's cursor, NotchService.cursorPoll).
        readonly property bool holdsDrag: NotchService.dragHeld && NotchService.dragScreen === screenName

        // The collapsed shape is what panels and notification popups align to, so they do not
        // move while the notch expands. A screen whose width is not known yet gets no
        // rectangle: a width of zero centres on the left edge, and consumers handle null but
        // cannot tell a wrong rectangle from a right one. One binding, so whatever it is made
        // of (the edge, the screen's width, which arrives late after a cold boot) reports it
        // again.
        readonly property var placeRect: active && screenW > 0
            // On a side: the tab, against its edge.
            ? (side ? { x: edge === "left" ? 0 : Math.round(screenW - tab.depth), y: Math.round(collapsedCentre - tab.length / 2),
                        width: tab.depth, height: tab.length }
                    : { x: Math.round(collapsedCentre - collapsedWidth / 2), y: targetTop,
                        width: Math.round(collapsedWidth), height: NotchService.bodyHeight })
            : null
        onPlaceRectChanged: LayoutService.reportNotchRect(screenName, placeRect)

        // `rows` is what the open notch draws, by type: the smoke test reads
        // its length to catch one that shows nothing.
        readonly property var reportState: ({
            shown: active, expanded: expanded, content: contentShown,
            rows: overviewLoader.item ? overviewLoader.item.bodyTypes : [],
            // The open notch's page and the pages it pages through.
            page: window.page, pages: window.pageList,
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
        // `NotchService.states`, which bindings here read back, so a
        // synchronous report can close a binding loop. A Timer and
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
        // The panel goes to this notch's screen, which need not be the focused one (the
        // pointer just moved here, or the focus is held elsewhere), as the band's and the
        // dock's do (Pill).
        function openPanel(panelId, args) {
            NotchService.collapse(screenName)
            PanelService.open(panelId, Object.assign({}, args || {}, { anchorX: collapsedCentre, fromNotch: true,
                                                                       onScreen: screenName }))
        }

        function remap() {
            if (!visible) { anchoredHome = home; return }
            remapping = true
            remapTimer.restart()
        }
        Timer {
            id: remapTimer
            interval: Animations.notchRemapDelay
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

        Connections {
            target: PanelService
            function onActiveChanged() {
                if (PanelService.active.length === 0) return
                // The clock goes on with the panel (the control center's
                // own flight), not back into the strip.
                window.clockFlight = 0
                // Open: it stays as it is until the panel has taken its
                // place (`madeWay`), and closes unseen under it - shrinking
                // first and the panel growing after was two movements for
                // one. A panel that does not come out of the notch lets it
                // close a moment later (handTimer).
                if (window.expanded) {
                    window.handingOver = true
                    handTimer.restart()
                    return
                }
                NotchService.collapse(window.screenName)
            }
        }
        property bool handingOver: false
        function finishHandover() {
            if (!handingOver) return
            handingOver = false
            handTimer.stop()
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

        // The click that closes the overview: a click anywhere. Not while a panel is open (that
        // closes the overview anyway). A focus grab, not a full-screen surface (a window,
        // render thread, GL context and 4K buffers per open, and only on its own screen):
        // Hyprland ends a grab on a press outside its windows on any monitor, and the press
        // goes on to what was clicked. The grab holds the keyboard, so Escape closes the
        // overview too (hitArea).
        readonly property bool catching: wantExpanded && PanelService.active.length === 0
        function collapseOverview() { NotchService.collapse(screenName) }
        // The notch's own change of keyboard interactivity (Notes or Timer page left,
        // `takesKeys`) ends the grab too: a clear right after that change is not a click
        // elsewhere - the grab is taken again and the notch stays open.
        property real keysChangedAt: 0
        onTakesKeysChanged: keysChangedAt = Date.now()
        property bool grabPaused: false
        HyprlandFocusGrab {
            windows: [window]
            active: window.catching && !window.grabPaused
            onCleared: {
                if (!window.catching) return
                if (Date.now() - window.keysChangedAt < Logic.KEYS_REGRAB_MS) {
                    window.grabPaused = true
                    Qt.callLater(() => { window.grabPaused = false })
                } else window.collapseOverview()
            }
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

        // A shadow under the notch, cast from a plain rounded rectangle rather than the outline
        // (a Shape through a layer and a blur every frame is what ShellPanel avoids too); the
        // ears, concave cuts into the top edge, cast nothing. As in ShellPanel, the caster
        // takes the shape the springs are heading for (changes twice per morph, not once per
        // frame) and the effect is scaled and moved onto the body as it springs. The scale
        // works from the top-left corner, and the top edge is shared, so only x needs an
        // offset. `staticShadow: false` is the per-frame shadow.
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
        // While the band is out (NotchBar `out`) it casts the shadow for both. The two
        // hand over by fading, the band's out as this one's comes in, at the band's pace: two
        // surfaces never swap in the same frame, and switched over the moment the band let go
        // of its screen, the shadow under the notch blinked (or showed twice) as SUPER+R
        // closed the band.
        readonly property bool bandCasts: NotchService.barWanted(screenName) && (!busy || madeWay)
        property real ownShadow: bandCasts ? 0 : 1
        Behavior on ownShadow {
            enabled: Animations.enabled
            NumberAnimation { duration: Animations.notchMorph; easing.type: Animations.easing }
        }
        MultiEffect {
            visible: window.active && !window.side && window.ownShadow > 0
            opacity: window.shownOpacity * window.ownShadow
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
                Translate { x: window.staticShadow ? window.bodyShape.left - shadowCaster.x : 0 }
            ]
        }

        // The outline as path elements instead of a PathSvg: the springs move every frame and
        // an SVG string would be rebuilt and parsed for each. NotchLogic.geometry is the pure,
        // unit-tested part. A pill is the same thing detached from the top edge, without the
        // concave ears.
        // Where the shape's top settles (what the mask and the reports use), and where it is
        // drawn on the way between attached and a pill.
        readonly property int targetTop: Logic.pillTop(drawnShape, Metrics.notchPillMargin)
        readonly property real shapeTop: Metrics.notchPillMargin * pillProgress

        Rectangle {
            opacity: window.shownOpacity * window.pillProgress
            visible: window.pillProgress > 0 && window.active && !window.side
            x: window.bodyShape.left
            y: window.shapeTop
            width: Math.max(0, window.bodyShape.right - window.bodyShape.left)
            height: Math.max(0, window.bodyShape.bottom)
            radius: Logic.pillRadius(height, NotchService.drawnBodyRadius, Metrics.notchExpandedRadius, window.expanded)
            color: Colors.notch
        }

        // The outline is rebuilt each time the content is shown: a Shape drawn by the
        // CurveRenderer keeps its last geometry across an unmap and map and paints the body
        // where it was until the next morph. A Shape is cheap, a stale outline is not.
        Loader {
            opacity: window.shownOpacity
            transform: Translate { y: window.shapeTop }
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

        // ---- on a side: the tab and its card -------------------------------
        // The notch's outline on the left or right edge (EdgeShapeLogic, like the dock's), its
        // far side round: closed a small half-round tab with a dot, open a card as narrow as
        // the stacked overview. Along the edge from `sideStart` to `sideEnd`, `bodyHeight`
        // deep.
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
        }
        Loader {
            opacity: window.shownOpacity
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
        // The shape including its ears: clicks, the wheel and the pages'
        // drag. The content items are its children.
        Item {
            id: hitArea
            // The keys while the overview's grab holds them (`catching`):
            // Escape closes it, from the overview's controls too.
            focus: true
            Keys.onEscapePressed: if (window.expanded) window.collapseOverview()
            visible: window.active
            opacity: window.shownOpacity
            readonly property real along: Math.max(bodyWidth.value + bodyEar.value * 2, maskArea.along)
            readonly property real across: Math.max(1, bodyHeight.value, maskArea.across)
            x: window.side ? (window.edge === "left" ? 0 : window.width - width) : window.centreX - window.surfaceX - width / 2
            y: window.side ? window.centreX - window.surfaceX - height / 2 : window.shapeTop
            width: window.side ? across : along
            height: window.side ? along : across

            // The open notch's pages turned by the left button held and moved up or down: up is
            // the next page, down the one before, one page per movement, like a wheel notch. A
            // click stays a click: the press is the page's until it moves past the threshold (a
            // page's button then hears no click, the media bar keeps its press). Moving the
            // notch is ALT's (hyprland.lua, NotchService.dragSignalPath).
            DragHandler {
                id: swiper
                target: null
                acceptedButtons: Qt.LeftButton
                xAxis.enabled: false
                enabled: window.expanded && !window.side && window.pageList.length > 1 && !window.typing
                property bool turned: false
                onActiveChanged: turned = false
                // Held by ALT's drag (hyprland.lua): the press is this
                // surface's, and its moves turn no page.
                onTranslationChanged: if (active && !window.holdsDrag && !turned && Math.abs(translation.y) >= Metrics.notchSwipeStep) {
                    turned = true
                    window.showPage(Logic.pageAfter(window.pageList, window.page, translation.y < 0 ? 1 : -1))
                }
            }

            // Collapsed: a click opens the overview.
            MouseArea {
                anchors.fill: parent
                enabled: !window.expanded
                cursorShape: Qt.PointingHandCursor
                // ALT and the left button move the notch (hyprland.lua): that
                // press reaches the notch too, and is no click on it.
                property bool moving: false
                onPressed: mouse => moving = (mouse.modifiers & Qt.AltModifier) !== 0 || NotchService.dragArmed
                onClicked: {
                    if (moving || NotchService.dragArmed) return
                    // Grown into the band: its clock is the band's, and a click on it opens the
                    // time and the calendar out of the band, as a bar's clock does.
                    if (window.barred) window.openPanel(WidgetRegistry.actionOf("clock"))
                    else NotchService.expand(window.screenName)
                }
            }

            // The open notch's pages, up and down (`scrollPages`). Only the vertical part of a
            // scroll counts. A MouseArea that takes no button, under the page (as
            // ScrollFeel's): a WheelHandler here heard no wheel at all nested; this one hears
            // both the wheel and the fingers.
            MouseArea {
                anchors.fill: parent
                enabled: window.expanded && !window.side && window.pageList.length > 1 && !NotchService.dragArmed
                acceptedButtons: Qt.NoButton
                onWheel: event => window.scrollPages(event)
            }

            // Collapsed content: the strip - the time by default, and while a timer runs its chip leading it.
            Item {
                id: collapsedContent
                x: (hitArea.width - width) / 2
                width: window.collapsedWidth
                height: NotchService.bodyHeight
                opacity: window.expanded ? 0 : 1
                // Kept laid out while the clock flies back into it: hidden,
                // the strip's row puts nothing in place, and the clock flew
                // to where its time was not. Never on a side, whose tab
                // shows its dot alone.
                visible: !window.side && (opacity > 0 || window.clockFlight !== 0)
                // Not while ALT moves the notch: the press is the move's, and
                // let go in place it was a click on the timer's chip (which
                // opens the notch) or a workspace dot. Disabled mid-press, a part
                // hears no click.
                enabled: !NotchService.dragArmed
                Behavior on opacity { enabled: !window.unseen; NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }

                NotchStrip {
                    id: strip
                    anchors.centerIn: parent
                    // Its widgets' screen stays this window's, expanded or not.
                    widgetScreen: window.screenName
                    clockHidden: window.clockFlight !== 0 || NotchService.heldClocks[window.screenName] === true
                    // Grown into the band, it opens what a click on the notch opens.
                    onTimerClicked: {
                        if (window.barred) window.openPanel(WidgetRegistry.actionOf("clock"))
                        else NotchService.expand(window.screenName, "timer")
                    }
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
                    sourceComponent: window.side ? sideOverview : simpleOverview
                    Component {
                        id: simpleOverview
                        NotchPages {
                            notch: window
                            page: window.page
                            direction: window.pageDirection
                            clockHidden: window.clockFlight !== 0
                            onClockClicked: window.clockToPanel()
                        }
                    }
                    // On a side: stacked.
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
