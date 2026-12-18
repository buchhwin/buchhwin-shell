import Quickshell
import QtQuick
import qs.shell.notifications
import "Harness.js" as T

// A notification card's picture and name: an image that does not load (a sender's temporary
// file already deleted) gives way to the app's icon rather than the bell, and a sender
// without a name is "System", as its group in the centre says.
ShellRoot {
    id: root
    readonly property string appIcon: Quickshell.shellPath(".github/assets/banner-dark.svg")

    function note(image) {
        return { appName: "", summary: "Copied", body: "", urgency: 1, image: image, appIcon: root.appIcon,
                 actions: [], dismiss: () => {} }
    }

    property Item box: Item {
        width: 400; height: 400
        NotificationCard { id: card; width: 400; notification: root.note("file:///nonexistent/buchhwin-test/gone.png") }
        NotificationCard { id: aged; y: 200; width: 400; notification: root.note(""); receivedAt: Date.now() - 300000; now: Date.now() }
    }

    function picture(item) {
        if (item instanceof Image) return item
        for (const child of item.children) {
            const found = picture(child)
            if (found) return found
        }
        return null
    }
    function captions(item, found) {
        if (item.role === "caption" && typeof item.text === "string") found.push(item.text)
        for (const child of item.children) captions(child, found)
        return found
    }

    Component.onCompleted: {
        T.eq(card.appName, "System", "a sender without a name is System on its card")
        T.ok(captions(card, []).indexOf("System") >= 0, "and its caption says so")
        T.ok(captions(aged, []).indexOf("5 min") >= 0 && captions(aged, []).indexOf("System") < 0,
             "in the centre a card with an age says the age alone, under its app's group")
        const image = picture(card)
        T.ok(image !== null, "the card has its picture")
        T.waitUntil(root, () => image.status === Image.Ready, 4000, ready => {
            T.ok(ready, "an image that did not load gives way to the app icon, which loads")
            T.ok(String(image.source).indexOf("banner-dark.svg") >= 0, "the app icon: " + image.source)
            T.finish("NotificationCardTest")
        })
    }
}
