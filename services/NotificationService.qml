pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick
import "notifications/NotificationLogic.js" as Logic
import "notifications/QuietLogic.js" as Quiet
import "lock/LockLogic.js" as LockLogic

// Session notification server, popup queue and Do Not Disturb. DND modes:
// off, 1h, manual (on). The mode survives reloads.
Singleton {
    id: root
    // Nested test sessions share the host's session bus: a nested server would steal
    // org.freedesktop.Notifications whenever the real shell restarts, so nested shells run it
    // only with BUCHHWIN_NESTED_NOTIFICATIONS=1. The lock process never runs one: it would
    // take the name, and the notifications, while the screen is locked.
    readonly property bool serverWanted: !LockLogic.lockProcess(Quickshell)
        && (Quickshell.env("BUCHHWIN_NESTED") !== "1" || Quickshell.env("BUCHHWIN_NESTED_NOTIFICATIONS") === "1")
    readonly property var server: serverLoader.item
    readonly property int maxPopups: 3
    // How many notifications the history keeps: every one is tracked, image and all, until
    // dismissed, and nothing else lets one go.
    readonly property int maxHistory: 100
    // And how many of them may hold a picture of their own (Logic.carriesPixels); older ones
    // beyond this expire like those beyond `maxHistory`.
    readonly property int maxImages: 20
    readonly property var history: server ? server.trackedNotifications.values : []
    property var popups: []
    // The notifications that came while the centre was closed, by id (id -> true); opening the
    // centre clears the marks.
    property var unseen: ({})
    readonly property int unread: Logic.unreadCount(history, unseen)
    // When each notification came, by id (ms since the epoch), for the centre's cards. One
    // carried over a shell restart has none.
    property var arrivals: ({})
    function arrivalOf(notification) {
        const stamp = notification ? arrivals[notification.id] : undefined
        return stamp > 0 ? stamp : 0
    }
    // True while Clear all dismisses the history one by one: the centre empties its list once
    // instead of reworking it for each.
    property bool clearing: false
    property string dndMode: "off"
    property real dndUntil: 0
    property real now: Date.now()
    readonly property bool dndActive: Logic.dndActive(dndMode, dndUntil, now)
    readonly property bool dndTimed: Logic.TIMED_DND.indexOf(dndMode) >= 0

    // ---- keeping quiet by itself ---------------------------------------------
    // The popups are this process's: the session's, and a nested shell's own notices. The
    // lock process shows none.
    readonly property bool popupsHere: !LockLogic.lockProcess(Quickshell)
    // Under the session lock nobody sees a popup: a notification goes to the history and
    // counts as unread, but its popup is not queued (Logic.popsUnderLock: an urgent one is,
    // and waits for the unlock). Popups up when the lock comes go with it, an urgent one
    // excepted, so the unlock brings no burst of stale ones. The shell's notices likewise.
    readonly property bool sessionLocked: LockStateService.locked
    onSessionLockedChanged: {
        if (!sessionLocked) return
        const kept = Logic.underLock(popups, item => isCritical(item))
        if (!Logic.sameSequence(kept, popups)) popups = kept
    }
    // With more than one screen, a fullscreen window on the focused one sends the popups to
    // another screen that has none instead of holding them back. "" is the focused screen.
    // Worked out only while the focused window is fullscreen, never in the lock process.
    readonly property string popupScreenName: popupsHere && HyprlandService.fullscreenActive && Quickshell.screens.length > 1 ? elsewhereScreen() : ""
    function elsewhereScreen() {
        const focused = PanelService.focusedScreen()
        const name = focused ? focused.name : ""
        return Quiet.popupScreen(name, Quickshell.screens.map(screen => ({
            name: screen.name, fullscreen: screen.name === name || HyprlandService.fullscreenOn(screen) })), true)
    }
    // Why the popups keep quiet by themselves: "fullscreen" or "" (Quiet.reason). Citrix's
    // fullscreen desktop (Wfica) holds nothing back: a remote desktop is a workplace.
    readonly property string quietReason: Quiet.reason({
        suppressFullscreen: SettingsService.value("notifications.suppressFullscreen") === true,
        fullscreenActive: HyprlandService.fullscreenActive,
        appId: HyprlandService.activeAppId,
        exceptions: "Wfica",
        elsewhere: popupScreenName.length > 0
    })
    readonly property bool autoSuppressed: quietReason.length > 0
    readonly property bool suppressed: dndActive || autoSuppressed

    // "Until 14:30" and the rest (Logic.dndLabel), the time as the clock shows it.
    readonly property string dndLabel: Logic.dndLabel(dndMode, dndUntil, now, SettingsService.twelveHourClock)

    function setDnd(mode) {
        const current = Date.now()
        let until = 0
        if (mode === "1h") until = current + 3600000
        else if (mode !== "manual") mode = "off"
        dndMode = mode
        dndUntil = until
        now = Date.now()
        saveState()
        scheduleExpiry()
    }

    function toggleDnd() { setDnd(dndActive ? "off" : "manual") }

    function clearAll() {
        const values = root.history.slice()
        clearing = true
        try {
            for (let i = values.length - 1; i >= 0; --i) values[i].dismiss()
        } finally {
            clearing = false
        }
        popups = popups.filter(item => item && item.internal === true)
        unseen = ({})
    }

    // The notifications Dismiss all from an app lets go, while it does: the centre leaves
    // them out at once rather than reworking its list, and building the next card into the
    // group's shown places, for each one it dismisses.
    property var leaving: []
    function dismissGroup(items) {
        const values = (items || []).slice()
        if (!values.length) return
        leaving = values
        try {
            for (const notification of values) notification.dismiss()
        } finally {
            leaving = []
        }
    }

    // The oldest beyond `maxHistory` expire (not dismissed: nobody closed them), so a waiting
    // sender hears they closed; so do the older ones beyond the newest `maxImages` with a
    // picture. A popup on screen is left alone and goes with a later arrival.
    function trimHistory() {
        if (!server) return
        const values = server.trackedNotifications.values
        const old = Logic.overflow(values, maxHistory, popups, maxImages)
        for (const notification of old) notification.expire()
        expireTransients()
        // The marks and stamps of the ones that have gone, whichever way.
        const left = server.trackedNotifications.values
        const marks = Logic.forHistory(unseen, left)
        if (marks !== unseen) unseen = marks
        const stamps = Logic.forHistory(arrivals, left)
        if (stamps !== arrivals) arrivals = stamps
    }

    function hidePopup(notification) {
        popups = popups.filter(item => item !== notification)
    }

    // A transient notification (the sender's hint: not to be kept) lives only as long as its
    // popup: once that has gone, or when it never came, it expires rather than wait in the
    // history as unread news.
    function expireTransients() {
        if (!server) return
        for (const notification of Logic.spentTransients(server.trackedNotifications.values, popups))
            notification.expire()
    }

    // The centre opened: everything in it is seen, however it was opened.
    function markRead() {
        unseen = ({})
    }

    // One the user closed by hand on its popup (a click, an action, a reply): seen.
    function markSeen(notification) {
        if (!notification || notification.internal === true || unseen[notification.id] !== true) return
        const marks = Object.assign({}, unseen)
        delete marks[notification.id]
        unseen = marks
    }

    // Counted as unread unless the centre is open, where it is seen as it comes.
    function markUnseen(notification) {
        if (!notification || PanelService.isOpen("notifications")) return
        if (unseen[notification.id] === true) return
        const marks = Object.assign({}, unseen)
        marks[notification.id] = true
        unseen = marks
    }

    // A notification came (or was replaced): a popup when it may be one, else held back in
    // the history. One still up that its sender changed shows the new words where it is.
    function arrived(notification) {
        const critical = isCritical(notification)
        const show = Logic.shouldPopup({ suppressed: suppressed, dndMode: dndMode }, critical)
        const next = Logic.requeue(popups, notification, show && Logic.popsUnderLock(sessionLocked, critical),
                                   maxPopups, item => isCritical(item))
        if (next !== popups) popups = next
    }

    // A sender replaced one of its notifications (replaces_id): Quickshell changes the object
    // and announces nothing, so it is stamped "now", unread again and pops up again as the
    // newest when it may. Asked for the summary and the body; the second asking finds it done.
    // A job's progress (Logic.isProgress) is the same news again: it changes where it stands,
    // on its popup while that is up, and neither comes back nor counts as unread again.
    function replaced(notification) {
        if (!notification) return
        now = Date.now()
        const stamps = Object.assign({}, arrivals)
        stamps[notification.id] = now
        arrivals = stamps
        if (Logic.isProgress(notification)) return
        if (notification.transient !== true) markUnseen(notification)
        arrived(notification)
    }

    function isCritical(notification) {
        return notification && notification.urgency === NotificationUrgency.Critical
    }

    // ---- the shell's own notices -----------------------------------------------
    //
    // A popup of the shell's own beside the notifications: no server, no history, no unread
    // mark. `options`: summary, body, icon (a theme name), appName ("Notifications" when left
    // out), urgent, actionText with run, force (through every Do Not Disturb). IPC
    // `notifications notice` is one. Returns the notice, or null when it may not pop up now.
    function postNotice(options) {
        const it = options || {}
        if (it.force !== true && !Logic.shouldPopup({ suppressed: suppressed, dndMode: dndMode }, it.urgent === true)) return null
        if (!Logic.popsUnderLock(sessionLocked, it.urgent === true)) return null
        const notice = noticeComponent.createObject(root, {
            summary: String(it.summary || ""),
            body: String(it.body || ""),
            appIcon: String(it.icon || ""),
            appName: String(it.appName || "Notifications"),
            urgency: it.urgent === true ? NotificationUrgency.Critical : NotificationUrgency.Low
        })
        if (!notice) return null
        if (it.actionText && typeof it.run === "function") {
            const run = it.run
            const make = identifier => noticeActionComponent.createObject(notice, { identifier: identifier, text: String(it.actionText), run: run })
            notice.actions = [make("default"), make("show")]
        }
        notices = notices.concat([notice])
        popups = Logic.withPopup(popups, notice, maxPopups, item => isCritical(item))
        return notice
    }
    // The notices in the queue. One that leaves it (closed, run out, pushed out) goes with
    // its queue entry, the object a moment later.
    property var notices: []
    onPopupsChanged: {
        // Not from inside the change: expiring changes the history, which changes the queue.
        if (server) Qt.callLater(expireTransients)
        if (!notices.length) return
        const gone = notices.filter(item => popups.indexOf(item) < 0)
        if (!gone.length) return
        notices = notices.filter(item => popups.indexOf(item) >= 0)
        for (const item of gone) item.retire()
    }
    Component {
        id: noticeComponent
        QtObject {
            id: notice
            // What a card, the notch and the queue read of a notification; no `id` (QML's
            // own word), which only the history's are asked.
            readonly property bool internal: true
            property string appName: "Notifications"
            property string appIcon: ""
            property string summary: ""
            property string body: ""
            readonly property string image: ""
            readonly property string desktopEntry: ""
            property int urgency: NotificationUrgency.Low
            readonly property int expireTimeout: -1
            readonly property var hints: ({})
            property var actions: []
            readonly property bool hasInlineReply: false
            readonly property string inlineReplyPlaceholder: ""
            function dismiss() { root.hidePopup(notice) }
            function expire() { root.hidePopup(notice) }
            property bool retired: false
            function retire() {
                if (retired) return
                retired = true
                notice.destroy(1000)
            }
        }
    }
    Component {
        id: noticeActionComponent
        QtObject {
            property string identifier: ""
            property string text: ""
            property var run: null
            function invoke() { if (typeof run === "function") run() }
        }
    }

    function scheduleExpiry() {
        if (dndTimed && dndUntil > Date.now()) {
            expiry.interval = Math.min(2147483000, Math.max(1000, dndUntil - Date.now() + 500))
            expiry.restart()
        } else {
            expiry.stop()
        }
    }

    // Which boot wrote this: a shell restart must not clear a manual Do Not Disturb, but a
    // reboot should.
    readonly property string bootId: bootFile.text().trim()

    // A change before the file has been read (Do Not Disturb over IPC at startup) is held and
    // applied over what the file says.
    property bool stateLoaded: false
    property var earlyState: null
    function saveState() {
        if (!stateLoaded) {
            earlyState = { mode: dndMode, until: dndUntil }
            return
        }
        stateFile.setText(JSON.stringify({ dnd: { mode: dndMode, until: dndUntil, boot: bootId } }, null, 2) + "\n")
    }

    function loadState() {
        let migratedNow = false
        try {
            const parsed = JSON.parse(stateFile.text() || "{}")
            const dnd = parsed.dnd || {}
            // A reboot turns a manual Do Not Disturb off: "until turned off" is a promise
            // about this session. The hour is a promise about the clock and stays. One that
            // names an owner is released (Logic.dndAtBoot) and written back off.
            const restored = Logic.dndAtBoot(dnd.mode, dnd.by, dnd.boot, bootId)
            dndMode = restored
            dndUntil = Number(dnd.until) || 0
            if (String(dnd.by || "").length && restored === "off") migratedNow = true
        } catch (error) {
            dndMode = "off"
        }
        stateLoaded = true
        if (earlyState) {
            dndMode = earlyState.mode
            dndUntil = earlyState.until
            earlyState = null
            migratedNow = true
        }
        // Not from inside the load that is finishing.
        if (migratedNow) Qt.callLater(saveState)
        now = Date.now()
        scheduleExpiry()
    }

    // The clock read again: at the expiry, with the shared minute while a timed mode is on
    // (WallClock), and at once when the wall clock jumped. The expiry alone runs on the
    // monotonic clock, which stops in suspend (Logic.dndAfter).
    function checkDnd() {
        now = Date.now()
        const next = Logic.dndAfter(dndMode, dndUntil, now)
        if (next !== dndMode) {
            dndMode = next
            saveState()
        }
        scheduleExpiry()
    }
    Timer {
        id: expiry
        onTriggered: root.checkDnd()
    }
    Connections {
        target: WallClock
        enabled: root.dndTimed
        function onMinuteChanged() { root.checkDnd() }
        function onJumped() { root.checkDnd() }
    }

    // ---- for `notifications get` --------------------------------------------------
    // Counts and flags only, like the rest of that answer.
    function report() {
        return {
            quietReason: quietReason,
            popupScreen: popupScreenName,
            notices: popups.filter(item => item && item.internal === true).length
        }
    }

    // The kernel's boot marker, read once and blocking: 37 bytes, needed in the same turn
    // `loadState` reads the stored state.
    FileView {
        id: bootFile
        path: "/proc/sys/kernel/random/boot_id"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: stateFile
        path: Paths.stateDir + "/state.json"
        atomicWrites: true
        printErrors: false
        onLoaded: root.loadState()
        onLoadFailed: root.loadState()
    }

    Connections {
        target: root.server ? root.server.trackedNotifications : null
        // Read the model, not the `history` binding: when this handler runs first the binding
        // still holds the previous snapshot, which would drop every fresh popup.
        function onValuesChanged() {
            const next = Logic.livePopups(root.popups, root.server ? root.server.trackedNotifications.values : [])
            // Most arrivals take nothing out of the queue: the same queue is left alone.
            if (!Logic.sameSequence(root.popups, next)) root.popups = next
        }
    }

    LazyLoader {
        id: serverLoader
        active: root.serverWanted

        NotificationServer {
            bodySupported: true
            bodyMarkupSupported: false
            imageSupported: true
            actionsSupported: true
            persistenceSupported: true
            // KDE Connect's text messages take an answer on the card itself
            // (NotificationCard's reply field).
            inlineReplySupported: true
            keepOnReload: true

            onNotification: notification => {
                root.now = Date.now()
                // Stamped before it is tracked: tracking puts it in the history, and the
                // centre's card reads the stamp as it is made.
                const stamps = Object.assign({}, root.arrivals)
                stamps[notification.id] = root.now
                root.arrivals = stamps
                notification.tracked = true
                // After this arrival has been queued or not, and not from inside the server's
                // own signal.
                Qt.callLater(root.trimHistory)
                // A transient one is not news to come back to (expireTransients).
                if (notification.transient !== true) root.markUnseen(notification)
                root.arrived(notification)
            }
        }
    }

    // One watcher per notification in the history, for a sender replacing it in place
    // (`replaced`).
    Variants {
        model: root.history
        Connections {
            required property var modelData
            target: modelData
            function onSummaryChanged() { root.replaced(modelData) }
            function onBodyChanged() { root.replaced(modelData) }
        }
    }
}
