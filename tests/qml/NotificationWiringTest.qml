//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T

// NotificationService's own wiring around the pure rules NotificationPopupTest
// covers: the popup the notch takes and a replaced notification queued
// again. Under the lock screen's shell id, so the service runs no notification
// server (LockLogic.lockProcess, pitfall 82) and its history stays empty;
// the popups here are stand-ins put in the queue by hand.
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

        // The notch takes the newest of the queue.
        NotificationService.popups = [anna, bob]
        T.ok(NotificationService.notchPopup === bob, "the notch shows the newest popup")
        NotificationService.hidePopup(bob)
        T.ok(NotificationService.notchPopup === anna, "and the one before it once that has gone")
        NotificationService.hidePopup(anna)
        T.eq(NotificationService.notchPopup, null, "and nothing with no popup")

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

        // Clear all with nothing to clear leaves nothing behind.
        NotificationService.popups = [anna]
        NotificationService.clearAll()
        T.eq([NotificationService.popups, NotificationService.clearing, NotificationService.unread], [[], false, 0],
             "Clear all empties the queue and ends clearing")

        T.finish("NotificationWiringTest")
    }
}
