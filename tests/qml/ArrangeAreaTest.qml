import Quickshell
import QtQuick
import qs.theme
import qs.shell.components
import "Harness.js" as T

// The arrange grid's height bookkeeping, as the dashboard and the control center use it: an
// item that reports no height gives up its place and its neighbour moves up, a destroyed one
// leaves `heights`, a report that rounds to the same height changes nothing, and the grid
// does not glide in the first moment after it appears.
ShellRoot {
    id: root
    property Item box: Item {
        width: 300; height: 600
        ArrangeArea {
            id: grid
            width: 300
            columns: 1
            unit: 100
            model: [{ id: "a", w: 1, h: 1 }, { id: "b", w: 1, h: 1 }]
            property int changes: 0
            onHeightsChanged: changes += 1
            ArrangeItem { id: first; itemId: "a"; area: grid; contentHeight: 80 }
        }
    }
    Component { id: itemMaker; ArrangeItem {} }
    property var second: null

    // Checked on the first tick: every item has completed and reported by then.
    Timer {
        interval: 50
        repeat: true
        running: true
        property int waits: 0
        onTriggered: {
            ++waits
            if (waits === 1) {
                T.ok(!grid.gliding, "no glide in the grid's first moment")
                T.eq(JSON.stringify(grid.heights), JSON.stringify({ a: 80 }), "the item reported its height")
                root.second = itemMaker.createObject(grid, { itemId: "b", area: grid })
                root.second.contentHeight = 80
                const below = grid.cellOf("b")
                T.ok(below !== null && below.y > 0, "the second item sits below the first")
                const before = grid.changes
                grid.reportHeight("a", 80.4)
                T.eq(grid.changes, before, "a report that rounds to the same height changes nothing")
                first.contentHeight = 0
                T.eq(grid.cellOf("a"), null, "an item with no height holds no place")
                T.eq(grid.cellOf("b").y, 0, "and its neighbour moves up")
                first.contentHeight = 80
                T.ok(grid.cellOf("b").y > 0, "back with a height, it takes its place again")
                root.second.destroy()
                return
            }
            if (waits === 3) T.eq(JSON.stringify(grid.heights), JSON.stringify({ a: 80 }), "a destroyed item leaves the heights")
            if (!grid.gliding && waits * 50 < Animations.popupOpen + 1000) return
            T.ok(grid.gliding, "after the open's time the grid glides")
            T.finish("ArrangeAreaTest")
            running = false
        }
    }
}
