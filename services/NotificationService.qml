pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Services.Pipewire
import QtQuick
import "notifications/NotificationLogic.js" as Logic
import "notifications/QuietLogic.js" as Quiet
import "lock/LockLogic.js" as LockLogic

// Session notification server, popup queue and Do Not Disturb. DND modes:
// off, 1h, tomorrow (next morning), manual. The mode survives reloads.
Singleton {
    id: root
    // Nested test sessions share the host's session bus: a nested shell that
    // owns org.freedesktop.Notifications steals the name from the real shell
    // whenever that one restarts. Nested shells only run the server with
    // BUCHHWIN_NESTED_NOTIFICATIONS=1.
    // The lock screen's process (lock.qml) never runs one: a second server
    // waits in the bus queue there and takes the name - and the notifications
    // with it, into a process that shows none - whenever the shell restarts
    // while the screen is locked (LockLogic.lockProcess).
    readonly property bool serverWanted: !LockLogic.lockProcess(Quickshell)
        && (Quickshell.env("BUCHHWIN_NESTED") !== "1" || Quickshell.env("BUCHHWIN_NESTED_NOTIFICATIONS") === "1")
    readonly property var server: serverLoader.item
    readonly property int maxPopups: 3
    // How many notifications the history keeps. Every one is tracked, image
    // and all, until it is dismissed, and nothing else ever let one go: a
    // session that was never cleared held every notification since login.
    readonly property int maxHistory: 100
    // And how many of them may hold a picture of their own (image data the
    // sender sent along, Logic.carriesPixels): a hundred 256 px ones were
    // 27 MB that the heap kept after they had gone. Older ones beyond this
    // expire like the ones beyond `maxHistory`.
    readonly property int maxImages: 20
    readonly property var history: server ? server.trackedNotifications.values : []
    property var popups: []
    // The notifications that came while the centre was closed, by id
    // (id -> true), and the count of them still in the history. Opening the
    // centre clears the marks.
    property var unseen: ({})
    readonly property int unread: Logic.unreadCount(history, unseen)
    // When each notification came, by id (ms since the epoch), for the
    // centre's cards. One carried over a shell restart has none.
    property var arrivals: ({})
    function arrivalOf(notification) {
        const stamp = notification ? arrivals[notification.id] : undefined
        return stamp > 0 ? stamp : 0
    }
    // True while Clear all lets the history go, one dismissal after another:
    // the centre empties its list once instead of reworking it for each.
    property bool clearing: false
    property string dndMode: "off"
    property real dndUntil: 0
    property real now: Date.now()
    readonly property bool dndActive: Logic.dndActive(dndMode, dndUntil, now)
    readonly property bool dndTimed: Logic.TIMED_DND.indexOf(dndMode) >= 0

    // ---- keeping quiet by itself ---------------------------------------------
    //
    // The popups are this process's: the session's, and a nested shell's own
    // notices (IPC `notifications notice`). The lock screen's process shows
    // none and asks nothing for them.
    readonly property bool popupsHere: !LockLogic.lockProcess(Quickshell)
    // Under the session lock nobody sees a popup, and each one that came
    // used to be built, mapped and animated behind it - a chat left open
    // overnight, a playlist's track notices. While locked a notification
    // goes to the history and counts as unread, as before; only its popup is not queued (Logic.popsUnderLock: an urgent
    // one is, and waits unseen for the unlock, as it would wait on screen).
    // The popups up when the lock comes go with it, an urgent one excepted,
    // so the unlock brings back no burst of stale ones; the stack and the
    // notch show nothing until then. The shell's own notices likewise.
    readonly property bool sessionLocked: LockStateService.locked
    onSessionLockedChanged: {
        if (!sessionLocked) return
        const kept = Logic.underLock(popups, item => isCritical(item))
        if (!Logic.sameSequence(kept, popups)) popups = kept
    }
    // While the screen is shared (Settings > Notifications, on by default): an
    // Outlook preview or a chat popup landed on the shared screen in front of
    // everyone in the call. What a share is, and why not Hyprland's
    // screencast event, is QuietLogic's. Read from PipeWire's node list only
    // while the setting is on, and never in the lock screen's process.
    readonly property bool sharingWatched: popupsHere && SettingsService.value("notifications.suppressSharing") === true
    // A screen that mirrors another (the display switcher's Duplicate, a
    // projector) shows the room what is on it, as a share does.
    readonly property int screenShares: sharingWatched ? Quiet.shareCount(Pipewire.nodes.values) + (DisplayService.mirroring ? 1 : 0) : 0
    // A popup that gets through a share anyway (an urgent one) says what it
    // is and from whom, never what it says.
    readonly property bool concealed: screenShares > 0
    // With more than one screen, a fullscreen window on the focused one sends
    // the popups to another screen that has none, instead of holding them
    // back (a Citrix desktop on the big screen, the portrait screen free). ""
    // is the focused screen, as always. Worked out only while the focused
    // window is fullscreen, and never in the lock screen's process.
    readonly property string popupScreenName: popupsHere && HyprlandService.fullscreenActive && Quickshell.screens.length > 1 ? elsewhereScreen() : ""
    function elsewhereScreen() {
        const focused = PanelService.focusedScreen()
        const name = focused ? focused.name : ""
        return Quiet.popupScreen(name, Quickshell.screens.map(screen => ({
            name: screen.name, fullscreen: screen.name === name || HyprlandService.fullscreenOn(screen) })), true)
    }
    // Why the popups keep quiet by themselves: "sharing", "game",
    // "fullscreen" or "" (Quiet.reason). Citrix's fullscreen desktop (Wfica)
    // holds nothing back: a remote desktop is a workplace.
    readonly property string quietReason: Quiet.reason({
        suppressSharing: sharingWatched, shares: screenShares,
        suppressGames: SettingsService.value("notifications.suppressGames") === true,
        gameActive: HyprlandService.gameActive,
        suppressFullscreen: SettingsService.value("notifications.suppressFullscreen") === true,
        fullscreenActive: HyprlandService.fullscreenActive,
        appId: HyprlandService.activeAppId,
        exceptions: "Wfica",
        elsewhere: popupScreenName.length > 0
    })
    readonly property bool autoSuppressed: quietReason.length > 0
    readonly property bool suppressed: dndActive || autoSuppressed

    // "Until 06:00 (tomorrow)" and the rest (Logic.dndLabel), the time as the
    // clock shows it.
    readonly property string dndLabel: Logic.dndLabel(dndMode, dndUntil, now, SettingsService.twelveHourClock)

    function setDnd(mode) {
        const current = Date.now()
        let until = 0
        if (mode === "1h") until = current + 3600000
        // Six in the morning: a setting without a row until round 23, never changed.
        else if (mode === "tomorrow") until = Logic.tomorrowEnd(current, 6)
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

    // The oldest beyond `maxHistory` expire: they leave the history, and the
    // sender hears that they closed (a `notify-send --wait` or `--action`
    // still waiting on one returns). Expired, not dismissed - nobody closed
    // them. So do the older ones beyond the newest `maxImages` that hold a
    // picture of their own. A popup on screen is left alone; it goes with a
    // later arrival.
    function trimHistory() {
        if (!server) return
        const values = server.trackedNotifications.values
        const old = Logic.overflow(values, maxHistory, popups, maxImages)
        for (const notification of old) notification.expire()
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

    // The centre opened: everything in it is seen, however it was opened.
    function markRead() {
        unseen = ({})
    }

    // Counted as unread unless the centre is open, where it is seen as it
    // comes.
    function markUnseen(notification) {
        if (!notification || PanelService.isOpen("notifications")) return
        if (unseen[notification.id] === true) return
        const marks = Object.assign({}, unseen)
        marks[notification.id] = true
        unseen = marks
    }

    // A notification came (or came again, replaced): a popup when it may be
    // one, else held back in the history. One still up that its sender
    // changed shows the new words where it is.
    function arrived(notification) {
        const critical = isCritical(notification)
        const show = Logic.shouldPopup({ suppressed: suppressed, dndMode: dndMode }, critical)
        const next = Logic.requeue(popups, notification, show && Logic.popsUnderLock(sessionLocked, critical), maxPopups)
        if (next !== popups) popups = next
    }

    // A sender replaced one of its notifications (replaces_id): Quickshell
    // changes the object it has and announces nothing new, so it was not
    // queued again once its popup had gone, nor counted. Now it came "now",
    // is unread again, and pops up again as the newest when it may pop up at
    // all (its card, still up, shows the new words by itself and stays where
    // it is). Asked for the summary and for the body; the second asking
    // finds it done.
    function replaced(notification) {
        if (!notification) return
        now = Date.now()
        const stamps = Object.assign({}, arrivals)
        stamps[notification.id] = now
        arrivals = stamps
        markUnseen(notification)
        arrived(notification)
    }

    function isCritical(notification) {
        return notification && notification.urgency === NotificationUrgency.Critical
    }

    // ---- the shell's own notices -----------------------------------------------
    //
    // A popup of the shell's own beside the notifications: no server, no
    // history, no unread mark; it goes when it is closed or runs out, like a
    // popup does. `options`: summary, body, icon (a theme name), appName
    // (what the card's head says; "Notifications" when left out), urgent,
    // actionText with run (the button and the click), force (through every
    // Do Not Disturb). IPC `notifications notice` is one. Returns the notice,
    // or null when it may not pop up now.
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
        popups = Logic.withPopup(popups, notice, maxPopups)
        return notice
    }
    // The notices in the queue. One that leaves it - closed, run out, pushed
    // out by newer popups - has nowhere else to be: its card goes with the
    // queue entry, and the object a moment later.
    property var notices: []
    onPopupsChanged: {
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
            // What a card, the notch and the queue read of a notification;
            // no `id` (QML's own word), which only the history's are asked.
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

    // Which boot wrote this. A shell restart must not clear a manual Do Not
    // Disturb - reloading the shell is not answering the question - but a
    // reboot should, and the two are otherwise indistinguishable from in here.
    readonly property string bootId: bootFile.text().trim()

    // A change that comes before the file has been read (Do Not Disturb over
    // IPC at startup) is held and applied over what the file says.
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
            // **A reboot turns a manual Do Not Disturb off.** "Until turned
            // off" is a promise about this session, and starting the machine
            // again is as clear an answer as reaching for the switch would be;
            // it was reported as Do Not Disturb having switched itself back on
            // after a restart. A *timed* one is a promise about the clock
            // instead - "until six tomorrow" means six tomorrow whether or not
            // the machine slept in between - so those two are left alone.
            // One that names an owner is released (Logic.dndAtBoot) and
            // written back off.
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
        // Not from inside the load that is finishing (pitfall 3).
        if (migratedNow) Qt.callLater(saveState)
        now = Date.now()
        scheduleExpiry()
    }

    // The clock read again: at the expiry, and with the shared minute while a
    // timed mode is on (WallClock; round 23, instead of a minute timer of its
    // own) and at once when the wall clock jumped, as IdleService's stay-awake
    // hold does. The expiry alone runs on the monotonic clock, which stops in
    // suspend, so a night slept through ended Do Not Disturb hours late
    // (Logic.dndAfter). A minute after waking is the most it can be off now,
    // and swayidle's resume makes it none. The minute also moves the label's
    // "(tomorrow)" on at midnight, as the timer did.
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
            screenShares: screenShares,
            concealed: concealed,
            quietReason: quietReason,
            popupScreen: popupScreenName,
            notices: popups.filter(item => item && item.internal === true).length
        }
    }

    // The kernel's own boot marker, read once and blocking: it is 37 bytes and
    // `loadState` needs it in the same turn it reads the stored state.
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
        // Read the model, not the `history` binding: both listen to the same
        // signal, and when this handler runs first the binding still holds the
        // previous snapshot. Filtering against that dropped every fresh popup
        // the moment it was added.
        function onValuesChanged() {
            const next = Logic.livePopups(root.popups, root.server ? root.server.trackedNotifications.values : [])
            // The list changes for every arrival too, and most arrivals take
            // nothing out of the queue: the same queue is left alone.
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
            // (NotificationCard's reply field) instead of a dialog of its own.
            inlineReplySupported: true
            keepOnReload: true

            onNotification: notification => {
                root.now = Date.now()
                // Stamped before it is tracked: tracking puts it in the
                // history, and the centre's card for it reads the stamp as
                // it is made.
                const stamps = Object.assign({}, root.arrivals)
                stamps[notification.id] = root.now
                root.arrivals = stamps
                notification.tracked = true
                // After this arrival has been queued as a popup or not, and
                // not from inside the server's own signal.
                Qt.callLater(root.trimHistory)
                root.markUnseen(notification)
                root.arrived(notification)
            }
        }
    }

    // One watcher per notification in the history, for a sender replacing it
    // in place (`replaced`). Variants keeps the watchers of the ones that stay
    // and makes one for each that comes.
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
