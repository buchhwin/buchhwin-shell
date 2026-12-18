.pragma library
.import "../appearance/TimeFormat.js" as TimeFormat

// The key `group` gathers an app's notifications under: its name. Unit
// tested.
function appKey(notification) {
    const name = String((notification && notification.appName) || "").trim()
    return name.length ? name.toLowerCase() : "__system"
}

// An app icon as Qt can load it. Senders name it as a file:// URI, an absolute path or a theme icon:
// a URI is taken as it came, a path becomes one, anything else is a theme name - except an http(s) url,
// which the shell never fetches (Qt's HTTP/2 client crashed the shell). Card, notch and the centre's
// group headers all come through here. Unit tested.
function iconSource(icon, iconPath) {
    const name = String(icon || "")
    if (!name.length || /^https?:\/\//i.test(name)) return ""
    if (/^file:\/\//i.test(name)) return name
    // Encoded, as WallpaperLogic.folderUrl does: a "#" or "?" in a path
    // would end the file name in a url.
    if (name.charAt(0) === "/") return "file://" + name.split("/").map(encodeURIComponent).join("/")
    return String(iconPath(name) || "")
}

// The picture a notification shows: its own image, else its app icon. An http(s) image is skipped
// (the shell never fetches from the network). `failed`, a source that did not load (a sender's
// temporary file already deleted), gives way to the app icon too. Unit tested.
function picture(notification, iconPath, failed) {
    const it = notification || {}
    const image = String(it.image || "")
    if (image && !/^https?:\/\//i.test(image) && image !== String(failed || "")) return image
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

// The history filtered by a query, in arrival order, less those in `without` (the ones on their
// way out). Unit tested.
function search(history, query, without) {
    const leaving = without || []
    return (history || []).filter(notification => matches(notification, query)
                                                  && (!leaving.length || leaving.indexOf(notification) < 0))
}

// The name a notification's sender goes by, in the centre's group header and on the card alike:
// its app name, "System" for one without. Unit tested.
function appLabel(notification) {
    const name = String((notification && notification.appName) || "").trim()
    return name.length ? name : "System"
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
            byKey[key] = { key: key, name: appLabel(notification), icon: String(notification.appIcon || ""), items: [] }
            groups.push(byKey[key])
        }
        byKey[key].items.push(notification)
        if (!byKey[key].icon.length && notification.appIcon) byKey[key].icon = String(notification.appIcon)
    }
    return groups
}

// The groups by key, for a list keyed by the keys themselves: a ScriptModel compares strings by
// value and so keeps every group still there, and each looks its entry up here. Keyed on the group
// objects (new on every change), every card was rebuilt per notification. Unit tested.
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

// Whether a notification becomes a popup. `state` carries the suppression flags; `critical` marks an
// urgent one, which still pops up while Do Not Disturb runs on a timer or popups keep quiet by
// themselves; only the manual one silences everything. Unit tested.
function shouldPopup(state, critical) {
    if (!state) return true
    if (!state.suppressed) return true
    return !!critical && state.dndMode !== "manual"
}

// The popup queue after a new notification arrived: newest last, at most `maxPopups` entries.
// Over the limit the oldest goes, but an urgent one (`isCritical`, which has no timeout) only once
// the queue holds nothing else: three chat messages do not push a "battery critical" off the
// screen. Unit tested.
function withPopup(popups, notification, maxPopups, isCritical) {
    const next = (popups || []).concat([notification])
    const limit = Math.max(1, maxPopups || 1)
    const urgent = item => typeof isCritical === "function" && isCritical(item) === true
    while (next.length > limit) {
        const ordinary = next.findIndex(item => !urgent(item))
        next.splice(ordinary >= 0 ? ordinary : 0, 1)
    }
    return next
}

// The queue after a sender replaced a notification in place (replaces_id; Quickshell announces
// nothing new): one still on screen stays (its card shows the new words), one whose popup has gone comes
// back as the newest when `show` allows. The same queue when nothing changes. Unit tested.
function requeue(popups, notification, show, maxPopups, isCritical) {
    const list = popups || []
    if (!notification || list.indexOf(notification) >= 0 || !show) return list
    return withPopup(list, notification, maxPopups, isCritical)
}

// Whether a notification shows a job's progress (the spec's "value" hint, a percentage): one its
// sender updates in place is the same news again, not a new message. Unit tested.
function isProgress(notification) {
    const hints = notification && notification.hints
    if (!hints || hints.value === undefined || hints.value === null || hints.value === "") return false
    return isFinite(Number(hints.value))
}

// The transient notifications (the spec's hint: not kept) in `history` whose popup has gone or
// never came: they leave the history rather than wait there as unread news. Unit tested.
function spentTransients(history, popups) {
    const queued = popups || []
    return (history || []).filter(item => item && item.transient === true && queued.indexOf(item) < 0)
}

// Under the session lock only an urgent notification is queued as a popup (it waits for the
// unlock); every other one would time out behind the lock. Unit tested.
function popsUnderLock(locked, critical) {
    return locked !== true || critical === true
}

// The popup queue as the lock comes: the urgent ones stay (popsUnderLock), the rest go, or they
// would come back as stale cards at the unlock. The same queue when nothing goes. Unit tested.
function underLock(popups, isCritical) {
    const list = popups || []
    const kept = list.filter(item => item && typeof isCritical === "function" && isCritical(item) === true)
    return kept.length === list.length ? list : kept
}

// Whether a notification holds its picture itself: image data Quickshell keeps while it is tracked
// (image://qsimage/...). An image path or app icon costs nothing while no card shows it. Unit tested.
function carriesPixels(notification) {
    return /^image:\/\/qsimage\//.test(String((notification && notification.image) || ""))
}

// The notifications to let go once the history holds more than `limit`: those older than the newest
// `limit`, but never one in `keep` (popups on screen); nothing newer is taken in its stead. `history` is
// in arrival order. `imageLimit`, when given, caps those that carry their pixels (`carriesPixels`) too,
// as they hold megabytes; popups again excepted. Unit tested.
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

// Popups that are still in the server's list: dismissed notifications leave the queue too. The
// shell's own notices (`internal`) are in no server's list and go when closed. Unit tested.
function livePopups(popups, live) {
    const values = live || []
    return (popups || []).filter(item => (item && item.internal === true) || values.indexOf(item) >= 0)
}

// Whether two queues hold the same notifications in the same order, by identity (the server keeps
// one object per notification). An unchanged queue is not assigned again. Unit tested.
function sameSequence(a, b) {
    const left = a || []
    const right = b || []
    if (left.length !== right.length) return false
    for (let index = 0; index < left.length; ++index)
        if (left[index] !== right[index]) return false
    return true
}

// How many notifications are unread: those still in the history that `unseen` (id -> true) names,
// so one closed by any means leaves the count with it. Unit tested.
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

// When a notification came, as a card says it: "now", "5 min", the time today ("14:05" or
// "2:05 PM"), "Yesterday", else "3 days". `at` and `now` in ms; nothing for an unknown `at` (carried
// over a shell restart). Unit tested.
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
// off, "1h" until `until`. Unit tested.
var TIMED_DND = ["1h"]

function dndActive(mode, until, now) {
    if (mode === "manual") return true
    return TIMED_DND.indexOf(mode) >= 0 && Number(until) > Number(now)
}

// The mode to keep at `now`: a timed one that ran out is "off". The service asks at its expiry *and*
// once a minute while a timed mode is on, as a Qt timer's monotonic clock stands still in suspend.
// Unit tested.
function dndAfter(mode, until, now) {
    return TIMED_DND.indexOf(mode) >= 0 && !dndActive(mode, until, now) ? "off" : mode
}

// What Do Not Disturb says it does, for the tiles, the bell and Settings:
// "Off", "Until turned off" or "Until 14:30", the time as the clock shows it
// (`twelve`, TimeFormat). Unit tested.
function dndLabel(mode, until, now, twelve) {
    if (!dndActive(mode, until, now)) return "Off"
    if (mode === "manual") return "Until turned off"
    return "Until " + TimeFormat.time(new Date(Number(until)), twelve === true, ":")
}

// The Do Not Disturb mode as read back from state.json, written in boot `storedBoot` and read in
// `bootId`. A reboot ends a manual one ("until turned off" means this session); a timed one keeps its
// clock time. One with an owner (`by`) is released, as nothing would turn it off again. "tomorrow"
// reads as on. Unit tested.
function dndAtBoot(mode, by, storedBoot, bootId) {
    const known = mode === "tomorrow" ? "manual" : ["off", "1h", "manual"].indexOf(mode) >= 0 ? mode : "off"
    if (known !== "off" && typeof by === "string" && by.length) return "off"
    if (known === "manual" && String(storedBoot || "") !== String(bootId || "")) return "off"
    return known
}
