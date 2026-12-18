import QtQuick

// Keeps the wallpaper picker's selection on an image while the list under it changes order
// (shell/wallpaper/WallpaperPicker.qml).
// Starring an image moves it (favourites come first), so a selection by number would land
// on another image. The toggle holds the image (its path), and once the new list is in, the
// selection goes back to it. The strip places itself for its new index (its `rowStart`):
// the chosen picture glides back into the middle.
QtObject {
    id: root
    // The strip, and the list it shows.
    property var view: null
    property var items: []
    // What the next change has to come back to: { path, index }, null while nothing is held.
    property var held: null
    readonly property bool holding: held !== null

    // Where `path` is in the list now, else the old index in range.
    function placeOf(path, fallback) {
        const list = Array.prototype.slice.call(items || [])
        const index = list.findIndex(item => item && item.path === path)
        if (index >= 0) return index
        return Math.max(0, Math.min(Math.round(Number(fallback) || 0), list.length - 1))
    }

    // Before the list changes.
    function hold(path) {
        held = { path: String(path || ""), index: view ? view.currentIndex : 0 }
    }

    // After it changed. Called late (Qt.callLater), once the view has taken the new list.
    function settle() {
        const kept = held
        held = null
        if (!kept || !view) return
        if (!(items || []).length) return
        const index = placeOf(kept.path, kept.index)
        if (view.currentIndex !== index) view.currentIndex = index
    }
}
