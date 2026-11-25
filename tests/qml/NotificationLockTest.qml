//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import QtQuick
import Quickshell.Services.Notifications
import qs.services
import "Harness.js" as T

// Under the session lock (LockStateService.locked, the lock screen's marker)
// NotificationService queues no popup nobody could see: a notification still
// counts as unread, an urgent one waits for the unlock, and the popups up as
// the lock comes go with it - the unlock brings back no burst of stale ones.
// Under the lock screen's shell id, so no notification server runs (pitfall
// 82) and LockStateService watches nothing: the test stands in for the lock.
ShellRoot {
    id: root
    property int tries: 0

    // What arrived() and markUnseen() read of a notification; compared by
    // identity in the queue, as the server's objects are.
    function fake(number, urgency) {
        return { id: number, appName: "Example", summary: "hello", body: "", desktopEntry: "",
                 urgency: urgency, hints: {} }
    }
    readonly property var plain: fake(901, NotificationUrgency.Normal)
    readonly property var second: fake(902, NotificationUrgency.Normal)
    readonly property var urgentOne: fake(903, NotificationUrgency.Critical)

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            root.tries += 1
            if (!NotificationService.stateLoaded && root.tries < 200) return
            stop()
            T.ok(NotificationService.stateLoaded, "the state is read in the sandbox")
            T.eq([NotificationService.server, LockStateService.locked], [null, false], "no server runs, and nothing is locked")
            root.check()
        }
    }

    function check() {
        NotificationService.setDnd("off")
        NotificationService.arrived(plain, "default")
        const notice = NotificationService.postNotice({ summary: "a notice" })
        T.eq([NotificationService.popups.length, NotificationService.notchPopup === notice], [2, true],
             "unlocked: a notification and a notice pop up")
        NotificationService.arrived(urgentOne, "default")
        T.eq(NotificationService.popups.length, 3, "and an urgent one beside them")

        LockStateService.locked = true
        T.eq(NotificationService.sessionLocked, true, "the lock reaches the service")
        T.eq(NotificationService.popups, [urgentOne], "the lock takes the popups up, the urgent one excepted")
        T.eq(notice.retired, true, "the notice it took is retired")
        T.eq(NotificationService.notchPopup, null, "and the notch shows none while locked")

        NotificationService.arrived(second, "default")
        NotificationService.markUnseen(second, "default")
        T.eq(NotificationService.popups, [urgentOne], "a notification that comes under the lock queues no popup")
        T.eq(NotificationService.unseen[902], true, "but is marked unread, as ever")
        T.eq(NotificationService.postNotice({ summary: "behind the lock" }), null, "nor does a notice of the shell's own")
        const urgentNotice = NotificationService.postNotice({ summary: "Timer done", urgent: true, force: true })
        T.ok(urgentNotice !== null, "an urgent notice is queued, to wait for the unlock")
        T.eq(NotificationService.notchPopup, null, "unseen until then")

        LockStateService.locked = false
        T.eq(NotificationService.popups, [urgentOne, urgentNotice], "after the unlock: the urgent ones and nothing stale")
        T.eq(NotificationService.notchPopup, urgentNotice, "the notch shows the newest again")
        NotificationService.arrived(second, "default")
        T.eq(NotificationService.popups.length, 3, "and the next notification pops up as before")

        for (const item of NotificationService.popups.slice()) NotificationService.hidePopup(item)
        NotificationService.markRead()
        T.finish("NotificationLockTest")
    }
}
