pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.theme
import "LayoutLogic.js" as Logic
import "notch/NotchLogic.js" as NotchLogic
import "ipc/IpcLogic.js" as IpcLogic

// Shared state of the notch (shell/notch/Notch.qml): its settings, the expansion requested
// over IPC (tests cannot hover) and a synthetic track for screenshots. Each notch reports
// what it shows, as ids and sizes only (no titles).
Singleton {
    id: root

    // Always on screen; windows keep out of its band unless "Reserve space" is off. Hidden
    // under a fullscreen window.
    readonly property bool reserve: SettingsService.value("notch.reserve") === true
    // ---- the open notch's pages ------------------------------------------
    // Paged by the wheel or two fingers (Notch.qml, NotchPages): Start and every page with
    // something to show (NotchLogic.shownPages). `showPage` asks a screen's notch for one (IPC).
    signal pageRequested(string screenName, string page)
    // The page on the open notch of `screenName`: false while it is closed
    // or the page is not among those it pages through.
    function showPage(screenName, page) {
        const state = states[String(screenName || "")] || null
        if (!state || !state.expanded || !Array.isArray(state.pages) || state.pages.indexOf(String(page)) < 0) return false
        pageRequested(String(screenName), String(page))
        return true
    }
    // Panels open out of the notch (or the pill) rather than below it (ShellPanel).
    readonly property bool panelsFromNotch: SettingsService.value("notch.panelOrigin") === "notch"
    // Where a panel that otherwise stands in the middle of the screen opens: out of the notch
    // when panels open from it and the panel has a screen, in the middle otherwise.
    function centrePlacement(screenName) {
        return panelsFromNotch && onScreen(screenName || "") ? "top-center" : "center"
    }
    // ---- the collapsed body -----------------------------------------------
    // The theme's height, bottom corners and air at both ends of the strip; the expanded
    // shape keeps the theme's own sizes.
    readonly property int bodyHeight: Metrics.notchHeight
    // The radius the body is drawn with, under the shell corner scale (Metrics.cornerScale).
    readonly property int drawnBodyRadius: Math.round(Metrics.notchRadius * Metrics.cornerScale)
    readonly property int bodyPadding: Metrics.notchPadding
    // ---- where it stands ---------------------------------------------------
    // Per monitor (`notch.places`, NotchLogic.parsePlaces); no entry is home, the top centre.
    // While dragged (shell/notch/NotchDrag.qml) its place is `dragPlaces`', written once on
    // the drop.
    // Through the text: every write of any setting hands out a new `data`, and only a string
    // property tells nothing changed, so the places are parsed (and every notch re-placed)
    // only when this one did.
    readonly property string placesText: SettingsService.value("notch.places") || ""
    readonly property var places: NotchLogic.parsePlaces(placesText)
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
    // The shape a screen's notch is drawn as: attached at home, a pill anywhere else
    // (NotchLogic.placedShape).
    function shapeOn(screenName) { return NotchLogic.placedShape(shownPlace(screenName)) }
    function pillOn(screenName) { return shapeOn(screenName) === "pill" }
    // "top", "left" or "right": where a screen's notch stands. On a side it is the half-round
    // tab with a dot - no strip, open only on a click.
    function edgeOn(screenName) { return shownPlace(screenName).edge }
    function sideOn(screenName) { return NotchLogic.sideEdge(edgeOn(screenName)) }
    // How far the tab keeps from a screen's ends: into the corners, not into their rounding.
    readonly property int sideMargin: Math.max(Metrics.notchSideMargin, AppearanceService.screenCornerRadius)
    // Off home on the top edge, the band is NotchReserve's.
    function reservesOffHome(screenName) {
        const place = shownPlace(screenName)
        return reserve && place.edge === "top" && !NotchLogic.isHome(place)
    }

    // ---- grown into a bar --------------------------------------------------
    // SUPER+R: the notch at home grows into a band across the top edge (shell/notch/
    // NotchBar.qml), per monitor (`notch.bars`, NotchLogic.parseBars). A notch elsewhere goes
    // home for it (`shownPlace`); the stored place is never written by it.
    readonly property string barsText: SettingsService.value("notch.bars") || ""
    readonly property var bars: NotchLogic.parseBars(barsText)
    function barOn(screenName) {
        return NotchLogic.barFor(bars, monitorOf(screenName), DisplayService.monitors || [])
    }
    function barWanted(screenName) {
        return onScreen(String(screenName || "")) && barOn(screenName)
    }
    // A closing band is still drawn: NotchBar holds its screen until it has shrunk back.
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
    // The screens whose band has been out since the start: its surface stays, closed and
    // empty, so the next SUPER+R is there at once (NotchBar). Never written to disk.
    property var barKept: ({})
    // Each screen's band window, for a popup opened from it to hold in its focus grab
    // (ShellPanel): a press on the band is then a click on it, where a press beside the grab
    // only ends it (Hyprland does not pass that press on to a layer surface).
    property var barWindows: ({})
    function setBarWindow(screenName, win) {
        const name = String(screenName || "")
        if (!name.length || barWindows[name] === (win || undefined)) return
        const next = Object.assign({}, barWindows)
        if (win) next[name] = win
        else delete next[name]
        barWindows = next
    }
    // Each screen's band as it stands out (screen coordinates): a panel out of the notch
    // grows out of the whole band and goes back into it (ShellPanel.heldOrigin).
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
    // When it was last switched: a band switched by SUPER+R grows out of the notch, one
    // stored open is simply there at a start.
    property real barToggledAt: 0
    function setBar(screenName, on) {
        const name = String(screenName || "")
        if (!name.length || !onScreen(name) || dragArmed) return false
        if (barOn(name) === (on === true)) return true
        barToggledAt = Date.now()
        return SettingsService.set("notch.bars", NotchLogic.withBar(bars, monitorOf(name), on === true, DisplayService.monitors || [])) !== false
    }
    function toggleBar(screenName) { return setBar(screenName, !barOn(screenName)) }
    // Where a screen's notch is drawn: at home while its band is out, else where it was put.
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
    // The drop: nothing written when it lands where it was (`set` leaves an unchanged value).
    function commitPlace(screenName, place) {
        const text = NotchLogic.withPlace(places, monitorOf(screenName), place, DisplayService.monitors || [])
        SettingsService.set("notch.places", text)
    }
    // ---- dragging it ---------------------------------------------------
    // ALT and the left button held on the notch and moved (a plain drag on the open notch
    // turns its pages). The layer surface hears no keys, so a non-consuming ALT+button bind
    // in hyprland.lua decides at the press whether it is on a notch (from `rectsPath`) and
    // tells this through a watched file (`dragSignalPath`). The notch is picked up at
    // `dragPoint`, follows it while `dragHeld` (`cursorPoll`) and is dropped when that goes
    // false. NotchDrag draws it meanwhile on `dragScreen`, in the screen's own coordinates.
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
    // The moves come from Hyprland, not from a surface's pointer events: which surface hears
    // the pointer during the drag is Hyprland's choice (over a window the notch that took the
    // press keeps every move), and a surface gets ~1000 events a second. This is one socket
    // request a frame, only while the drag is held.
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
        // The JSON form: the plain one is whole only once Hyprland closes, which logs a
        // socket warning each time; this one is read at its brace and closed from here.
        parser: SplitParser {
            splitMarker: "}"
            onRead: text => {
                cursorAsk.connected = false
                const point = NotchLogic.cursorPoint(text, root.dragOrigin.x, root.dragOrigin.y)
                if (point) root.dragTo(point.x, point.y)
            }
        }
    }
    // Where Hyprland finds the notch: one line per screen, `name x y width height` in logical
    // pixels, the open shape while open, a few pixels past the drawn edge. Written only when a
    // shape changes (tmpfs), read only on the press. Per compositor signature, so a nested
    // session's shell never writes the desktop's.
    readonly property string rectsPath: {
        const signature = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
        return signature.length ? Paths.runtimeDir + "/notch-rects-" + signature : ""
    }
    readonly property string rectsText: {
        const lines = []
        for (const screen of Quickshell.screens) {
            const line = NotchLogic.rectLine(screen.name, screen, expandedRects[screen.name] || LayoutService.notchRect(screen.name),
                                             Metrics.notchGrabReach)
            if (line.length) lines.push(line)
        }
        return lines.join("\n") + "\n"
    }
    onRectsTextChanged: rectsWrite.restart()
    Timer { id: rectsWrite; interval: 100; onTriggered: if (root.rectsPath.length) rectsFile.setText(root.rectsText) }
    FileView { id: rectsFile; path: root.rectsPath; printErrors: false }
    // How Hyprland tells of the gesture: "start SCREEN X Y N" at the press on a notch (global
    // logical pixels) and "end N" at the release, in a watched file (inotify: nothing at
    // rest). Made here so it exists to be watched; an earlier session's content is overwritten.
    readonly property string dragSignalPath: rectsPath.length ? rectsPath.replace("notch-rects-", "notch-drag-") : ""
    FileView {
        id: dragSignal
        path: root.dragSignalPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const signal = NotchLogic.dragSignal(text(), Quickshell.screens.map(item => ({ name: item.name, x: item.x, y: item.y })))
            if (signal && signal.kind === "start") root.pickUp(signal.screen, signal.x, signal.y)
            else if (signal && signal.kind === "end") root.letGo()
        }
        Component.onCompleted: if (root.dragSignalPath.length) setText("idle\n")
    }
    function endDrag() {
        dragArmed = false
        dragHeld = false
        dragScreen = ""
    }
    // The screens whose notch the drag's copy stands in for: set once the copy is on screen,
    // cleared before it goes, so one of the two is always drawn.
    property var dragCovers: ({})
    function setDragCover(screenName, covered) {
        const name = String(screenName || "")
        if ((dragCovers[name] === true) === (covered === true)) return
        const next = Object.assign({}, dragCovers)
        if (covered === true) next[name] = true
        else delete next[name]
        dragCovers = next
    }
    // A screen's notch stands at its stored place and is drawn again (after a drop): the
    // drag's copy hands back to it.
    signal placeSettled(string screenName)
    // What the strip shows, in its stored order (LayoutService.notchLayout).
    readonly property var collapsedItems: Logic.notchItems(LayoutService.notchLayout, "collapsed")
    readonly property var collapsedTypes: collapsedItems.map(item => item.type)
    // Every screen shows a notch: one that is here has it.
    function onScreen(screenName) { return Quickshell.screens.some(screen => screen.name === screenName) }

    // Screens held expanded, by IPC or a click. A list: a panel's way back opens its own
    // screen's notch while another may be open (returnTo).
    property var forcedScreens: []
    // Synthetic now-playing data (IPC `notch previewMedia`); controls stay disabled.
    property bool mediaPreview: false

    // screen name -> what its notch reports of itself (Notch.qml `reportState`).
    property var states: ({})

    // `page`: the page this open starts on rather than Start (the strip's timer
    // chip opens the Timer page); taken once by the notch as it opens.
    property var openPages: ({})
    function expand(screenName, page) {
        if (page) openPages[screenName] = String(page)
        else delete openPages[screenName]
        if (forcedScreens.indexOf(screenName) < 0) forcedScreens = forcedScreens.concat([screenName])
    }
    function takeOpenPage(screenName) {
        const page = openPages[screenName] || ""
        delete openPages[screenName]
        return page
    }
    // The open notch's shape per screen (screen coordinates), while expanded and a moment
    // after: a panel out of the notch grows out of that shape (ShellPanel.heldOrigin).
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

    // ---- the clock that travels (ClockFlight) --------------------------------
    // Where the notch's time stands on a screen ({ x, y, size, color, weight, alpha }):
    // `kind` "strip" (closed notch) or "open", for a panel the clock flies into or out of.
    // Each notch hands in a finder; nothing is measured until a flight asks.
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
    // The strip's time is hidden while a panel's clock flies into or out of it.
    property var heldClocks: ({})
    function holdClock(screenName, held) {
        const name = String(screenName || "")
        if ((heldClocks[name] === true) === (held === true)) return
        const next = Object.assign({}, heldClocks)
        if (held === true) next[name] = true
        else delete next[name]
        heldClocks = next
    }
    // A panel out of the open notch goes back into it (the control center's clock, clicked):
    // the notch opens at once underneath, and the panel shrinks into it.
    signal returnRequested(string screenName)
    function returnTo(screenName) {
        const name = String(screenName || "")
        returnRequested(name)
        expand(name)
    }

    // One screen, or every one when none is named (IPC `collapse`).
    function collapse(screenName) {
        const name = screenName ? String(screenName) : ""
        const next = name.length ? forcedScreens.filter(item => item !== name) : []
        if (next.length !== forcedScreens.length) forcedScreens = next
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
        return JSON.stringify({ reserve: reserve, bodyHeight: bodyHeight, bodyPadding: bodyPadding,
                                // Without the monitors' descriptions (serial numbers).
                                places: IpcLogic.withoutDescriptions(places), bars: IpcLogic.withoutDescriptions(bars),
                                dragging: dragArmed ? dragScreen || "?" : "",
                                forced: forcedScreens.join(","), mediaPreview: mediaPreview, weatherTrackers: WeatherService.trackers,
                                screens: states, coveredBy: covered })
    }
}
