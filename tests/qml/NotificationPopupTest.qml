import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/notifications/NotificationLogic.js" as N

ShellRoot {
    Component.onCompleted: {
        const free = { suppressed: false, dndMode: "off" }
        const timed = { suppressed: true, dndMode: "1h" }
        const manual = { suppressed: true, dndMode: "manual" }
        const auto = { suppressed: true, dndMode: "off" }

        T.eq(N.shouldPopup(free, false), true, "nothing suppressed: a normal notification pops up")
        T.eq(N.shouldPopup(free, true), true, "nothing suppressed: a critical notification pops up")
        T.eq(N.shouldPopup(timed, false), false, "timed DND hides a normal notification")
        T.eq(N.shouldPopup(timed, true), true, "timed DND still shows a critical one")
        T.eq(N.shouldPopup(manual, true), false, "manual DND silences even a critical one")
        T.eq(N.shouldPopup(auto, false), false, "fullscreen or game suppression hides a normal one")
        T.eq(N.shouldPopup(auto, true), true, "fullscreen or game suppression lets a critical one through")

        T.eq(N.appKey({ appName: "  Signal " }), "signal", "an app key is the trimmed lower-case name")
        T.eq(N.appKey({}), "__system", "a notification without an app is the system")
        T.eq(N.appKey({ appName: "Brave", hints: { "x-kde-origin-name": "teams.microsoft.com" } }), "brave",
             "a browser's notifications are the browser's, whatever site they name")

        const history = [{ appName: "Signal", summary: "Anna", body: "see you at six" },
                         { appName: "Updates", summary: "12 packages", body: "" }]
        T.eq(N.search(history, "").length, 2, "an empty query keeps everything")
        T.eq(N.search(history, "  ").length, 2, "so does a blank one")
        T.eq(N.search(history, "signal").map(item => item.summary), ["Anna"], "the app name matches")
        T.eq(N.search(history, "PACK").map(item => item.summary), ["12 packages"], "the summary matches, ignoring case")
        T.eq(N.search(history, "at six").map(item => item.summary), ["Anna"], "the body matches")
        T.eq(N.search(history, "nothing").length, 0, "no match is no rows")
        T.eq(N.search(history, "", [history[0]]).map(item => item.summary), ["12 packages"],
             "those on their way out are left out")

        T.eq([N.appLabel({ appName: " Signal " }), N.appLabel({ appName: "" }), N.appLabel(null)],
             ["Signal", "System", "System"], "a sender without a name is System, on the card as in its group")
        T.eq(N.group([{ appName: "" }]).map(entry => entry.name), ["System"], "the group says the same")

        T.eq(N.withPopup([], "a", 3), ["a"], "the first popup enters an empty queue")
        T.eq(N.withPopup(["a", "b"], "c", 3), ["a", "b", "c"], "newest popup goes last")
        T.eq(N.withPopup(["a", "b", "c"], "d", 3), ["b", "c", "d"], "the oldest popup drops out at the limit")
        T.eq(N.withPopup(["a"], "b", 0), ["b"], "a broken limit still keeps the newest")
        const isUrgent = name => name.charAt(0) === "u"
        T.eq(N.withPopup(["u", "b", "c"], "d", 3, isUrgent), ["u", "c", "d"],
             "an urgent popup is not pushed off by ordinary ones: the oldest ordinary one goes")
        T.eq(N.withPopup(["u1", "u2", "u3"], "d", 3, isUrgent), ["u1", "u2", "u3"],
             "three urgent ones up: a new ordinary one waits in the history")
        T.eq(N.withPopup(["u1", "u2", "u3"], "u4", 3, isUrgent), ["u2", "u3", "u4"],
             "only urgent ones: the oldest goes")
        T.eq(N.requeue(["u", "b", "c"], "d", true, 3, isUrgent), ["u", "c", "d"], "a replaced one keeps the urgent popup too")

        // A job's progress, and transient notifications.
        T.eq([N.isProgress({ hints: { value: 40 } }), N.isProgress({ hints: { value: "0" } }),
              N.isProgress({ hints: {} }), N.isProgress({ hints: { value: "" } }), N.isProgress({})],
             [true, true, false, false, false], "a value hint is progress, none is not")
        const copied = { id: 1, transient: true }
        const kept = { id: 2 }
        const shown = { id: 3, transient: true }
        T.eq(N.spentTransients([copied, kept, shown], [shown]).map(item => item.id), [1],
             "a transient one whose popup has gone is spent, one still up and an ordinary one are not")
        T.eq(N.spentTransients(null, null), [], "no history: none")

        // A notification its sender replaced in place.
        const queued = ["a", "b"]
        T.ok(N.requeue(queued, "b", true, 3) === queued, "replaced while still up: the same queue, left alone")
        T.eq(N.requeue(queued, "c", true, 3), ["a", "b", "c"], "replaced after its popup went: back as the newest")
        T.ok(N.requeue(queued, "c", false, 3) === queued, "but not when it may not pop up now")

        // Under the session lock only an urgent one is queued, and the lock
        // takes the rest of the queue with it.
        T.eq([N.popsUnderLock(false, false), N.popsUnderLock(true, false), N.popsUnderLock(true, true)],
             [true, false, true], "unlocked every one, locked only an urgent one")
        const urgent = name => name === "u"
        T.eq(N.underLock(["a", "u", "b"], urgent), ["u"], "the lock keeps the urgent popup and lets the rest go")
        const allUrgent = ["u"]
        T.ok(N.underLock(allUrgent, urgent) === allUrgent, "nothing to let go: the same queue")
        T.eq(N.underLock(null, urgent), [], "no queue: none")
        T.eq(N.requeue(["a", "b", "c"], "d", true, 3), ["b", "c", "d"], "within the limit")
        T.ok(N.requeue(queued, null, true, 3) === queued, "nothing replaced, nothing changed")

        T.eq(N.livePopups(["a", "b"], ["b", "c"]), ["b"], "a dismissed notification leaves the queue")
        T.eq(N.livePopups(["a"], ["a"]), ["a"], "a tracked notification stays")
        T.eq(N.livePopups(["a"], []), [], "an empty server list clears the queue")
        T.eq(N.livePopups([], ["a"]), [], "an empty queue stays empty")

        // The same queue is not assigned again: the popup stack keeps its
        // cards by identity, and the notification objects are the server's
        // own, so identity is the comparison.
        const anna = { id: 1 }
        const bob = { id: 2 }
        T.eq(N.sameSequence([anna, bob], [anna, bob]), true, "the same notifications in the same order are the same queue")
        T.eq(N.sameSequence([anna, bob], [bob, anna]), false, "the same notifications in another order are not")
        T.eq(N.sameSequence([anna, bob], [anna]), false, "nor is a queue with one fewer")
        T.eq(N.sameSequence([anna], [anna, bob]), false, "nor one with one more")
        T.eq(N.sameSequence([anna], [{ id: 1 }]), false, "a look-alike is another notification")
        T.eq(N.sameSequence([], []), true, "two empty queues are the same")
        T.eq(N.sameSequence(null, []), true, "and so is no queue at all")
        T.eq(N.sameSequence([anna, bob], N.livePopups([anna, bob], [bob, anna])), true,
             "what livePopups keeps whole is the same queue")
        T.eq(N.sameSequence([anna, bob], N.livePopups([anna, bob], [bob])), false,
             "and what it shortens is not")

        const icons = name => "/icons/" + name + ".png"
        T.eq(N.picture({ image: "https://cdn.example/a.jpg", appIcon: "signal" }, icons), "/icons/signal.png",
             "a remote image is never handed to Qt: the app icon instead")
        T.eq(N.picture({ image: "HTTP://cdn.example/a.jpg" }, icons), "", "and with no app icon, nothing")
        T.eq(N.picture({ image: "file:///tmp/a.png" }, icons), "file:///tmp/a.png", "a local image stays")
        T.eq(N.picture({ image: "file:///tmp/a.png", appIcon: "signal" }, icons, "file:///tmp/a.png"), "/icons/signal.png",
             "an image that did not load gives way to the app icon")
        T.eq(N.picture({ image: "file:///tmp/b.png", appIcon: "signal" }, icons, "file:///tmp/a.png"), "file:///tmp/b.png",
             "a new image is tried again")
        // App icons as the specification and the senders give them.
        T.eq(N.picture({ appIcon: "file:///usr/share/icons/a.png" }, icons), "file:///usr/share/icons/a.png",
             "a file:// app icon is taken as it came, not looked up as a name")
        T.eq(N.picture({ appIcon: "/opt/a #1/icon?.png" }, icons), "file:///opt/a%20%231/icon%3F.png", "an icon path is encoded")
        T.eq(N.picture({ appIcon: "/usr/share/icons/a.png" }, icons), "file:///usr/share/icons/a.png",
             "an absolute path becomes a file:// URI")
        T.eq(N.picture({ appIcon: "https://cdn.example/icon.png" }, icons), "", "a remote app icon is never fetched")
        T.eq([N.iconSource("signal", icons), N.iconSource("", icons), N.iconSource(undefined, icons)],
             ["/icons/signal.png", "", ""], "a name goes to the theme lookup, nothing stays nothing")
        T.eq(N.iconSource("FILE:///a.png", icons), "FILE:///a.png", "the scheme in any case")

        // The history's cap: the ones older than the newest `limit` go, and
        // never a popup that is on screen.
        const aged = [1, 2, 3, 4, 5, 6].map(id => ({ id: id }))
        const ids = list => list.map(item => item.id)
        T.eq(N.overflow(aged, 6, []), [], "at the cap nothing goes")
        T.eq(N.overflow(aged, 10, []), [], "under it neither")
        T.eq(ids(N.overflow(aged, 4, [])), [1, 2], "over it, the oldest, as many as it is over")
        T.eq(ids(N.overflow(aged, 4, [aged[0], aged[5]])), [2], "a popup on screen stays")
        T.eq(ids(N.overflow(aged, 4, aged.slice(0, 2))), [],
             "and nothing of the newest takes its place, the new arrival least of all")
        T.eq(ids(N.overflow(aged, 0, [])), [1, 2, 3, 4, 5, 6], "a cap of none lets every one go")
        T.eq(N.overflow(null, 4, null), [], "no history at all does not throw")
        T.eq(N.overflow(aged, 5, [{ id: 1 }]).map(item => item === aged[0]), [true],
             "the popups are told apart by identity, like the queue")

        // A second cap for the ones that hold their pixels (image data, which
        // Quickshell serves as image://qsimage/...): beyond the newest few of
        // them the older ones go too, text and files untouched.
        const pixels = id => ({ id: id, image: "image://qsimage/" + id + "/1" })
        const mixed = [pixels(1), { id: 2 }, pixels(3), { id: 4, image: "file:///tmp/a.png" }, pixels(5), pixels(6)]
        T.eq([N.carriesPixels(pixels(1)), N.carriesPixels({ image: "file:///tmp/a.png" }), N.carriesPixels({}), N.carriesPixels(null)],
             [true, false, false, false], "only image data counts as carrying pixels")
        T.eq(ids(N.overflow(mixed, 100, [], 2)), [1, 3], "beyond the newest two pictures the older ones go")
        T.eq(ids(N.overflow(mixed, 100, [], 4)), [], "within the picture cap nothing goes")
        T.eq(ids(N.overflow(mixed, 100, [mixed[0]], 2)), [3], "a popup on screen stays, picture or not")
        T.eq(ids(N.overflow(mixed, 4, [], 2)), [1, 2, 3], "both caps at once, in arrival order")
        T.eq(ids(N.overflow(mixed, 100, [], 0)), [1, 3, 5, 6], "a picture cap of none lets every picture go")
        T.eq(ids(N.overflow(mixed, 100, [])), [], "without a picture cap only the count decides, as before")

        // The unread count, from the history and the marks of what came while
        // the centre was closed: a notification closed by its ×, its action
        // or its sender takes its mark with it.
        const first = { id: 1 }
        const second = { id: 2 }
        T.eq(N.unreadCount([first, second], { 1: true, 2: true }), 2, "two came, two are unread")
        T.eq(N.unreadCount([second], { 1: true, 2: true }), 1, "one closed: one unread")
        T.eq(N.unreadCount([], { 1: true }), 0, "an empty history has nothing unread")
        T.eq(N.unreadCount([first, second], {}), 0, "nothing marked, nothing unread")
        T.eq([N.unreadCount(null, null), N.unreadCount([null], { 1: true })], [0, 0], "nothing at all does not throw")
        const marks = { 1: true, 2: true }
        T.eq(N.forHistory(marks, [second]), { 2: true }, "the marks of the ones gone are let go")
        T.ok(N.forHistory(marks, [first, second]) === marks, "and the same table when nothing went")
        T.eq(N.forHistory(null, [first]), {}, "no table at all does not throw")

        // When a card in the centre says it came.
        const noon = new Date(2026, 9, 19, 12, 0).getTime()
        T.eq(N.ageLabel(noon - 20000, noon, false), "now", "under a minute: now")
        T.eq(N.ageLabel(noon - 5 * 60000, noon, false), "5 min", "minutes under the hour")
        T.eq(N.ageLabel(new Date(2026, 9, 19, 9, 5).getTime(), noon, false), "09:05", "earlier today: the time")
        T.eq(N.ageLabel(new Date(2026, 9, 19, 9, 5).getTime(), noon, true), "9:05 AM", "on the 12-hour clock")
        T.eq(N.ageLabel(new Date(2026, 9, 18, 22, 0).getTime(), noon, false), "Yesterday", "the day before")
        T.eq(N.ageLabel(new Date(2026, 9, 18, 23, 50).getTime(), new Date(2026, 9, 19, 0, 10).getTime(), false), "20 min",
             "twenty minutes across midnight are twenty minutes")
        T.eq(N.ageLabel(new Date(2026, 9, 16, 8, 0).getTime(), noon, false), "3 days", "older ones count the days")
        T.eq([N.ageLabel(0, noon, false), N.ageLabel(undefined, noon, false)], ["", ""],
             "one carried over a restart says nothing")

        // Do Not Disturb against the wall clock. "1 hour" set at 22:00 and
        // slept through to 23:30 has run out at 23:30, whatever the monotonic
        // expiry timer still believes.
        const at = (day, hour, minute) => new Date(2026, 9, day, hour, minute).getTime()
        const evening = at(16, 22, 0)
        const hourOn = at(16, 23, 0)
        const halfPast = at(16, 23, 30)
        T.eq([N.dndActive("1h", hourOn, evening), N.dndActive("1h", hourOn, halfPast)], [true, false],
             "a timed mode is on until its end and off after it")
        T.eq([N.dndAfter("1h", hourOn, evening), N.dndAfter("1h", hourOn, halfPast)], ["1h", "off"],
             "and the mode is set off once the clock says so")
        T.eq(N.dndAfter("1h", hourOn, hourOn), "off", "the end itself is off")
        T.eq([N.dndActive("manual", 0, halfPast), N.dndAfter("manual", 0, halfPast)], [true, "manual"],
             "manual has no end")
        T.eq([N.dndActive("off", hourOn, evening), N.dndAfter("off", hourOn, evening)], [false, "off"], "off stays off")
        T.eq([N.dndActive("bogus", hourOn, evening), N.dndActive("tomorrow", hourOn, evening)], [false, false],
             "an unknown mode is not on")

        // What it says it does.
        const eleven = at(19, 23, 0)
        T.eq(N.dndLabel("off", 0, eleven, false), "Off", "off")
        T.eq(N.dndLabel("manual", 0, eleven, false), "Until turned off", "manual")
        T.eq(N.dndLabel("1h", at(19, 23, 30), eleven, false), "Until 23:30", "an hour")
        T.eq(N.dndLabel("1h", at(19, 23, 30), eleven, true), "Until 11:30 PM", "on the 12-hour clock")
        T.eq(N.dndLabel("1h", at(19, 22, 0), eleven, false), "Off", "one that has run out is off")

        // What a start reads back from state.json: a reboot ends a manual
        // one, and one that names an owner is released.
        T.eq(N.dndAtBoot("manual", "", "boot-a", "boot-b"), "off", "a reboot ends a manual one for good")
        T.eq(N.dndAtBoot("manual", "", "boot-a", "boot-a"), "manual", "a restart keeps it")
        T.eq(N.dndAtBoot("1h", "", "boot-a", "boot-b"), "1h", "a timed one keeps its clock time")
        T.eq([N.dndAtBoot("tomorrow", "", "boot-a", "boot-a"), N.dndAtBoot("tomorrow", "", "boot-a", "boot-b")],
             ["manual", "off"], "the old \"until tomorrow\" reads as on")
        T.eq([N.dndAtBoot("manual", "focus", "boot-a", "boot-a"), N.dndAtBoot("1h", "gaming", "boot-a", "boot-a")],
             ["off", "off"], "one with an owner is released even without a reboot")
        T.eq(N.dndAtBoot("bogus", "", "boot-a", "boot-a"), "off", "an unknown mode is off")

        // The shell's own notices stay in the queue when the server's list
        // changes; dismissed notifications still leave.
        const notice = { internal: true, summary: "3 notifications while Do Not Disturb was on" }
        const mail = { id: 2, appName: "Thunderbird", summary: "Mail" }
        const chat = { id: 1, appName: "Signal", summary: "Anna" }
        T.eq(N.livePopups([chat, notice, mail], [mail]).map(item => item.summary),
             ["3 notifications while Do Not Disturb was on", "Mail"], "a notice is in no server's list and stays")

        T.finish("NotificationPopupTest")
    }
}
