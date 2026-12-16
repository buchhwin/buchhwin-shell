pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.theme
import "LayoutLogic.js" as Logic
import "notch/NotchLogic.js" as NotchLogic
import "notch/NotchDisplay.js" as NotchDisplay
import "dock/DockLogic.js" as DockLogic

// Shared state of the notch (shell/notch/Notch.qml):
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
    // The neutral status glyphs in the accent instead of white: "off",
    // "overview" (the open notch's pages; until round 26 the arranged
    // overview) or "all" (the strip too). A glyph that shows a state keeps
    // its colour either way.
    readonly property string accentGlyphs: NotchLogic.accentGlyphs(SettingsService.value("notch.accentGlyphs"))
    readonly property bool stripGlyphsInAccent: NotchLogic.glyphsInAccent(accentGlyphs, "strip")
    readonly property bool pageGlyphsInAccent: NotchLogic.glyphsInAccent(accentGlyphs, "overview")
    // ---- the open notch's pages (round 26) ------------------------------
    // Paged up and down by the wheel or two fingers (Notch.qml, NotchPages):
    // Start and the pages not switched off in Settings > Bar & notch
    // (`notch.hiddenPages`, NotchLogic.shownPages). Which page a notch shows
    // is its own; `showPage` asks the notch of a screen for one (IPC).
    readonly property string hiddenPagesText: String(SettingsService.value("notch.hiddenPages") || "")
    readonly property var hiddenPages: NotchLogic.hiddenPages(hiddenPagesText)
    function setPageShown(name, on) {
        return SettingsService.set("notch.hiddenPages", NotchLogic.withPage(hiddenPagesText, name, on === true)) !== false
    }
    signal pageRequested(string screenName, string page)
    // The page on the open notch of `screenName`: false while it is closed
    // or the page is not among those it pages through.
    function showPage(screenName, page) {
        const state = states[String(screenName || "")] || null
        if (!state || !state.expanded || !Array.isArray(state.pages) || state.pages.indexOf(String(page)) < 0) return false
        pageRequested(String(screenName), String(page))
        return true
    }
    // Panels open out of the notch - or the pill - rather than below it
    // (ShellPanel; round 21: the pill too, by the same switch).
    readonly property bool panelsFromNotch: SettingsService.value("notch.panelOrigin") === "notch"
    // Where a panel that otherwise stands in the middle of the screen opens:
    // out of the notch at the top when panels open from it and this screen
    // shows one, in the middle otherwise (the launcher, the session menu,
    // emoji and the shortcut sheet - round 23: Super+M stood in the middle
    // while every other panel came out of the notch).
    function centrePlacement(screenName) {
        return panelsFromNotch && onScreen(screenName || "") ? "top-center" : "center"
    }
    // ---- the collapsed body -----------------------------------------------
    // How tall it is (the size step, notch.size: 28 / 32 / 38 / 46 px in
    // every profile), how round its bottom corners are and how much air the
    // strip keeps at both ends. Radius and air are numbers at the Default's
    // 32 px (a profile may carry others; the notch presets did until round
    // 26) and grow with the step, as the strip's contents do (`sizeScale`).
    // The expanded shape keeps the theme's own sizes.
    readonly property string size: NotchLogic.sizeName(SettingsService.value("notch.size"))
    readonly property real sizeScale: NotchLogic.sizeScale(size)
    readonly property int bodyHeight: NotchLogic.sizeHeight(size)
    readonly property int bodyRadius: NotchLogic.bodySize(SettingsService.value("notch.bodyRadius"), NotchLogic.BODY_RADIUS, Metrics.notchRadius)
    // The radius the body is drawn with: the setting under the shell corner
    // scale, as every other corner is (Metrics.cornerScale, 1 at the designed
    // 20). `bodyRadius` stays the stored number.
    readonly property int drawnBodyRadius: Math.round(bodyRadius * Metrics.cornerScale * sizeScale)
    readonly property int bodyPadding: Math.round(NotchLogic.bodySize(SettingsService.value("notch.bodyPadding"), NotchLogic.BODY_PADDING, Metrics.notchPadding) * sizeScale)
    // The strip is as wide as what it shows and the open notch is one look
    // (shell/notch/NotchSimple.qml): the widths dragged in the layout editor
    // and the arranged overview went in round 26.
    readonly property string shape: SettingsService.value("notch.shape") === "pill" ? "pill" : "notch"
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
    // setting, which is what Settings shows.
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
    // (`notch.bars`, NotchLogic.parseBars). A notch that stands elsewhere
    // goes home for it (`shownPlace`) and back to its own place when the band
    // has closed - the stored place is never written by it.
    readonly property var bars: NotchLogic.parseBars(SettingsService.value("notch.bars"))
    function barOn(screenName) {
        return NotchLogic.barFor(bars, monitorOf(screenName), DisplayService.monitors || [])
    }
    function barWanted(screenName) {
        return onScreen(String(screenName || "")) && barOn(screenName)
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
        if (!name.length || !onScreen(name) || dragArmed) return false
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
    // The drop: nothing written when it lands where it was (SettingsService.
    // set leaves a value that is set already alone).
    function commitPlace(screenName, place) {
        const text = NotchLogic.withPlace(places, monitorOf(screenName), place, DisplayService.monitors || [])
        SettingsService.set("notch.places", text)
    }
    // ---- dragging it ---------------------------------------------------
    // ALT and the left button held on the notch and moved (round 25's
    // gesture; the user, 16.12.: ALT, and a plain drag on the open notch
    // turns its pages). The layer surface hears no keys, so Hyprland's
    // ALT+button bind (which takes nothing from the press): hyprland.lua
    // decides at the press whether it is on a notch (from `rectsPath`) and
    // tells this through a file it watches (`dragSignalPath`). The notch is
    // picked up at `dragPoint`, follows it while `dragHeld` (`cursorPoll`
    // below), and is dropped when that goes false. NotchDrag draws it
    // meanwhile, on `dragScreen`. Points are the screen's own coordinates.
    property bool dragArmed: false
    property string dragScreen: ""
    property var dragPoint: null
    property bool dragHeld: false
    // Where the dragged screen starts in the layout: cursorpos is global.
    property point dragOrigin: Qt.point(0, 0)
    function pickUp(screenName, x, y) {
        if (dragArmed || barShownOn(screenName)) return false
        const screen = Quickshell.screens.find(item => item.name === screenName)
        dragOrigin = screen ? Qt.point(screen.x, screen.y) : Qt.point(0, 0)
        dragPoint = { x: x, y: y }
        dragHeld = true
        dragScreen = String(screenName || "")
        dragArmed = true
        return true
    }
    function dragTo(x, y) {
        if (!dragHeld || (dragPoint && dragPoint.x === x && dragPoint.y === y)) return
        dragPoint = { x: x, y: y }
    }
    function letGo() { dragHeld = false }
    // The moves come from Hyprland, not from a surface's pointer events: a
    // frame's worth at a time, asked while the drag is held and never
    // otherwise. Which surface hears the pointer during the drag is
    // Hyprland's choice and changes with what is under it (measured nested,
    // 16.12.): over the bare wallpaper NotchDrag's overlay; over a window the
    // notch that took the press keeps every move, and an open notch that the
    // drag closes loses its press with it, so the notch stood still. A
    // surface's events also come as fast as the mouse sends them (~1000 a
    // second); this is one request a frame (a Unix socket round trip,
    // ~0.04 ms) whatever the mouse and wherever the pointer.
    readonly property string hyprSocketPath: {
        const signature = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
        return signature.length ? (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/hypr/" + signature + "/.socket.sock" : ""
    }
    Timer {
        id: cursorPoll
        interval: 16
        repeat: true
        triggeredOnStart: true
        running: root.dragHeld && root.hyprSocketPath.length > 0
        // One request at a time, a connection each (Hyprland's way).
        onTriggered: if (!cursorAsk.connected) cursorAsk.connected = true
    }
    Socket {
        id: cursorAsk
        path: root.hyprSocketPath
        onConnectedChanged: if (connected) { write("j/cursorpos"); flush() }
        // The JSON form: the plain one ends without a newline and is only
        // whole once Hyprland closes, and its close logs a socket warning
        // each time - this one is read at its brace and closed from here
        // first (probed, 60 requests: 60 answers, no warning).
        parser: SplitParser {
            splitMarker: "}"
            onRead: text => {
                cursorAsk.connected = false
                const point = NotchLogic.cursorPoint(text, root.dragOrigin.x, root.dragOrigin.y)
                if (point) root.dragTo(point.x, point.y)
            }
        }
    }
    // Where Hyprland finds the notch: one line per screen, `name x y width
    // height` in the layout's logical pixels, the open shape while it is
    // open, a few pixels past the drawn edge (a side's tab is narrow). Only
    // written when a shape changes (a tmpfs file), read only on that press.
    // Per compositor (its signature), so a nested session's shell never
    // writes the desktop's.
    readonly property string rectsPath: {
        const signature = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
        return signature.length ? Paths.runtimeDir + "/notch-rects-" + signature : ""
    }
    readonly property string rectsText: {
        const lines = []
        const reach = Metrics.notchGrabReach
        for (const screen of Quickshell.screens) {
            const rect = expandedRects[screen.name] || LayoutService.notchRect(screen.name)
            if (!rect || !onScreen(screen.name)) continue
            lines.push(screen.name + " " + [screen.x + rect.x - reach, screen.y + rect.y - reach,
                rect.width + reach * 2, rect.height + reach * 2].map(n => Math.round(n)).join(" "))
        }
        return lines.join("\n") + "\n"
    }
    onRectsTextChanged: rectsWrite.restart()
    Timer { id: rectsWrite; interval: 100; onTriggered: if (root.rectsPath.length) rectsFile.setText(root.rectsText) }
    FileView { id: rectsFile; path: root.rectsPath; printErrors: false }
    // And how Hyprland tells of the gesture: a line, "start SCREEN X Y N" at
    // the press on a notch (the pointer in global logical pixels) and "end N"
    // at the button's release, in a file this watches (inotify: nothing at
    // rest). Made here, so that it exists to be watched; whatever an earlier
    // session left in it is overwritten first.
    readonly property string dragSignalPath: rectsPath.length ? rectsPath.replace("notch-rects-", "notch-drag-") : ""
    FileView {
        id: dragSignal
        path: root.dragSignalPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const words = text().trim().split(/\s+/)
            if (words[0] === "start" && words.length >= 4) {
                const screen = Quickshell.screens.find(item => item.name === words[1])
                if (screen) root.pickUp(screen.name, Number(words[2]) - screen.x, Number(words[3]) - screen.y)
            } else if (words[0] === "end") root.letGo()
        }
        Component.onCompleted: if (root.dragSignalPath.length) setText("idle\n")
    }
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
    // What the strip shows, in its stored order (LayoutService.notchLayout).
    readonly property var collapsedItems: Logic.notchItems(LayoutService.notchLayout, "collapsed")
    readonly property var collapsedTypes: collapsedItems.map(item => item.type)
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
    // The types the strip on this screen leaves out; [] with "keep". The band
    // asks the same: it would show the taskbar's readouts a second time just
    // as the strip did.
    function dockDuplicatesOn(screenName) {
        if (!dockDuplicatesHidden) return []
        return NotchLogic.dockDuplicateTypes(dockDuplicates, {
            enabled: SettingsService.value("dock.enabled") === true,
            span: SettingsService.value("dock.span"),
            visibility: SettingsService.value("dock.visibility"),
            screens: dockScreenNames
        }, dockReadouts, screenName)
    }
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
            hasNotch: !!(state && state.shown) && LayoutService.notchRect(screenName) !== null,
            overviewOpen: !!(state && state.expanded)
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

    // Screens held expanded, by IPC or a click. A list, not one name: the
    // layout editor held every monitor's at once until round 26, and a
    // panel's way back opens the notch of its own screen while another may
    // be open (returnTo).
    property var forcedScreens: []
    // Synthetic now-playing data (IPC `notch previewMedia`); controls stay disabled.
    property bool mediaPreview: false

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
        return JSON.stringify({ reserve: reserve, visibility: visibility, fullscreen: fullscreen, hoverMode: hoverMode,
                                openDelay: openDelay, closeDelay: closeDelay, accentGlyphs: accentGlyphs,
                                hiddenPages: hiddenPages,
                                dockDuplicates: dockDuplicates,
                                size: size, bodyHeight: bodyHeight, bodyRadius: bodyRadius, bodyPadding: bodyPadding,
                                places: places, bars: bars, dragging: dragArmed ? dragScreen || "?" : "",
                                forced: forcedScreens.join(","), mediaPreview: mediaPreview, weatherTrackers: WeatherService.trackers,
                                display: displayKind, displayScreen: displayScreen,
                                screens: states, coveredBy: covered })
    }
}
