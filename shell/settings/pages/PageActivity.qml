import Quickshell
import QtQuick

// When a settings page is on screen. The panel keeps its page across closes
// (the Loader in SettingsPanel stays active, so a second open is a frame and
// not a first layout of several hundred items again), which makes "the page
// was created" and "the page is in view" two different moments. A page that
// starts something - a Wi-Fi scan, Bluetooth discovery, a tracker with its
// refresh timer, a reading that should be fresh on every open - hangs it on
// this: `opened` fires when the panel shows the page, `closed` when it hides
// it or replaces it with another page, always in pairs.
Item {
    id: root
    // Takes no room in the page's column; layouts skip invisible items.
    visible: false
    // Seen, not only shown (round 22): Settings is a window now, and it stays
    // "visible" on another workspace or behind other windows - Bluetooth
    // discovery, Wi-Fi scans and the accounts poll ran for as long as it was
    // left open there. The window says whether its workspace is on a screen
    // (SettingsPanel.inSight); a window without that says nothing against it.
    // `wanted` narrows it to a part of the page: Calendar's accounts only
    // while their section is open.
    property bool wanted: true
    readonly property bool active: wanted && QsWindow.window !== null && QsWindow.window.visible
        && QsWindow.window.inSight !== false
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
