import Quickshell
import QtQuick

// When a settings page is on screen. The panel keeps its page across closes
// (the Loader in SettingsPanel stays active, so a second open is a frame and
// not a first layout of several hundred items again), which makes "the page
// was created" and "the page is in view" two different moments. A page that
// starts something - a Wi-Fi scan, Bluetooth discovery, a tracker with its
// refresh timer, a reading that should be fresh on every open - hangs it on
// this: `opened` fires when the panel shows the page, `closed` when it hides
// it, replaces it with another category or scrolls it far out of view, always
// in pairs.
Item {
    id: root
    // Takes no room in the page's column; layouts skip invisible items.
    visible: false
    // Seen, not only shown (round 22): Settings is a window now, and it stays
    // "visible" on another workspace or behind other windows - Bluetooth
    // discovery and Wi-Fi scans ran for as long as it was
    // left open there. The window says whether its workspace is on a screen
    // (SettingsPanel.inSight); a window without that says nothing against it.
    // `wanted` narrows it to a part of the page.
    property bool wanted: true
    // And seen in its category (round 27): Settings stacks a category's
    // pages in one scroll, and a page loaded below or above the one being
    // read - Bluetooth under a short Network page, Audio above a link to
    // Input - started its discovery or its microphone for nobody. The page's
    // place in that scroll (SettingsPanel's page block) says when it has come
    // into view and when it has gone far out of it again; a page without one
    // (a test, a page outside Settings) says nothing against it.
    readonly property Item block: {
        for (let item = parent; item; item = item.parent)
            if (item.settingsPageBlock === true) return item
        return null
    }
    readonly property bool active: wanted && QsWindow.window !== null && QsWindow.window.visible
        && QsWindow.window.inSight !== false && (block === null || block.seen)
    signal opened()
    signal closed()
    property bool open: false

    onActiveChanged: sync()
    Component.onCompleted: sync()
    Component.onDestruction: if (open) { open = false; closed() }

    function sync() {
        if (active === open) return
        open = active
        if (open) opened()
        else closed()
    }
}
