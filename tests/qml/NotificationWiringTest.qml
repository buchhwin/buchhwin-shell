//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T

// NotificationService's own wiring around the pure rules NotificationPopupTest
// covers: the popup the notch takes and a replaced notification queued again.
// Under the lock screen's shell id, so no notification server runs and the
// history stays empty; the popups here are stand-ins queued by hand.
ShellRoot {
    id: root
    property int tries: 0

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            root.tries += 1
            if (!NotificationService.stateLoaded && root.tries < 200) return
            stop()
            T.ok(NotificationService.stateLoaded, "the state is read in the sandbox")
            T.eq(NotificationService.server, null, "and no server runs")
            root.check()
        }
    }

    function check() {
        const anna = { id: 1, appName: "Signal", summary: "Anna" }
        const bob = { id: 2, appName: "Signal", summary: "Bob" }

        // A popup put away leaves the queue.
        NotificationService.popups = [anna, bob]
        NotificationService.hidePopup(bob)
        T.eq(NotificationService.popups, [anna], "a popup put away leaves the queue")
        NotificationService.hidePopup(anna)
        T.eq(NotificationService.popups, [], "and the queue is empty without one")

        // Replaced in place by its sender: back in the queue, once.
        NotificationService.setDnd("off")
        NotificationService.replaced(anna)
        NotificationService.replaced(anna)
        T.eq(NotificationService.popups.map(item => item.summary), ["Anna"],
             "a replaced notification whose popup had gone pops up again, once for its summary and body both")
        T.ok(NotificationService.arrivalOf(anna) > 0, "and came now")
        NotificationService.hidePopup(anna)
        NotificationService.setDnd("manual")
        NotificationService.replaced(anna)
        T.eq(NotificationService.popups, [], "not while the user's Do Not Disturb runs")
        NotificationService.setDnd("off")

        // A job's progress replaced in place: the same news, neither back nor unread again.
        const copy = { id: 3, appName: "Sync", summary: "12 of 40", hints: { value: 30 } }
        NotificationService.unseen = ({})
        NotificationService.replaced(copy)
        T.eq([NotificationService.popups, NotificationService.unseen[3]], [[], undefined],
             "a progress update does not bring its popup back nor mark it unread")
        T.ok(NotificationService.arrivalOf(copy) > 0, "but it is stamped now")

        // Closed by hand on its popup: seen.
        NotificationService.unseen = ({ 1: true, 2: true })
        NotificationService.markSeen(anna)
        T.eq(NotificationService.unseen, ({ 2: true }), "a popup closed by hand is no longer unread")
        const marks = NotificationService.unseen
        NotificationService.markSeen(anna)
        NotificationService.markSeen({ internal: true })
        T.ok(NotificationService.unseen === marks, "nothing to clear, nothing changed")
        NotificationService.unseen = ({})

        // An app's Dismiss all: each one dismissed, the centre told which are leaving while
        // it runs and nothing after.
        let seenLeaving = []
        const closing = name => ({ id: name, dismiss() { seenLeaving.push(NotificationService.leaving.length) } })
        NotificationService.dismissGroup([closing(4), closing(5)])
        T.eq([seenLeaving, NotificationService.leaving], [[2, 2], []], "a group dismissed in one go")

        // Clear all with nothing to clear leaves nothing behind.
        NotificationService.popups = [anna]
        NotificationService.clearAll()
        T.eq([NotificationService.popups, NotificationService.clearing, NotificationService.unread], [[], false, 0],
             "Clear all empties the queue and ends clearing")

        T.finish("NotificationWiringTest")
    }
}
