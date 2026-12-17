.pragma library
.import "../appearance/TimeFormat.js" as TimeFormat

// The key `group` gathers an app's notifications under: its name. Unit
// tested.
function appKey(notification) {
    const name = String((notification && notification.appName) || "").trim()
    return name.length ? name.toLowerCase() : "__system"
}

// An app icon as Qt can load it. The specification lets a sender name it as
// a file:// URI or as a theme icon, and senders pass absolute paths too:
// Quickshell's `iconPath` (the caller's lookup) answers nothing for a URI,
// so a file:// icon showed the bell on the card and no icon at all over its
// group, where only the absolute path had been handled. A URI is taken as it
// came, a path becomes one, and anything else is a name for the theme -
// except an http(s) url, which the shell never fetches (pitfall 28). The
// card, the notch and the centre's group headers all come through here.
// Unit tested.
function iconSource(icon, iconPath) {
    const name = String(icon || "")
    if (!name.length || /^https?:\/\//i.test(name)) return ""
    if (/^file:\/\//i.test(name)) return name
    // Encoded, as WallpaperLogic.folderUrl does: a "#" or "?" in a path
    // would end the file name in a url.
    if (name.charAt(0) === "/") return "file://" + name.split("/").map(encodeURIComponent).join("/")
    return String(iconPath(name) || "")
}

// The picture a notification shows: its own image, else its app icon. An
// image given as an http(s) url is skipped for the icon: Qt's HTTP/2 client
// is where the shell's crashes and the "HEADERS on invalid stream" noise
// came from (pitfall 28), and a notification has no business making the
// shell fetch from the network. Unit tested.
function picture(notification, iconPath) {
    const it = notification || {}
    const image = String(it.image || "")
    if (image && !/^https?:\/\//i.test(image)) return image
    return iconSource(it.appIcon, iconPath)
}

// Whether a notification matches a query: app name, summary or body. Unit
// tested.
function matches(notification, query) {
    const text = String(query || "").trim().toLowerCase()
    if (!text) return true
    const haystack = [(notification && notification.appName) || "",
                      (notification && notification.summary) || "",
                      (notification && notification.body) || ""].join(" ").toLowerCase()
    return haystack.indexOf(text) >= 0
}

// The history filtered by a query, in arrival order. Unit tested.
function search(history, query) {
    return (history || []).filter(notification => matches(notification, query))
}

// Groups notifications by app for the notification center. Input is the
// history in arrival order; groups come newest first, each with its
// notifications newest first. Unit tested.
function group(history) {
    const groups = []
    const byKey = {}
    const list = (history || []).slice().reverse()
    for (const notification of list) {
        if (!notification) continue
        const key = appKey(notification)
        if (!byKey[key]) {
            const name = String(notification.appName || "").trim()
            byKey[key] = { key: key, name: name.length ? name : "System", icon: String(notification.appIcon || ""), items: [] }
            groups.push(byKey[key])
        }
        byKey[key].items.push(notification)
        if (!byKey[key].icon.length && notification.appIcon) byKey[key].icon = String(notification.appIcon)
    }
    return groups
}

// The groups by key, for a list keyed by the keys themselves: the centre's
// list hands its Repeater the key strings, which a ScriptModel compares by
// value and so keeps every group that is still there (pitfall 76), and each
// group looks its entry up here. On the groups themselves - new objects on
// every change - every group and card was built again for each notification
// that came or went; Clear all of a hundred blocked for over three seconds.
// Unit tested.
function groupIndex(groups) {
    const index = {}
    for (const entry of groups || []) if (entry && entry.key !== undefined) index[entry.key] = entry
    return index
}

// Notifications shown for a group: all when expanded, otherwise the newest
// two (a group of three shows all three instead of "1 more").
function visibleItems(groupEntry, expanded) {
    const items = (groupEntry && groupEntry.items) || []
    return expanded || items.length <= 3 ? items : items.slice(0, 2)
}

// Whether a notification becomes a popup. `state` carries the suppression
// flags; `critical` marks an urgent notification. Critical notifications
// still pop up while Do Not Disturb runs on a timer or the popups keep quiet
// by themselves; only the manual one silences everything. Unit tested.
function shouldPopup(state, critical) {
    if (!state) return true
    if (!state.suppressed) return true
    return !!critical && state.dndMode !== "manual"
}

// The popup queue after a new notification arrived: newest last, at most
// `maxPopups` entries. Unit tested.
function withPopup(popups, notification, maxPopups) {
    const next = (popups || []).concat([notification])
    const limit = Math.max(1, maxPopups || 1)
    return next.slice(Math.max(0, next.length - limit))
}

// The queue after a sender replaced a notification in place (replaces_id;
// Quickshell updates the object it has and announces nothing new): one still
// on screen stays where it is - its card shows the new words by itself - and
// one whose popup has gone comes back as the newest when `show` says it may
// pop up at all. The same queue when nothing changes, so it is not assigned
// again. Unit tested.
function requeue(popups, notification, show, maxPopups) {
    const list = popups || []
    if (!notification || list.indexOf(notification) >= 0 || !show) return list
    return withPopup(list, notification, maxPopups)
}

// Under the session lock (NotificationService.sessionLocked) only an urgent
// notification is queued as a popup: it would have stayed on screen until
// closed, so it waits for the unlock instead; every other one would have
// timed out behind the lock and is in the history. Unit tested.
function popsUnderLock(locked, critical) {
    return locked !== true || critical === true
}

// The popup queue as the lock comes: the urgent ones stay (popsUnderLock),
// the rest go - they would run out unseen and came back as a burst of stale
// cards at the unlock. The same queue when nothing goes. Unit tested.
function underLock(popups, isCritical) {
    const list = popups || []
    const kept = list.filter(item => item && typeof isCritical === "function" && isCritical(item) === true)
    return kept.length === list.length ? list : kept
}

// Whether a notification holds its picture itself: image data the sender
// sent along, which Quickshell keeps for as long as the notification is
// tracked and serves as image://qsimage/... An image path or an app icon is
// a file somewhere else and costs nothing while no card shows it. Unit tested.
function carriesPixels(notification) {
    return /^image:\/\/qsimage\//.test(String((notification && notification.image) || ""))
}

// The notifications to let go once the history holds more than `limit`: the
// ones older than the newest `limit`, but never one in `keep` (the popups on
// screen). A popup that is still up keeps its place and the history stays
// that much over until a later arrival finds it gone; nothing of the newest
// `limit` is taken in its stead. `history` is in arrival order, as the server
// keeps it.
//
// `imageLimit`, when given, is a second cap for the ones that carry their
// pixels (`carriesPixels`): the cap by count let a hundred of them stay,
// and a hundred 256 px pictures held 27 MB that the heap kept after they
// had gone. Beyond the newest `imageLimit` of them the older ones go too,
// popups again excepted. Unit tested.
function overflow(history, limit, keep, imageLimit) {
    const list = history || []
    const kept = keep || []
    const over = Math.max(0, list.length - Math.max(0, limit))
    const pictures = imageLimit === undefined || imageLimit === null ? -1 : Math.max(0, imageLimit)
    let seen = 0
    const heavy = []
    if (pictures >= 0) {
        for (let index = list.length - 1; index >= 0; --index) {
            if (!carriesPixels(list[index])) continue
            seen += 1
            if (seen > pictures) heavy.push(list[index])
        }
    }
    if (over <= 0 && !heavy.length) return []
    return list.filter((notification, index) => (index < over || heavy.indexOf(notification) >= 0)
                                                && kept.indexOf(notification) < 0)
}

// Popups that are still in the server's list. Dismissed notifications leave
// the history and must leave the queue with it. The shell's own notices
// (`internal`: what came while it was quiet) are in no server's list and go
// when they are closed. Unit tested.
function livePopups(popups, live) {
    const values = live || []
    return (popups || []).filter(item => (item && item.internal === true) || values.indexOf(item) >= 0)
}

// Whether two queues hold the same notifications in the same order. By
// identity, which is how `livePopups` and `hidePopup` find a notification too:
// the server hands out one object per notification and keeps it for its whole
// life. A queue that has not changed is not assigned again, so nothing that
// hangs off it has to be worked out again. Unit tested.
function sameSequence(a, b) {
    const left = a || []
    const right = b || []
    if (left.length !== right.length) return false
    for (let index = 0; index < left.length; ++index)
        if (left[index] !== right[index]) return false
    return true
}

// How many notifications are unread: the ones still in the history that
// `unseen` (id -> true) names. Counted from the history rather than per
// arrival, so one closed by its ×, by its action or by its sender leaves the
// count with it - the bell said 1 over an empty history until the centre was
// opened. Unit tested.
function unreadCount(history, unseen) {
    const marks = unseen || {}
    let count = 0
    for (const notification of history || [])
        if (notification && marks[notification.id] === true) count += 1
    return count
}

// `table` (id -> anything) cut down to the notifications still in the
// history, so a table kept per notification does not grow with every one the
// session ever saw. The same table when nothing goes. Unit tested.
function forHistory(table, history) {
    const source = table || {}
    const next = {}
    let dropped = false
    const live = {}
    for (const notification of history || []) if (notification) live[notification.id] = true
    for (const key in source) {
        if (live[key] === true) next[key] = source[key]
        else dropped = true
    }
    return dropped ? next : source
}

// When a notification came, as a card in the centre says it: "now", "5 min",
// the time today ("14:05" or "2:05 PM"), "Yesterday", else "3 days". `at` and
// `now` are ms since the epoch; nothing for an unknown `at` (one carried
// over a shell restart, which keeps the notification but not when it came).
// Unit tested.
function ageLabel(at, now, twelve) {
    const then = Number(at)
    const current = Number(now)
    if (!(then > 0) || !(current > 0)) return ""
    const minutes = Math.floor(Math.max(0, current - then) / 60000)
    if (minutes < 1) return "now"
    if (minutes < 60) return minutes + " min"
    const arrived = new Date(then)
    const today = new Date(current)
    const days = Math.round((new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime()
                             - new Date(arrived.getFullYear(), arrived.getMonth(), arrived.getDate()).getTime()) / 86400000)
    if (days <= 0) return TimeFormat.time(arrived, twelve === true, ":")
    if (days === 1) return "Yesterday"
    return days + " days"
}

// Do Not Disturb at `now` (ms since the epoch): "manual" until it is switched
// off, "1h" and "tomorrow" until `until`. Unit tested.
var TIMED_DND = ["1h", "tomorrow"]

function dndActive(mode, until, now) {
    if (mode === "manual") return true
    return TIMED_DND.indexOf(mode) >= 0 && Number(until) > Number(now)
}

// The mode to keep at `now`: a timed one that has run out is "off". The
// service asks at its expiry *and* once a minute while a timed mode is on,
// because the expiry is a Qt timer on the monotonic clock, which stands still
// in suspend: "until 07:00" slept through from 23:00 to 07:30 fired at about
// 15:30, and the indicator, the tile and the clock showed Do Not Disturb all
// morning. Unit tested.
function dndAfter(mode, until, now) {
    return TIMED_DND.indexOf(mode) >= 0 && !dndActive(mode, until, now) ? "off" : mode
}

// Where "until tomorrow morning" ends, set at `now`: the next time the clock
// reads `hour` o'clock - this morning while it is still before that hour,
// else tomorrow's. It always took the day after, so set at 00:30 it ran to
// the morning after next: 29.5 hours of Do Not Disturb for a night. `hour`
// is NotificationService's 6 (6 when it is no number). Unit tested.
function tomorrowEnd(now, hour) {
    const current = new Date(Number(now))
    const wanted = Number(hour)
    const at = Number.isFinite(wanted) ? Math.max(0, Math.min(23, Math.floor(wanted))) : 6
    const today = new Date(current.getFullYear(), current.getMonth(), current.getDate(), at, 0, 0)
    if (today.getTime() > current.getTime()) return today.getTime()
    return new Date(current.getFullYear(), current.getMonth(), current.getDate() + 1, at, 0, 0).getTime()
}

// What Do Not Disturb says it does, for the tiles, the bell and Settings:
// "Off", "Until turned off", or "Until 06:00" with " (tomorrow)" when "until
// tomorrow" ends on another day than `now`'s. The time as the clock shows it
// (`twelve`, TimeFormat). Unit tested.
function dndLabel(mode, until, now, twelve) {
    if (!dndActive(mode, until, now)) return "Off"
    if (mode === "manual") return "Until turned off"
    const end = new Date(Number(until))
    const current = new Date(Number(now))
    const later = end.getFullYear() !== current.getFullYear() || end.getMonth() !== current.getMonth()
        || end.getDate() !== current.getDate()
    return "Until " + TimeFormat.time(end, twelve === true, ":") + (mode === "tomorrow" && later ? " (tomorrow)" : "")
}

// The Do Not Disturb mode as read back from state.json, written in boot
// `storedBoot` and read in `bootId`. A reboot ends a manual one - "until
// turned off" is a promise about this session - and a timed one keeps its
// clock time. One that names an owner (`by`) is released: off, since nothing
// that would turn it off again is left. Unit tested.
function dndAtBoot(mode, by, storedBoot, bootId) {
    const known = ["off", "1h", "tomorrow", "manual"].indexOf(mode) >= 0 ? mode : "off"
    if (known !== "off" && typeof by === "string" && by.length) return "off"
    if (known === "manual" && String(storedBoot || "") !== String(bootId || "")) return "off"
    return known
}
