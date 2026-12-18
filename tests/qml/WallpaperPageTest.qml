import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../shell/settings/pages"

// Settings > Wallpaper's image grid over 40 one-pixel pictures in the sandbox.
// The grid is one tab stop, taller than the view: the keyboard's tile is
// scrolled into view on arriving and on every arrow, not the grid's end. The
// tiles share their rounding mask, so each carries one layer (its picture).
// Next with one display chosen changes that display's wallpaper alone.
ShellRoot {
    id: root
    property int waits: 0
    readonly property string folder: Paths.cacheDir + "/wallpaper-page-test"

    Process {
        id: make
        command: ["sh", "-c", 'mkdir -p "$1" && printf %s "$2" | base64 -d > "$1/image-10.png" && i=11 && '
                  + 'while [ "$i" -lt 50 ]; do cp "$1/image-10.png" "$1/image-$i.png"; i=$((i + 1)); done', "make", root.folder,
                  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="]
        onExited: {
            SettingsService.set("wallpaper.folder", root.folder)
            wait.start()
        }
    }

    FloatingWindow {
        id: win
        implicitWidth: 900
        implicitHeight: 600
        visible: true
        Flickable {
            id: flick
            anchors.fill: parent
            contentWidth: width
            contentHeight: loader.item ? loader.item.implicitHeight : 0
            clip: true
            Loader { id: loader; width: 860; active: false; sourceComponent: WallpaperPage {} }
        }
    }

    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i], pred, out)
        return out
    }
    function inView(item) {
        const top = item.mapToItem(flick.contentItem, 0, 0).y
        return top >= flick.contentY - 0.5 && top + item.height <= flick.contentY + flick.height + 0.5
    }

    Component.onCompleted: make.running = true

    Timer {
        id: wait
        interval: 50; repeat: true
        onTriggered: {
            root.waits += 1
            if (WallpaperService.images.length !== 40 && root.waits < 100) return
            stop()
            T.eq(WallpaperService.images.length, 40, "the sandbox folder's pictures are listed")
            loader.active = true
            check.start()
        }
    }
    Timer {
        id: check
        interval: 200
        onTriggered: {
            const grid = root.walk(loader.item, item => item.step !== undefined && item.current !== undefined && item.columns !== undefined, [])[0]
            T.ok(grid !== undefined, "the grid is there")
            const tiles = root.walk(grid, item => item.modelData !== undefined && item.focused !== undefined, [])
            T.eq(tiles.length, 40, "a tile per picture")
            T.ok(grid.y + grid.height > flick.height, "the grid is taller than the view")

            // One layer per tile near the view, and two masks for them all (a tile far
            // from the view carries no picture).
            const layered = root.walk(grid, item => item.layer && item.layer.enabled, [])
            const near = tiles.filter(tile => tile.near)
            T.eq(layered.length, near.length + 2, "each tile near the view carries its picture's layer and no mask of its own")
            T.ok(near.length > 0 && near.length < tiles.length, "the tiles far below the view carry none (" + near.length + " of " + tiles.length + ")")
            T.ok(near.every(tile => tile.index < tiles.length / 2), "the near ones are the first")

            // Tab arrives: the panel would show the grid's end; the tile the
            // ring is on is what shows.
            flick.contentY = flick.contentHeight - flick.height
            T.ok(tiles[tiles.length - 1].near, "scrolled to the end, the last tiles are near")
            grid.forceActiveFocus()
            arrived.start()
        }
    }
    Timer {
        id: arrived
        interval: 100
        onTriggered: {
            const grid = root.walk(loader.item, item => item.step !== undefined && item.current !== undefined && item.columns !== undefined, [])[0]
            const tiles = root.walk(grid, item => item.modelData !== undefined && item.focused !== undefined, [])
            const ringed = tiles.filter(tile => tile.focused)
            T.eq(ringed.length, 1, "one tile wears the ring")
            T.ok(ringed.length === 1 && root.inView(ringed[0]), "and it is in view after Tab")

            // The arrows move only `current`; the view follows it.
            grid.step(grid.columns * 6)
            const down = tiles.filter(tile => tile.focused)
            T.ok(down.length === 1 && root.inView(down[0]), "down six rows, the tile is in view")
            grid.step(-grid.columns * 6)
            const up = tiles.filter(tile => tile.focused)
            T.ok(up.length === 1 && root.inView(up[0]), "and back up again")

            // With one display chosen, Next steps from that display's wallpaper and sets
            // it for that display alone.
            const page = loader.item
            const before = WallpaperService.current
            const all = SettingsService.value("wallpaper.path")
            page.target = "DP-9"
            const nextButton = root.walk(page, item => item.text === "Next" && typeof item.clicked === "function", [])[0]
            T.ok(nextButton !== undefined, "the Next button")
            if (nextButton) nextButton.clicked()
            const list = WallpaperService.images
            const expected = list[(list.indexOf(before) + 1) % list.length]
            T.eq([WallpaperService.hasOwn("DP-9"), WallpaperService.currentFor("DP-9")], [true, expected],
                 "Next with a display chosen gives that display the next picture")
            T.eq([SettingsService.value("wallpaper.path"), WallpaperService.current], [all, before], "and leaves the others' as it was")
            if (nextButton) nextButton.clicked()
            T.eq(WallpaperService.currentFor("DP-9"), list[(list.indexOf(before) + 2) % list.length], "the next press goes on from there")

            T.finish("WallpaperPageTest")
        }
    }
}
