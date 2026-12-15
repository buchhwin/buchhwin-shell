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
    // Settings is a window of its own (round 20, the user: moved and sized by
    // Hyprland like any window), not a panel: it opens beside whatever panel
    // is up, takes no scrim and is not closed by another panel opening.
    // `settingsSerial` counts the opens, so an open while it is up still
    // turns to the page asked for.
    property bool settingsOpen: false
    property var settingsArgs: ({})
    property int settingsSerial: 0
    // The panel Settings was opened over (`openOver`, the welcome tour's
    // "Choose city"): it comes back when Settings closes, as it did when
    // Settings was a panel.
    property var settingsReturnTo: null

    // How many frames each panel's last open animation was drawn in. Counts
    // only, for `popup frames`: a 220 ms open at 60 Hz is about thirteen, and a
    // number far below that is the difference between an animation that looks
    // wrong and one that is barely drawn at all.
    property var openFrames: ({})
    function reportOpenFrames(panelId, frames, worstMs) {
        const next = Object.assign({}, openFrames)
        next[panelId] = { frames: frames, worstMs: worstMs }
        openFrames = next
    }
    // The screen the panels open on, held *by name* and resolved against the
    // screens there are now. Holding the screen object itself kept a dangling
    // one after that monitor was unplugged, and every panel window stayed
    // bound to it; by name, an unplugged monitor falls back to the first
    // screen there is the moment the list changes. Read-only on purpose: the
    // layout editor used to assign the object directly, and now asks for the
    // focused screen like `open` does.
    property string screenName: ""
    readonly property var screen: Quickshell.screens.find(item => item.name === screenName)
        || (Quickshell.screens.length ? Quickshell.screens[0] : null)

    function useFocusedScreen() {
        const focused = focusedScreen()
        screenName = focused ? focused.name : ""
    }

    function focusedScreen() {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        return Quickshell.screens.find(item => item.name === name)
            || (Quickshell.screens.length ? Quickshell.screens[0] : null)
    }

    // ---- the scrim --------------------------------------------------------
    // One scrim for all of them, on its own surface (shell/components/
    // ScrimLayer.qml, which carries the measurements and the reason). These
    // two are what it reads, and they are set here rather than derived from
    // `active`, because a handover clears `active` for an instant on its way
    // to the next panel and the scrim must not see that.
    property bool scrimWanted: false
    property color scrimColor: Colors.scrim
    // Counted up whenever the scrim is wanted over a fullscreen window - an
    // open over one, or one going fullscreen while a panel is open: the scrim
    // maps its surface anew for it (ScrimLayer, which says why). The second
    // half is new (2026-11-03): nested, a window made fullscreen under an open
    // control center took the dimming away until the next open.
    property int scrimOverFullscreen: 0
    // Whether the scrim's surface has a reason to be on screen (round 22: it
    // is mapped only then, and while its dim fades out - ScrimLayer). A panel
    // is up, a handover included (`scrimWanted`, not `active`), that it dims
    // or whose outside click it takes. Never for the switcher, which dims and
    // catches on its own surface.
    readonly property bool scrimDims: SettingsService.value("appearance.panelScrim") === true
    readonly property bool scrimHeld: scrimWanted && active !== "switcher" && (scrimDims || outsideCloses)
    readonly property bool scrimCovered: scrimWanted && HyprlandService.fullscreenOn(screen)
    onScrimCoveredChanged: if (scrimCovered) scrimOverFullscreen += 1
    // **A screen that goes away takes the scrim with it** (2026-11-03). The
    // scrim was mapped for as long as the dimming was on (since round 22 only
    // while a panel is up, which narrows this but does not end it), so when
    // the dock dropped its screens (a login, a resume) and the scrim was on
    // one of them, its surface went with the screen - "attempted to use dangling
    // screen object" in the log - and nothing ever made it again: no
    // `buchhwin-scrim` in `hyprctl layers`, no dimming behind any panel for
    // the rest of the session, the switch in Settings still on ("it keeps
    // turning itself off"). Nested: an output removed under the scrim, and
    // every open after it undimmed, fullscreen or not. So shell.qml builds it
    // anew whenever the screens change; a new surface lands where a move to
    // another screen already put it, above the notch in the Top layer.
    property bool scrimBuilt: true
    Connections {
        target: Quickshell
        function onScreensChanged() { root.rebuildScrim() }
    }
    function rebuildScrim() {
        if (!scrimBuilt) return
        scrimBuilt = false
        Qt.callLater(() => { root.scrimBuilt = true })
    }
    // The panel that is on screen says how deep its scrim is, as it always
    // did; `ShellPanel` pushes it here when it becomes the active one.
    // And whether a click beside it closes it: the scrim's surface is what
    // that click lands on, now that a panel's surface is only its card.
    property bool outsideCloses: true
    // The open panel came out of the notch and stands in for it: the notch
    // on that screen hides until it closes (Notch.qml).
    property bool overNotch: false
    // And it has drawn its first frame (round 21): the notch makes way only
    // then. It went at once, and the panel's surface takes a round trip
    // before it draws - three frames with neither, so the panel seemed to
    // spawn at the top instead of growing out of the notch.
    property bool overNotchDrawn: false
    // Both are this open's and no other's (round 22). Nothing cleared them,
    // and the Alt+Tab switcher - opened here, but no ShellPanel, so it never
    // reports - took the last notch panel's true/true: the pill faded out on
    // every Alt+Tab. `open` clears them for every new panel, `close` when
    // nothing comes back. A handover from one panel out of the notch to
    // another on the same screen (the control center's tile opening the
    // dashboard, a dialog closing back to its panel) keeps "drawn": the notch
    // stays away under the two cards instead of fading in for the frames the
    // new surface needs before it draws, and out again.
    property bool notchHandover: false
    // One panel out of the notch opening over another (the control center,
    // then the wallpaper picker): the new one grows out of the card the old
    // one had, and the old one is gone at once - not one shrinking into the
    // notch while the other grows out of it. The panel that closes leaves
    // its card here (`leaveCard`), the one that opens in the same moment on
    // the same screen takes it (`takeCard`) and says so (`cardTaken`).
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
    function reportScrim(panelId, color, closesOnOutsideClick, fromNotch) {
        if (active !== panelId) return
        scrimColor = color
        outsideCloses = closesOnOutsideClick !== false
        overNotch = fromNotch === true
        overNotchDrawn = overNotch && notchHandover
    }

    // Panels built on demand (shell.qml's LazyLoaders): a panel is built at the
    // start whether it opens or not (testing.md pitfall 101), and these may
    // never open in a session - the dock's menu, the start menu, the tour
    // after the first start, Settings, the dialogs (Wi-Fi password, pairing,
    // drive unlock, event editor), the power menu, the shortcut sheet, the
    // emoji and wallpaper pickers, the clipboard and notification histories,
    // the display switcher.
    // Each ShellPanel says when it is there.
    //
    // Opening one that is not there asks for it (`demanded`, which its loader
    // reads alongside its feature), and the open waits for the panel to report
    // in (`pending`). Neither `active` nor the scrim moves before: a scrim
    // raised for a panel that is not there dims over nothing and catches the
    // next click (pitfall 110). A loader whose feature is off builds nothing,
    // and then nothing opens.
    readonly property var lazyPanels: ["dockMenu", "startMenu", "welcome", "settings", "eventEditor",
                                       "wifiPassword", "pairing", "driveUnlock", "powerMenu", "shortcutSheet",
                                       "emoji", "wallpaperPicker", "clipboard", "notifications", "trayMenu",
                                       "displaySwitcher"]
    // How many of each panel there are: counted, not flagged, because a
    // loader switched off and on again builds the new one before the old one
    // is gone (it is deleted at the end of the turn), and the old one's
    // goodbye must not take the new one's place with it.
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

    // ---- letting a long-closed panel go (round 23) ---------------------------
    // A lazy panel used to stay for the rest of the session once opened: the
    // power menu, the clipboard, the pickers, the notification centre - some
    // 40 MB nested after opening everything once (round 23 review), held for
    // panels most sessions open once. Settings already lets its page and its
    // window go a minute after the close (SettingsPanel, shell.qml); the
    // others now go `releaseAfterMs` after theirs, and the next open builds
    // the panel again (10-40 ms, pitfall 101) - not again for every open of
    // a busy minute, which is why it waits.
    //
    // Each ShellPanel says when it is idle - closed, its close animation
    // done, and holding nothing typed that a rebuild would throw away
    // (`holdsInput`: the event editor's kept draft). One timer for all of
    // them, armed for the earliest due and only while one is waiting: nothing
    // runs at rest. Not one that a dialog over it will hand back to
    // (`returnTo`), which would then find nothing to reopen; its wait starts
    // anew. Settings is a window, not a ShellPanel, and keeps its own.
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
            // Closed "in the future": the wall clock was set back since. Its
            // wait starts again from now, or the panel stayed built until the
            // clock caught up, the timer firing every wait meanwhile.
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
            // The panel it is opened from goes (round 21): its scrim and its
            // keyboard grab stayed over the new window - Settings opened dim,
            // under the card, and took no typing until a click.
            if (active.length) close()
            settingsReturnTo = back
            settingsArgs = opts
            settingsSerial++
            settingsOpen = true
            return true
        }
        if (!canOpen(panelId)) {
            if (lazyPanels.indexOf(panelId) < 0) return false
            // Set before the demand: a LazyLoader builds its item at once
            // (`active` loads synchronously; while the shell itself is still
            // being built, within the same turn), and the panel reports in
            // from inside that.
            pending = { panel: panelId, args: options || {} }
            demand(panelId)
            if (!isPresent(panelId)) Qt.callLater(dropUnbuilt)
            return true
        }
        pending = null
        // Kept once opened, until its feature goes or it has been closed for
        // a while (release): the tour's loader, for one, would let it go the
        // moment it marks itself completed, in the middle of its closing.
        demand(panelId)
        // `onScreen`: a panel that belongs to a place on one screen (the
        // dock's menu, beside its icon) opens there, wherever the focus is.
        const wanted = options && typeof options.onScreen === "string"
            ? Quickshell.screens.find(item => item.name === options.onScreen) : null
        const fromScreen = screenName
        if (wanted) screenName = wanted.name
        else useFocusedScreen()
        if (active !== panelId) {
            notchHandover = overNotch && overNotchDrawn && (active.length > 0 || handingBack)
                && screenName === fromScreen
            overNotch = false
            overNotchDrawn = false
        }
        // Switching panels: close the old one before the arguments change, so
        // it keeps its own placement (anchorX …) during its close animation.
        if (active.length && active !== panelId) active = ""
        args = options || {}
        // A ShellPanel reports its scrim (and whether it is out of the notch)
        // from inside this assignment.
        active = panelId
        notchHandover = false
        scrimWanted = true
        return true
    }
    // ---- a focus grab lost to a handover (25.11.) ----------------------------
    // The open panel's focus grab (ShellPanel) is cleared by a press beside
    // it - and by the card of the panel it took over from going away: that
    // card still held the keyboard or the pointer (the new surface has not
    // drawn yet when its grab starts, and the control center's surface is as
    // tall as the screen), so Hyprland (0.57) refocuses the last window as it
    // unmaps, a window the new grab does not hold, and ends the grab as if a
    // click had landed there. The shell took that for a click beside and
    // closed the new panel: Super+O, Super+W, Super+O, Super+W left nothing
    // open (nested at 4K: the fourth key, every time). A grab cleared within
    // `grabSettleMs` of a panel's surface going is that, not a press: the
    // panel stays and grabs again (true). Anything else closes it, as before.
    property real hiddenAt: 0
    readonly property int grabSettleMs: 250
    function reportHidden() { hiddenAt = Date.now() }
    function grabCleared(panelId, now) {
        if (active !== panelId || !outsideCloses) return false
        if ((now === undefined ? Date.now() : now) - hiddenAt <= grabSettleMs) return true
        close()
        return false
    }

    // Set while close() hands back to the panel underneath: that open is a
    // handover too, though `active` is already empty when it runs.
    property bool handingBack: false

    // Dialogs (Wi-Fi password, pairing, event editor) opened over a panel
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
            // The panel underneath may have gone meanwhile (the start menu
            // unloaded with the dock while a pairing dialog was over it):
            // then there is nothing to hand back to.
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

    // Out of the way of a window that is about to open - a KDE dialog, a file
    // picker, an app (round 21): the open panel holds the keyboard and the
    // Settings window floats over tiled windows, so a dialog opened under
    // either was unusable. Both go; the caller's page comes back on its own
    // where it says so.
    // Settings opened over a panel (the tour's "Choose city") does not hand
    // back to it here (round 22): the tour came back over the very dialog it
    // stepped aside for and took its keyboard.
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
