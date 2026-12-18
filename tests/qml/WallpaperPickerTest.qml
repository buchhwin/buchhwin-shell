import Quickshell
import QtQuick
import qs.shell.wallpaper
import "Harness.js" as T

// The picker's selection through a star (shell/wallpaper/PickerSelection.qml), on a strip
// built the way WallpaperPicker builds its own: one horizontal ListView keyed by the
// pictures' paths (a ScriptModel), which owns the index and is placed by hand from it
// (`rowStart`). Favourites come first, so a star moves the image.
// - The selection stays on the starred image, and the strip places itself for it.
// - A star, a search letter or a folder change keeps every tile that stays: none is built
//   again, so no picture is decoded again.
// - An image that leaves the list: the old place, in range.
ShellRoot {
    id: root
    property var items: list(20, [])
    property int currentIndex: 0
    property int step: 0
    property int built: 0
    // The paths whose tiles exist now.
    property var alive: ({})
    property var placed: []

    // `count` images /w/0.png …, the starred ones first, as pickerItems
    // orders them; new objects every time, as pickerItems makes them.
    function list(count, starred) {
        const all = []
        for (let index = 0; index < count; ++index) all.push({ path: "/w/" + index + ".png" })
        return all.filter(item => starred.indexOf(item.path) >= 0).concat(all.filter(item => starred.indexOf(item.path) < 0))
    }
    function pathAt(index) { return root.items[index] ? root.items[index].path : "" }

    FloatingWindow {
        visible: true
        implicitWidth: 420
        implicitHeight: 120
        ListView {
            id: strip
            width: 400
            height: 100
            orientation: ListView.Horizontal
            model: ScriptModel { values: root.items.map(item => item.path) }
            highlightRangeMode: ListView.NoHighlightRange
            highlightFollowsCurrentItem: false
            readonly property real rowStart: Math.max(0, currentIndex * 100 + 50 - width / 2)
            function place() { root.placed = root.placed.concat([currentIndex]); contentX = rowStart }
            onRowStartChanged: place()
            onCurrentIndexChanged: root.currentIndex = currentIndex
            delegate: Item {
                required property string modelData
                width: 100
                height: 100
                Component.onCompleted: { root.built += 1; root.alive[modelData] = true }
                Component.onDestruction: delete root.alive[modelData]
            }
        }
    }

    PickerSelection { id: keeper; view: strip; items: root.items }

    // What the picker's toggle does: hold, change the list, settle late.
    function star(path, starred) {
        keeper.hold(path)
        root.items = root.list(20, starred)
        Qt.callLater(keeper.settle)
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            root.step += 1
            if (root.step === 1) {
                root.items = root.list(20, ["/w/0.png"])
                strip.currentIndex = 6
                T.eq(root.pathAt(root.currentIndex), "/w/6.png", "the seventh picture is chosen")
                root.built = 0
                root.placed = []
                root.star("/w/6.png", ["/w/0.png", "/w/6.png"])
            } else if (root.step === 2) {
                T.eq(root.pathAt(1), "/w/6.png", "the starred image moved up behind the first favourite")
                T.eq([strip.currentIndex, root.pathAt(root.currentIndex)], [1, "/w/6.png"],
                     "and the selection went with it: Enter sets the image that was starred")
                T.eq([root.placed[root.placed.length - 1], strip.contentX], [1, strip.rowStart],
                     "the strip placed itself for it")
                T.eq(root.built, 0, "and no tile was built again")
                // A search letter: tiles go, those that stay (all of them built) are kept.
                root.built = 0
                root.items = root.list(20, ["/w/0.png", "/w/6.png"]).filter(item => root.alive[item.path] === true).slice(0, 3)
            } else if (root.step === 3) {
                T.eq(root.built, 0, "a search that narrows builds no tile, once the strip is laid out again")
                // Unstarred under a filter that only shows favourites: the
                // image leaves the list, the old place in range is kept.
                strip.currentIndex = 1
                keeper.hold("/w/6.png")
                root.items = root.list(2, ["/w/0.png", "/w/1.png"]).slice(0, 1)
                Qt.callLater(keeper.settle)
            } else if (root.step === 4) {
                T.eq(strip.currentIndex, 0, "an image that left the list: its old place, in range")
                T.ok(!keeper.holding, "nothing is held once settled")
                T.eq(keeper.placeOf("/w/none.png", 99), root.items.length - 1, "placeOf clamps the fallback")
                T.finish("WallpaperPickerTest")
                stop()
            }
        }
    }
}
