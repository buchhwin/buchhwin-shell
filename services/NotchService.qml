pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.theme
import "LayoutLogic.js" as Logic
import "notch/NotchLogic.js" as NotchLogic
import "notch/NotchDisplay.js" as NotchDisplay
import "dock/DockLogic.js" as DockLogic

// Shared state of the notch (desktop mode "notch", shell/notch/Notch.qml):
// its settings, the expansion requested over IPC (tests cannot hover) and a
// synthetic track for screenshots. Each notch reports what it shows, as ids
// and sizes only (no titles).
Singleton {
    id: root

    // Always on the screen, or hidden until the pointer reaches the top edge
    // (NotchLogic.visibility; shell/notch/Notch.qml with RevealLogic). A
    // hidden notch reserves nothing, whatever "Reserve space" says: the one
    // remap a change of it costs goes through `reserve` as before.
    readonly property string visibility: NotchLogic.visibility(SettingsService.value("notch.visibility"))
    readonly property bool autoHide: visibility === "autohide"
    readonly property bool reserve: !autoHide && SettingsService.value("notch.reserve")
    readonly property string fullscreen: SettingsService.value("notch.fullscreen")
    // How it opens (services/notch/NotchLogic.js): on hover, on a click, never.
    readonly property string hoverMode: NotchLogic.hoverMode(SettingsService.value("notch.hoverMode"))
    readonly property bool expandOnHover: NotchLogic.hoverOpens(hoverMode)
    readonly property int openDelay: NotchLogic.delay(SettingsService.value("notch.openDelay"), NotchLogic.OPEN_DELAY)
    readonly property int closeDelay: NotchLogic.delay(SettingsService.value("notch.closeDelay"), NotchLogic.CLOSE_DELAY)
    // What a click on the collapsed notch does: "expand" or "dashboard".
    readonly property string clickResult: NotchLogic.clickResult(hoverMode)
    // The middle and the right button (NotchLogic.buttonAction): "none" or
    // what they open.
    readonly property string middleAction: NotchLogic.buttonAction(SettingsService.value("notch.middleAction"))
    readonly property string rightAction: NotchLogic.buttonAction(SettingsService.value("notch.rightAction"))
    readonly property bool swipe: SettingsService.value("notch.swipe") !== false
    // The neutral status glyphs in the accent instead of white: "off",
    // "overview" or "all" (the strip too). The two flags are what the surfaces
    // read; a glyph that shows a state keeps its colour either way.
    readonly property string accentGlyphs: NotchLogic.accentGlyphs(SettingsService.value("notch.accentGlyphs"))
    readonly property bool overviewGlyphsInAccent: NotchLogic.glyphsInAccent(accentGlyphs, "overview")
    readonly property bool stripGlyphsInAccent: NotchLogic.glyphsInAccent(accentGlyphs, "strip")
    // Panels open out of the notch - or the pill - rather than below it
    // (ShellPanel; round 21: the pill too, by the same switch).
    readonly property bool panelsFromNotch: SettingsService.value("notch.panelOrigin") === "notch"
    // Where a panel that otherwise stands in the middle of the screen opens:
    // out of the notch at the top when panels open from it and this screen
    // shows one, in the middle otherwise (the launcher, the session menu,
    // emoji and the shortcut sheet - round 23: Super+M stood in the middle
    // while every other panel came out of the notch).
    function centrePlacement(screenName) {
        return panelsFromNotch && LayoutService.notchShown && onScreen(screenName || "") ? "top-center" : "center"
    }
    // ---- the collapsed body -----------------------------------------------
    // How tall it is (the size step, notch.size: 28 / 32 / 38 / 46 px in
    // every profile), how round its bottom corners are and how much air the
    // strip keeps at both ends. Radius and air are numbers at the Default's
    // 32 px (a preset carries them, which is how Classic gets the 11 / 16 of
    // the notch before Island) and grow with the step, as the strip's
    // contents do (`sizeScale`). The expanded shape keeps the theme's own sizes.
    readonly property string size: NotchLogic.sizeName(SettingsService.value("notch.size"))
    readonly property real sizeScale: NotchLogic.sizeScale(size)
    readonly property int bodyHeight: NotchLogic.sizeHeight(size)
    readonly property int bodyRadius: NotchLogic.bodySize(SettingsService.value("notch.bodyRadius"), NotchLogic.BODY_RADIUS, Metrics.notchRadius)
    // The radius the body is drawn with: the setting under the shell corner
    // scale, as every other corner is (Metrics.cornerScale, 1 at the designed
    // 20). `bodyRadius` stays the stored number, which is what a preset saves.
    readonly property int drawnBodyRadius: Math.round(bodyRadius * Metrics.cornerScale * sizeScale)
    readonly property int bodyPadding: Math.round(NotchLogic.bodySize(SettingsService.value("notch.bodyPadding"), NotchLogic.BODY_PADDING, Metrics.notchPadding) * sizeScale)
    // ---- the size of the two shapes ---------------------------------------
    // Both are dragged in the layout editor: the strip only horizontally - its
    // height is the notch's own - and the overview freely. Neither is a
    // preset any more; "wide" and "stacked" were the two sizes on offer and
    // are read once, here, to fill the width in for a session that had them.
    readonly property string shape: SettingsService.value("notch.shape") === "pill" ? "pill" : "notch"
    // What the open notch shows: the overview the user arranges, or the
    // one fixed line (shell/notch/NotchSimple.qml).
    readonly property string overviewStyle: SettingsService.value("notch.overviewStyle") === "simple" ? "simple" : "custom"
    readonly property bool pill: shape === "pill"
    // ---- where it stands (round 25: the movable notch) ---------------------
    // Per monitor and profile (`notch.places`, NotchLogic.parsePlaces); a
    // monitor without an entry is at home, the top centre. While the notch is
    // dragged (shell/notch/NotchDrag.qml) its place is `dragPlaces`', drawn
    // by the drag's own copy and written once, on the drop.
    readonly property var places: NotchLogic.parsePlaces(SettingsService.value("notch.places"))
    property var dragPlaces: ({})
    function monitorOf(screenName) {
        const name = String(screenName || "")
        const found = (DisplayService.monitors || []).find(item => item && item.name === name)
        return { name: name, description: found ? String(found.description || "") : "" }
    }
    function storedPlace(screenName) {
        return NotchLogic.placeFor(places, monitorOf(screenName), DisplayService.monitors || [])
    }
    function placeOn(screenName) {
        const dragged = dragPlaces[String(screenName || "")]
        return dragged ? dragged : storedPlace(screenName)
    }
    // The shape a screen's notch is drawn as: the user's own at home, a pill
    // anywhere else (NotchLogic.placedShape). `shape` and `pill` stay the
    // setting, which is what the editor and the presets show and save.
    function shapeOn(screenName) { return NotchLogic.placedShape(shape, shownPlace(screenName)) }
    function pillOn(screenName) { return shapeOn(screenName) === "pill" }
    // "top", "left" or "right": where a screen's notch stands. On a side it
    // is the half-round tab with a dot - no strip, nothing shown in it, open
    // only on a click (stage 2).
    function edgeOn(screenName) { return shownPlace(screenName).edge }
    // The sides a notch may not be dropped on: the one a dock stands at on
    // this screen (never the bottom anyway).
    function blockedSides(screenName) {
        const position = String(SettingsService.value("dock.position") || "")
        if (SettingsService.value("dock.enabled") !== true || (position !== "left" && position !== "right")) return []
        const names = DockLogic.screensFor(SettingsService.value("dock.screens"), Quickshell.screens.map(screen => screen.name))
        return names.indexOf(String(screenName || "")) >= 0 ? [position] : []
    }
    function sideOn(screenName) { return NotchLogic.sideEdge(edgeOn(screenName)) }
    // How far the tab keeps from a screen's ends: into the corners, but not
    // into their rounding.
    readonly property int sideMargin: Math.max(Metrics.notchSideMargin, AppearanceService.screenCornerRadius)
    // Off home on the top edge, the band is NotchReserve's (round 25, the
    // user: moving it along the top does not hand the windows the top).
    function reservesOffHome(screenName) {
        const place = shownPlace(screenName)
        return reserve && place.edge === "top" && !NotchLogic.isHome(place)
    }

    // ---- grown into a bar (round 26) ---------------------------------------
    // SUPER+R: the notch at home grows into a band across the top edge
    // (shell/notch/NotchBar.qml). Open or not per monitor and profile
    // (`notch.bars`, NotchLogic.parseBars); never while the editor arranges
    // the notch. A notch that stands elsewhere goes home for it (`shownPlace`)
    // and back to its own place when the band has closed - the stored place
    // is never written by it.
    readonly property var bars: NotchLogic.parseBars(SettingsService.value("notch.bars"))
    function barOn(screenName) {
        return NotchLogic.barFor(bars, monitorOf(screenName), DisplayService.monitors || [])
    }
    function barWanted(screenName) {
        return LayoutService.notchShown && onScreen(String(screenName || "")) && !arranging && barOn(screenName)
    }
    // A band that is closing is still drawn: NotchBar holds its screen until
    // it has shrunk back into the notch.
    property var barHolds: ({})
    function holdBar(screenName, held) {
        const name = String(screenName || "")
        if ((barHolds[name] === true) === (held === true)) return
        const next = Object.assign({}, barHolds)
        if (held === true) next[name] = true
        else delete next[name]
        barHolds = next
    }
    function barShownOn(screenName) { return barWanted(screenName) || barHolds[String(screenName || "")] === true }
    // The screens whose band has been out since the shell started: its
    // surface stays, closed and empty, so the next SUPER+R is there at once
    // (NotchBar). Never written to disk.
    property var barKept: ({})
    // Each screen's band window, for a popup opened from it to hold in its
    // focus grab (ShellPanel): a press on the band is then a click on it -
    // another icon opens its own popup at once, the same one closes it -
    // where a press beside the grab only ends it (Hyprland 0.57 does not
    // pass that press on to a layer surface).
    property var barWindows: ({})
    function setBarWindow(screenName, win) {
        const name = String(screenName || "")
        if (!name.length || barWindows[name] === (win || undefined)) return
        const next = Object.assign({}, barWindows)
        if (win) next[name] = win
        else delete next[name]
        barWindows = next
    }
    // Each screen's band as it stands out (screen coordinates), while it
    // is: a panel out of the notch grows out of the whole band and goes
    // back into it (ShellPanel.heldOrigin), the band making way meanwhile
    // as the notch does (the user, 15.12.: SUPER+O out of the bar, not out
    // of a notch the band first went back into).
    property var bandRects: ({})
    function setBandRect(screenName, rect) {
        const name = String(screenName || "")
        if (!name.length || JSON.stringify(bandRects[name] || null) === JSON.stringify(rect || null)) return
        const next = Object.assign({}, bandRects)
        if (rect) next[name] = rect
        else delete next[name]
        bandRects = next
    }
    function bandRect(screenName) { return bandRects[String(screenName || "")] || null }
    function keepBar(screenName) {
        const name = String(screenName || "")
        if (!name.length || barKept[name] === true) return
        const next = Object.assign({}, barKept)
        next[name] = true
        barKept = next
    }
    // When it was last switched: a band switched by SUPER+R grows out of
    // the notch, one stored open is simply there when the shell starts.
    property real barToggledAt: 0
    function setBar(screenName, on) {
        const name = String(screenName || "")
        if (!name.length || !LayoutService.notchShown || !onScreen(name) || dragArmed) return false
        if (barOn(name) === (on === true)) return true
        barToggledAt = Date.now()
        return SettingsService.set("notch.bars", NotchLogic.withBar(bars, monitorOf(name), on === true, DisplayService.monitors || [])) !== false
    }
    function toggleBar(screenName) { return setBar(screenName, !barOn(screenName)) }
    // Where a screen's notch is drawn: at home while its band is out,
    // otherwise where it was put.
    function shownPlace(screenName) {
        return barShownOn(screenName) ? { edge: NotchLogic.HOME.edge, offset: NotchLogic.HOME.offset } : storedPlace(screenName)
    }

    function setDragPlace(screenName, place) {
        const name = String(screenName || "")
        if (!name.length) return
        const next = Object.assign({}, dragPlaces)
        if (place) next[name] = place
        else delete next[name]
        if (JSON.stringify(next) === JSON.stringify(dragPlaces)) return
        dragPlaces = next
    }
    // The drop: one undo step (LayoutService.notchKeys), nothing written
    // when it lands where it was.
    function commitPlace(screenName, place) {
        const text = NotchLogic.withPlace(places, monitorOf(screenName), place, DisplayService.monitors || [])
        LayoutService.changeNotch("notch.places", text)
    }
    // ---- dragging it ---------------------------------------------------
    // The left button held on the notch and moved (Notch.qml's DragHandler,
    // the press its own, so the moves and the release reach it wherever the
    // pointer goes): it is picked up at `dragPoint`, follows it while
    // `dragHeld`, and is dropped when that goes false. NotchDrag draws it
    // meanwhile, on `dragScreen`. Points are the screen's own coordinates.
    property bool dragArmed: false
    property string dragScreen: ""
    property var dragPoint: null
    property bool dragHeld: false
    function pickUp(screenName, x, y) {
        if (dragArmed || !LayoutService.notchShown || arranging || barShownOn(screenName)) return false
        dragPoint = { x: x, y: y }
        dragHeld = true
        dragScreen = String(screenName || "")
        dragArmed = true
        return true
    }
    function dragTo(x, y) { if (dragHeld) dragPoint = { x: x, y: y } }
    function letGo() { dragHeld = false }
    // Whether a drag is held, for hyprland.lua's bind on the button's
    // release (the one way the shell learns of it once the pointer has left
    // the notch): "held" or "idle", written on each change only.
    readonly property string dragStatePath: {
        const signature = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
        return signature.length ? Paths.runtimeDir + "/notch-drag-" + signature : ""
    }
    onDragHeldChanged: if (dragStatePath.length) dragStateFile.setText(dragHeld ? "held\n" : "idle\n")
    FileView { id: dragStateFile; path: root.dragStatePath; printErrors: false }
    function endDrag() {
        dragArmed = false
        dragHeld = false
        dragScreen = ""
    }
    // The screens whose notch the drag's copy stands in for: set once the
    // copy is on screen, cleared before it goes, so that one of the two is
    // always drawn (a frame of neither showed in a burst capture).
    property var dragCovers: ({})
    function setDragCover(screenName, covered) {
        const name = String(screenName || "")
        if ((dragCovers[name] === true) === (covered === true)) return
        const next = Object.assign({}, dragCovers)
        if (covered === true) next[name] = true
        else delete next[name]
        dragCovers = next
    }
    // A screen's notch stands at its stored place and is drawn again (after a
    // drop, Notch.qml): the drag's copy hands back to it.
    signal placeSettled(string screenName)
    readonly property real storedCollapsedWidth: SettingsService.value("notch.collapsedWidth")
    readonly property real storedExpandedWidth: SettingsService.value("notch.expandedWidth")
    readonly property real storedExpandedHeight: SettingsService.value("notch.expandedHeight")
    // Zero means "never dragged", and the clamp in NotchLogic.expandedSize
    // fills the default in. The two presets this used to fall back to are
    // gone: nothing had written them since the notch grew a corner to pull.
    readonly property real expandedWidth: storedExpandedWidth
    // How many columns that width is worth. A wider notch gets more columns
    // rather than wider cells, so a cell stays the size of what it holds.
    readonly property int columns: NotchLogic.gridColumns(expandedWidth, Metrics.notchGridCell, Metrics.notchGridColumns)
    readonly property bool wide: columns > 2
    // What the notch shows, in the order the user put it in.
    readonly property var collapsedItems: Logic.notchItems(LayoutService.notchLayout, "collapsed")
    readonly property var expandedItems: Logic.notchItems(LayoutService.notchLayout, "expanded")
    readonly property var collapsedTypes: collapsedItems.map(item => item.type)
    readonly property var expandedTypes: expandedItems.map(item => item.type)
    function shows(type) { return expandedTypes.indexOf(type) >= 0 }
    // ---- beside a taskbar ---------------------------------------------------
    // notch.dockDuplicates "hide": on a screen with a dock along the whole
    // edge and always there, the strip leaves out the readouts that dock holds
    // as well - the time, Wi-Fi, the battery twice on one screen otherwise
    // (NotchLogic.dockDuplicateTypes). Read from the settings and the layout,
    // never from DockService, and only with "hide": the default "keep" asks
    // nothing of the dock, and a dock that is off builds nothing of its own.
    readonly property string dockDuplicates: NotchLogic.dockDuplicates(SettingsService.value("notch.dockDuplicates"))
    readonly property bool dockDuplicatesHidden: dockDuplicates === "hide"
    readonly property var dockScreenNames: dockDuplicatesHidden
        ? DockLogic.screensFor(SettingsService.value("dock.screens"), Quickshell.screens.map(screen => screen.name)) : []
    readonly property var dockReadouts: dockDuplicatesHidden
        ? NotchLogic.DOCK_READOUTS.filter(type => Logic.dockHasType(LayoutService.dockLayout, type)) : []
    // The types the strip on this screen leaves out; [] with "keep". The pill
    // bar asks the same with its own editor's state (`editing`): a bar shows
    // the taskbar's readouts a second time just as the strip did.
    function dockDuplicatesOn(screenName, editing) {
        if (!dockDuplicatesHidden) return []
        return NotchLogic.dockDuplicateTypes(dockDuplicates, {
            enabled: SettingsService.value("dock.enabled") === true,
            span: SettingsService.value("dock.span"),
            visibility: SettingsService.value("dock.visibility"),
            screens: dockScreenNames
        }, dockReadouts, screenName, editing === undefined ? arranging : editing)
    }
    // While the notch is arranged it shows every item of the list being
    // arranged (the strip on the collapsed notch, the overview on the expanded
    // one), whether or not it has anything to say: an item left out would make
    // the indices the drop maths produces count a shorter list.
    readonly property bool arranging: LayoutService.notchEditing
    // Which of the notch's two shapes the editor is working on: the strip that
    // is always there, or the overview it opens into. The strip is only as
    // tall as the notch, so it is dragged sideways; the overview freely.
    readonly property string arrangeZone: LayoutService.notchEditZone
    readonly property bool arrangingExpanded: arranging && arrangeZone === "expanded"

    // The notch's own blocks: the four things it draws better than a widget
    // can (NotchLogic.BLOCKS). Three of them have no entry in WidgetRegistry;
    // the weather has one, which is what the strip loads for it. Everything
    // else in the catalogue is a widget and is named by the registry.
    readonly property var blocks: NotchLogic.BLOCKS

    // What a type is called and which glyph names it, wherever it comes from.
    // A widget is called by the notch's own word where a block carries its
    // registry name already (NotchLogic.widgetLabel: the calendar widget).
    function entry(type) {
        for (const block of blocks) if (block.type === type) return block
        const widget = WidgetRegistry.type(type)
        if (widget) return { type: type, label: NotchLogic.widgetLabel(type, widget.label), icon: widget.icon }
        return { type: type, label: type, icon: "" }
    }

    // The whole catalogue the notch offers, its own blocks first and every
    // type once (NotchLogic.catalogue).
    function catalogue() {
        return NotchLogic.catalogue(blocks, WidgetRegistry.availableTypes())
    }

    // Whether the strip can draw a type: everything but the media, events
    // and status blocks, which only the overview has (NotchLogic.stripTakes).
    function stripTakes(type) {
        return NotchLogic.stripTakes(type)
    }
    // The overview's events: two (a setting without a row until round 23,
    // never changed).
    readonly property int eventCount: 2

    // ---- the notch as the display -----------------------------------------
    // Volume, a notification, a track change: shown *in* the notch instead of
    // in a surface below it. Who may, and who wins when two ask at once, is
    // NotchDisplay; this is only the three slots and their order in time.
    //
    // There is no timer here. Each display already has one - the OSD hides
    // after 1400 ms, a popup after the notification duration - so the notch
    // mirrors what is on rather than keeping a second clock that can disagree
    // with the first.
    // The level in the notch is the sliders' capsule, as everywhere (round
    // 20); the ring it could be instead is gone with its setting.
    readonly property bool osdRing: false
    // Every kind the notch can show is its own (the per-kind switches are
    // gone, round 23).
    function displayEnabled(kind) {
        return NotchDisplay.KINDS.indexOf(String(kind)) >= 0
    }

    // kind -> { stamp, content } | null. `stamp` only goes up, so "the most
    // recent wins" is a comparison rather than a history.
    property var displaySlots: ({})
    property int displayStamp: 0
    // The screen the display belongs to: the focused one at the moment it was
    // set. Only that notch takes it; the others stay as they are.
    property string displayScreen: ""

    function setDisplay(kind, screenName, content) {
        const slots = Object.assign({}, displaySlots)
        if (content) {
            displayStamp += 1
            slots[kind] = { stamp: displayStamp, content: content }
            displayScreen = screenName
        } else {
            slots[kind] = null
        }
        displaySlots = slots
    }

    readonly property var display: NotchDisplay.current(displaySlots)
    readonly property string displayKind: display ? display.kind : ""

    // Whether the notch on this screen may take this kind right now. The
    // caller knows whether it is the focused screen; everything else is here.
    function takesDisplay(kind, screenName) {
        // The tab on a side shows nothing but its dot: a level or a
        // notification there is the usual popup. Under the band the notch
        // takes it as ever, and the band goes in meanwhile (NotchBar `busy`).
        if (sideOn(screenName)) return false
        const state = states[screenName] || null
        return NotchDisplay.takes(kind, {
            enabled: displayEnabled(kind),
            notchShown: LayoutService.notchShown,
            hasNotch: !!(state && state.shown) && LayoutService.notchRect(screenName) !== null,
            overviewOpen: !!(state && state.expanded),
            arranging: arranging
        })
    }

    // The screens a notch stands on (`notch.screens`, a comma list as
    // `dock.screens`; empty, or naming none here, is every screen). One
    // answer for the notch's own windows and for the panels that place
    // themselves by it (round 22: a screen left out read as a notch hidden by
    // fullscreen, and its panels opened top-centre under nothing).
    readonly property var notchScreens: DockLogic.screensFor(SettingsService.value("notch.screens"),
                                                             Quickshell.screens.map(screen => screen.name))
    function onScreen(screenName) { return notchScreens.indexOf(screenName) >= 0 }

    // Screens held expanded over IPC, by a click or by the layout editor.
    // A list, not one name: the editor sits on every monitor at once, and
    // each of its notches has to be the expanded one it arranges - with a
    // single name the last editor to ask won, and the others arranged a
    // collapsed notch under an expanded outline (seen with three monitors).
    property var forcedScreens: []
    // Synthetic now-playing data (IPC `notch previewMedia`); controls stay disabled.
    property bool mediaPreview: false
    readonly property var previewTrack: ({ title: "Sample track", artist: "Sample artist", playing: true })

    // screen name -> { shown, expanded, rows, width, height }
    property var states: ({})

    function expand(screenName) {
        if (forcedScreens.indexOf(screenName) < 0) forcedScreens = forcedScreens.concat([screenName])
    }
    // One screen, or every one when none is named (the IPC `collapse`).
    // An overview the hover opened is the notch's own (`hoverExpanded`), so
    // it is told as well (round 22): `notch collapse` left that one open.
    signal collapseRequested(string screenName)
    // The open notch's shape per screen, in screen coordinates, while it is
    // expanded and for a moment after (Notch.qml): a panel that opens out of
    // the notch then grows out of that shape, not out of the closed one the
    // notch would first have to shrink to (ShellPanel.heldOrigin).
    property var expandedRects: ({})
    function setExpandedRect(screenName, rect) {
        const name = String(screenName || "")
        if (!name.length) return
        if (JSON.stringify(expandedRects[name] || null) === JSON.stringify(rect || null)) return
        const next = Object.assign({}, expandedRects)
        if (rect) next[name] = rect
        else delete next[name]
        expandedRects = next
    }
    function expandedRect(screenName) { return expandedRects[String(screenName || "")] || null }

    // ---- the clock that travels (ClockFlight, round 24) --------------------
    // Where the notch's time stands on a screen, in screen coordinates
    // ({ x, y, size, color, weight, alpha }): `kind` "strip" (the closed
    // notch's) or "open" (the open notch's, either look), for a panel the
    // clock flies into or out of. Each notch hands in a function for its
    // screen; nothing is measured until a flight asks.
    property var clockFinders: ({})
    function setClockFinder(screenName, finder) {
        const next = Object.assign({}, clockFinders)
        if (finder) next[screenName] = finder
        else delete next[screenName]
        clockFinders = next
    }
    function clockPlace(screenName, kind) {
        const finder = clockFinders[String(screenName || "")]
        return typeof finder === "function" ? finder(kind === "strip" ? "strip" : "open") : null
    }
    // The strip's time is hidden on a screen while a panel's clock flies
    // into it or out of it (the flying one stands in its place).
    property var heldClocks: ({})
    function holdClock(screenName, held) {
        const name = String(screenName || "")
        if ((heldClocks[name] === true) === (held === true)) return
        const next = Object.assign({}, heldClocks)
        if (held === true) next[name] = true
        else delete next[name]
        heldClocks = next
    }
    // A panel out of the open notch goes back into it (the control center's
    // clock, clicked): the notch on that screen opens at once, underneath -
    // shape and content already standing -, and the panel shrinks into it.
    signal returnRequested(string screenName)
    function returnTo(screenName) {
        const name = String(screenName || "")
        returnRequested(name)
        expand(name)
    }

    function collapse(screenName) {
        const name = screenName ? String(screenName) : ""
        const next = name.length ? forcedScreens.filter(item => item !== name) : []
        if (next.length !== forcedScreens.length) forcedScreens = next
        collapseRequested(name)
    }

    function report(screenName, state) {
        if (JSON.stringify(states[screenName]) === JSON.stringify(state)) return
        const next = Object.assign({}, states)
        next[screenName] = state
        states = next
    }

    function forget(screenName) {
        if (states[screenName] === undefined) return
        const next = Object.assign({}, states)
        delete next[screenName]
        states = next
    }

    function describe() {
        const covered = {}
        for (const screen of Quickshell.screens) covered[screen.name] = HyprlandService.fullscreenReport(screen)
        return JSON.stringify({ mode: LayoutService.desktopMode, reserve: reserve, visibility: visibility, fullscreen: fullscreen, hoverMode: hoverMode,
                                openDelay: openDelay, closeDelay: closeDelay, accentGlyphs: accentGlyphs,
                                dockDuplicates: dockDuplicates,
                                size: size, bodyHeight: bodyHeight, bodyRadius: bodyRadius, bodyPadding: bodyPadding,
                                places: places, bars: bars, dragging: dragArmed ? dragScreen || "?" : "",
                                presets: LayoutService.notchPresets.length,
                                forced: forcedScreens.join(","), mediaPreview: mediaPreview, weatherTrackers: WeatherService.trackers,
                                display: displayKind, displayScreen: displayScreen,
                                screens: states, coveredBy: covered })
    }
}
