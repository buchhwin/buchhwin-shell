import Quickshell
import QtQuick

// When a kept settings page is actually in view: `opened` and `closed` fire in pairs, so scans and trackers run only then.
Item {
    id: root
    // Takes no room in the page's column; layouts skip invisible items.
    visible: false
    // Seen, not only shown: the window stays "visible" on another workspace (SettingsPanel.inSight). `wanted` narrows it to a part of the page.
    property bool wanted: true
    // And in view within its category's scroll (the page block); without a block nothing counts against it.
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
