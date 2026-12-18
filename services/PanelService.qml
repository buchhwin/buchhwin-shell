pragma Singleton
import Quickshell
import Quickshell.Hyprland
import QtQuick
import qs.theme

// One shell panel is open at a time; it opens on the focused monitor.
Singleton {
    id: root
    property string active: ""
    property var args: ({})
    // Settings is a window of its own, not a panel: it opens beside any panel, takes no scrim
    // and is not closed by another panel opening. `settingsSerial` counts the opens, so an
    // open while it is up still turns to the page asked for.
    property bool settingsOpen: false
    property var settingsArgs: ({})
    property int settingsSerial: 0
    // The panel Settings was opened over (`openOver`): it comes back when Settings closes.
    property var settingsReturnTo: null

    // Frames each panel's last open animation was drawn in, for `popup frames`
    // (a 220 ms open at 60 Hz is about thirteen).
    property var openFrames: ({})
    function reportOpenFrames(panelId, frames, worstMs) {
        const next = Object.assign({}, openFrames)
        next[panelId] = { frames: frames, worstMs: worstMs }
        openFrames = next
    }
    // The screen the panels open on, held by name: a held screen object dangles once its
    // monitor is unplugged, a name falls back to the first screen there is.
    property string screenName: ""
    readonly property var screen: Quickshell.screens.find(item => item.name === screenName)
        || (Quickshell.screens.length ? Quickshell.screens[0] : null)

    function focusedScreen() {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        return Quickshell.screens.find(item => item.name === name)
            || (Quickshell.screens.length ? Quickshell.screens[0] : null)
    }

    // ---- the scrim --------------------------------------------------------
    // One scrim for all panels, on its own surface (shell/components/ScrimLayer.qml). Set
    // here rather than derived from `active`: a handover clears `active` for an instant.
    property bool scrimWanted: false
    property color scrimColor: Colors.scrim
    // Counted up whenever the scrim is wanted over a fullscreen window (an open over one, or
    // one going fullscreen under a panel): the scrim maps its surface anew (ScrimLayer).
    property int scrimOverFullscreen: 0
    // Whether the scrim's surface has a reason to be mapped: a panel is up (handover
    // included), which it dims or whose outside click it takes. Never for the switcher, which
    // dims on its own surface.
    readonly property bool scrimDims: SettingsService.value("appearance.panelScrim") === true
    readonly property bool scrimHeld: scrimWanted && active !== "switcher"
    readonly property bool scrimCovered: scrimWanted && HyprlandService.fullscreenOn(screen)
    onScrimCoveredChanged: if (scrimCovered) scrimOverFullscreen += 1
    // A screen that goes away takes the scrim's surface with it, and nothing would make it
    // again, so shell.qml builds the scrim anew whenever the screens change. A panel open
    // there loses its surface the same way, even when its screen falls back: it is closed,
    // with no hand-back, which would open the panel underneath on another screen.
    property bool scrimBuilt: true
    Connections {
        target: Quickshell
        function onScreensChanged() {
            root.leaveGoneScreen()
            root.rebuildScrim()
        }
    }
    function leaveGoneScreen() {
        if (active.length && screenName.length && !Quickshell.screens.some(item => item.name === screenName))
            close()
    }
    function rebuildScrim() {
        if (!scrimBuilt) return
        scrimBuilt = false
        Qt.callLater(() => { root.scrimBuilt = true })
    }
    // The panel on screen says how deep its scrim is; `ShellPanel` pushes it here. A click
    // beside a panel lands on the scrim's surface and closes it.
    // The open panel came out of the notch and stands in for it: the notch on that screen
    // hides until it closes (Notch.qml).
    property bool overNotch: false
    // And it has drawn its first frame: the notch makes way only then, or the panel seems
    // to spawn at the top instead of growing out of the notch.
    property bool overNotchDrawn: false
    // Both belong to this open only: `open` clears them for every new panel, `close` when
    // nothing comes back (the Alt+Tab switcher never reports). A handover between two notch
    // panels on the same screen keeps "drawn", so the notch does not flash in between.
    property bool notchHandover: false
    // A notch panel opening over another grows out of the old one's card, and the old one is
    // gone at once: the closing panel leaves its card (`leaveCard`), the one opening in the
    // same moment on the same screen takes it (`takeCard`) and says so (`cardTaken`).
    property var leftCard: null
    // Taken: the old card stands until the new panel has drawn (ShellPanel's
    // `holdingCard`), then `releaseCard` lets it go.
    signal cardTaken(string panelId)
    signal cardReleased(string panelId)
    property string lastTakenFrom: ""
    function releaseCard(panelId) { cardReleased(String(panelId || "")) }
    // A panel's clock where it stands on its screen (ShellPanel.clockPlace),
    // for the next panel's clock to fly out of in a handover.
    property var clockFinders: ({})
    function setClockFinder(panelId, finder) {
        const next = Object.assign({}, clockFinders)
        if (finder) next[panelId] = finder
        else delete next[panelId]
        clockFinders = next
    }
    function clockPlace(panelId) {
        const finder = clockFinders[String(panelId || "")]
        return typeof finder === "function" ? finder() : null
    }
    function leaveCard(panelId, screenName, rect) {
        leftCard = rect && rect.width > 0 && rect.height > 0
            ? { panel: String(panelId || ""), screen: String(screenName || ""), rect: rect, time: Date.now() } : null
    }
    function takeCard(panelId, screenName) {
        const left = leftCard
        leftCard = null
        if (!left || left.panel === panelId || left.screen !== String(screenName || "") || Date.now() - left.time > 100) return null
        lastTakenFrom = left.panel
        cardTaken(left.panel)
        return left.rect
    }
    function reportScrim(panelId, color, fromNotch) {
        if (active !== panelId) return
        scrimColor = color
        overNotch = fromNotch === true
        overNotchDrawn = overNotch && notchHandover
    }

    // Panels built on demand (shell.qml's LazyLoaders) because they may never open in a
    // session. Opening one that is not there asks for it (`demanded`) and waits for it to
    // report in (`pending`); neither `active` nor the scrim moves before, or the scrim would
    // dim over nothing and catch the next click. A loader whose feature is off builds nothing.
    readonly property var lazyPanels: ["dockMenu", "settings",
                                       "wifiPassword", "pairing", "powerMenu", "shortcutSheet",
                                       "emoji", "wallpaperPicker", "clipboard", "notifications", "trayMenu"]
    // Counted, not flagged: a loader switched off and on builds the new panel before the old
    // one is deleted, and the old one's goodbye must not take the new one with it.
    property var present: ({})
    property var demanded: ({})
    // { panel, args }: the open that waits for its panel, or null.
    property var pending: null
    function isPresent(panelId) { return (present[panelId] || 0) > 0 }
    function reportPresent(panelId, on) {
        const count = Math.max(0, (present[panelId] || 0) + (on ? 1 : -1))
        const next = Object.assign({}, present)
        if (count > 0) next[panelId] = count
        else delete next[panelId]
        present = next
        // Built for an open that waits: it runs once the panel is complete
        // (this is called from inside its creation), unless another open or a
        // close came first.
        if (on && pending && pending.panel === panelId) Qt.callLater(openPending)
        if (count > 0) return
        if (pending && pending.panel === panelId) pending = null
        // Unloaded while it was open (the dock switched off): put the scrim down.
        if (active === panelId) close(panelId)
    }
    function canOpen(panelId) {
        return lazyPanels.indexOf(panelId) < 0 || isPresent(panelId)
    }
    function demand(panelId) {
        if (lazyPanels.indexOf(panelId) < 0 || demanded[panelId] === true) return
        const next = Object.assign({}, demanded)
        next[panelId] = true
        demanded = next
    }
    // The panel's feature went off (shell.qml), or it has been closed for a
    // while (below): its loader lets it go, and it is built again only when
    // it is opened again.
    function release(panelId) {
        if (demanded[panelId] !== true) return
        const next = Object.assign({}, demanded)
        delete next[panelId]
        demanded = next
    }

    // ---- letting a long-closed panel go ---------------------------------------
    // A lazy panel is released `releaseAfterMs` after it went idle (closed, animation done)
    // and is built again on the next open; the wait keeps a busy minute from rebuilding it
    // on every open. One timer, armed only while one is waiting. Not one a
    // dialog over it will hand back to (`returnTo`). Settings is a window and keeps its own.
    readonly property int releaseAfterMs: 180000
    // panel id -> when it went idle (Date.now()).
    property var idleSince: ({})
    function reportIdle(panelId, idle) {
        if (panelId === "settings" || lazyPanels.indexOf(panelId) < 0) return
        if ((idleSince[panelId] !== undefined) === idle) return
        const next = Object.assign({}, idleSince)
        if (idle) next[panelId] = Date.now()
        else delete next[panelId]
        idleSince = next
        armRelease()
    }
    function heldBack(panelId) {
        const back = args && args.returnTo
        return panelId === active || (pending !== null && pending.panel === panelId)
            || (back && back.panel === panelId) || (settingsReturnTo !== null && settingsReturnTo.panel === panelId)
    }
    function armRelease() {
        const ids = Object.keys(idleSince)
        if (!ids.length) { releaseTimer.stop(); return }
        const due = Math.min.apply(null, ids.map(id => idleSince[id])) + releaseAfterMs
        // A wall clock set back would push the due time out of reach: never
        // more than one wait from now.
        releaseTimer.interval = Math.max(1000, Math.min(releaseAfterMs, due - Date.now()))
        releaseTimer.restart()
    }
    function releaseIdle() {
        const now = Date.now()
        const next = Object.assign({}, idleSince)
        for (const id of Object.keys(idleSince)) {
            // Closed "in the future": the wall clock was set back. Its wait starts again
            // from now, or the timer would fire every wait until the clock caught up.
            if (idleSince[id] > now) { next[id] = now; continue }
            if (now - idleSince[id] < releaseAfterMs) continue
            if (heldBack(id)) { next[id] = now; continue }
            delete next[id]
            release(id)
        }
        idleSince = next
        armRelease()
    }
    Timer {
        id: releaseTimer
        onTriggered: root.releaseIdle()
    }
    function openPending() {
        if (!pending) return
        const waiting = pending
        pending = null
        open(waiting.panel, waiting.args)
    }
    // Not built by the next turn: its loader's feature is off. The open is
    // dropped rather than left to fire whenever the panel is built later.
    function dropUnbuilt() {
        if (pending && !isPresent(pending.panel)) pending = null
    }

    function open(panelId, options) {
        if (panelId === "settings") {
            demand("settings")
            const opts = Object.assign({}, options || {})
            const back = opts.returnTo || null
            delete opts.returnTo
            // The panel it is opened from goes: its scrim and keyboard grab would stay over
            // the new window.
            if (active.length) close()
            settingsReturnTo = back
            settingsArgs = opts
            settingsSerial++
            settingsOpen = true
            return true
        }
        if (!canOpen(panelId)) {
            // Set before the demand: a LazyLoader builds its item synchronously, and the
            // panel reports in from inside that.
            pending = { panel: panelId, args: options || {} }
            demand(panelId)
            if (!isPresent(panelId)) Qt.callLater(dropUnbuilt)
            return true
        }
        pending = null
        // Kept once opened, until its feature goes or it has been closed for a while
        // (release), not dropped by a loader in the middle of its close.
        demand(panelId)
        // `onScreen`: a panel that belongs to a place on one screen (the
        // dock's menu, beside its icon) opens there, wherever the focus is.
        const wanted = options && typeof options.onScreen === "string"
            ? Quickshell.screens.find(item => item.name === options.onScreen) : null
        const fromScreen = screenName
        const to = wanted || focusedScreen()
        const toScreen = to ? to.name : ""
        if (active !== panelId) {
            notchHandover = overNotch && overNotchDrawn && (active.length > 0 || handingBack)
                && toScreen === fromScreen
            overNotch = false
            overNotchDrawn = false
        }
        // Switching panels: close the old one before the arguments and the screen change,
        // so it keeps its own placement (anchorX …) and its card's screen during its close.
        if (active.length && active !== panelId) active = ""
        screenName = toScreen
        args = options || {}
        // A ShellPanel reports its scrim (and whether it is out of the notch)
        // from inside this assignment.
        active = panelId
        notchHandover = false
        scrimWanted = true
        return true
    }
    // ---- a focus grab lost to a handover ---------------------------------------
    // A panel's focus grab is also cleared when the card of the panel it took over from
    // unmaps (Hyprland refocuses the last window). A grab cleared within `grabSettleMs` of a
    // panel's surface going is that, not a press beside: the panel stays and grabs again.
    property real hiddenAt: 0
    readonly property int grabSettleMs: 250
    function reportHidden() { hiddenAt = Date.now() }
    function grabCleared(panelId, now) {
        if (active !== panelId) return false
        if ((now === undefined ? Date.now() : now) - hiddenAt <= grabSettleMs) return true
        close()
        return false
    }

    // Set while close() hands back to the panel underneath: that open is a
    // handover too, though `active` is already empty when it runs.
    property bool handingBack: false

    // Dialogs (Wi-Fi password, pairing) opened over a panel
    // return to it when they close. The panel reopens with its previous
    // arguments (e.g. its place below a pill) plus `returnArgs` (e.g. the
    // settings page or the selected day).
    function openOver(panelId, options, returnArgs) {
        let back = null
        if (active === panelId) {
            back = args.returnTo || null
        } else if (active.length) {
            const previous = Object.assign({}, args, returnArgs || {})
            delete previous.returnTo
            back = { panel: active, args: previous }
        }
        open(panelId, Object.assign({}, options || {}, back ? { returnTo: back } : {}))
    }

    function close(panelId) {
        if (panelId === "settings") {
            if (!settingsOpen) return
            settingsOpen = false
            const back = settingsReturnTo
            settingsReturnTo = null
            if (back && canOpen(back.panel)) open(back.panel, back.args)
            return
        }
        // An open still waiting for its panel is closed as well.
        if (pending && (panelId === undefined || pending.panel === panelId)) pending = null
        if (panelId === undefined || active === panelId) {
            const returnTo = panelId !== undefined && args ? args.returnTo : null
            // The panel underneath may have gone meanwhile: then there is
            // nothing to hand back to.
            const back = returnTo && canOpen(returnTo.panel) ? returnTo : null
            active = ""
            args = {}
            // Only a close with nothing behind it takes the scrim down: a
            // close that reopens the panel underneath is a handover, and the
            // scrim stays exactly where it is.
            scrimWanted = !!back
            if (back) {
                handingBack = true
                open(back.panel, back.args)
                handingBack = false
            } else {
                overNotch = false
                overNotchDrawn = false
            }
        }
    }

    // Out of the way of a window about to open (a KDE dialog, a file picker, an app): the
    // open panel holds the keyboard and Settings floats over tiled windows. Settings opened
    // over a panel does not hand back to it here, or that panel would grab the dialog's keys.
    function stepAside() {
        if (active.length) close()
        settingsReturnTo = null
        close("settings")
    }

    function toggle(panelId, options) {
        if (isOpen(panelId)) close(panelId)
        else open(panelId, options)
    }

    function isOpen(panelId) {
        return panelId === "settings" ? settingsOpen : active === panelId
    }
}
