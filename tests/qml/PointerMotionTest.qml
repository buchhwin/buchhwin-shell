import Quickshell
import QtQuick
import qs.shell.components
import qs.services
import qs.theme
import "Harness.js" as T

// The lists whose pointer moves their selection (round 23): a pointer that
// moved selects, a row that moved under a resting pointer does not
// (pitfall 97), and the first event after an opening only takes the place.
// And the rows' entrance past its stagger, a glided row draws no fill of its
// own under the pointer, a select's list brings the walk into view from the
// keys but never from the pointer, and a toggle chip says on or off to a
// screen reader.
ShellRoot {
    id: root
    FloatingWindow {
        implicitWidth: 400
        implicitHeight: 600
        visible: true
        ShellSelect {
            id: select
            width: 300
            listHeight: 120
            filterable: false
            current: "v0"
            options: Array.from({ length: 20 }, (_, i) => ({ value: "v" + i, label: "Option " + i }))
        }
    }
    function walk(item, pred) {
        if (!item) return null
        if (pred(item)) return item
        for (const kid of (item.children || [])) {
            const found = walk(kid, pred)
            if (found) return found
        }
        return null
    }
    Item {
        id: list
        width: 300; height: 400
        PointerMotion { id: motion }
        ListRow { id: first; width: 300; y: 0; title: "First"; glided: true; level: 1 }
        ListRow { id: second; width: 300; y: 60; title: "Second"; glided: true; level: 1 }
        ChipButton { id: plain; title: "Open"; active: true }
        ChipButton { id: chip; title: "Fullscreen"; toggle: true }
    }

    Component.onCompleted: {
        T.ok(!motion.moved(first, 10, 10), "the first event after an opening only takes the place")
        T.ok(motion.moved(first, 20, 10), "then a pointer that moved")
        T.ok(!motion.moved(first, 20, 10), "and not one that stayed")
        // The pointer rests at scene (20, 10); the list scrolls the second
        // row under it: the event comes in the second row's coordinates.
        second.y = -50
        T.ok(!motion.moved(second, 20, 60), "a row that glided under a resting pointer is not pointed at")
        T.ok(motion.moved(second, 20, 61), "the next real move is")
        motion.reset()
        T.ok(!motion.moved(second, 40, 61), "after a reset the first event only takes the place again")

        // The entrance at an opening: past `limit` a row comes with the last
        // step instead of standing there at once; a row an `always` list
        // makes later past it (scrolled into sight) is just there.
        const row = (index, since, always) => Qt.createQmlObject("import QtQuick; import qs.shell.components; Item { id: r; width: 10; height: 10; "
            + "transform: Entrance { item: r; index: " + index + "; since: " + since + "; always: " + always + "; limit: 3 } }", list)
        T.ok(Animations.motionEnabled, "motion is on for the entrance")
        T.ok(row(1, Date.now(), false).opacity < 1 && row(9, Date.now(), false).opacity < 1, "every row of an opening comes in, past the limit too")
        T.ok(row(1, 1, true).opacity < 1, "a row a query brings comes in")
        T.eq(row(9, 1, true).opacity, 1, "a row scrolled into sight past the limit is just there")

        SettingsService.set("appearance.animationMode", "off")
        // What a row draws under the pointer or the keys (`highlighted`):
        // nothing when the list's glide is the one card.
        first.highlighted = true
        T.ok(first.color.a === 0, "a glided row has no fill of its own")
        first.glided = false
        T.ok(Qt.colorEqual(first.color, first.hoverColor), "a row of another list has")

        T.eq(plain.Accessible.role, Accessible.Button, "a chip is a button")
        T.eq(plain.Accessible.checkable, false, "with no checked state, lit or not")
        T.eq([chip.Accessible.role, chip.Accessible.checkable, chip.Accessible.checked], [Accessible.CheckBox, true, false],
             "a toggle chip is a check box, off")
        chip.active = true
        T.eq(chip.Accessible.checked, true, "and checked while on")

        // Once the window shows: a select closes its list with a hidden one.
        T.waitUntil(root, () => select.Window.window !== null && select.Window.visibility !== Window.Hidden, 3000, () => {
            select.openList(true)
            T.waitUntil(root, () => root.walk(select, item => item.positionViewAtIndex !== undefined && item.count === 20) !== null, 3000, () => {
                const list = root.walk(select, item => item.positionViewAtIndex !== undefined)
                T.ok(list.contentY === 0 && select.walkIndex === 0, "the list opens on the value, at the top")
                for (let i = 0; i < 8; ++i) select.walk(1)
                T.waitUntil(root, () => list.contentY > 0, 2000, () => {
                    const row = list.itemAtIndex(8)
                    T.ok(row && row.y >= list.contentY - 0.5 && row.y + row.height <= list.contentY + list.height + 0.5,
                         "the keys walk past the fold and the row comes into view")
                    // The pointer on a row half out of sight: it walks there, and
                    // the view stays where it is (pitfall 97).
                    list.contentY -= 10
                    const at = list.contentY
                    const half = list.indexAt(10, at + list.height - 4)
                    const halfRow = list.itemAtIndex(half)
                    T.ok(halfRow.y + halfRow.height > at + list.height + 1, "a row half out of sight")
                    list.itemAtIndex(half - 2).pointed()
                    halfRow.pointed()
                    T.waitUntil(root, () => false, 200, () => {
                        T.eq(select.walkIndex, half, "the pointer walks to the half-shown row")
                        T.eq(list.contentY, at, "and the list does not move under it")
                        T.ok(halfRow.glided && halfRow.color.a === 0, "the row under the pointer draws no card of its own")
                        T.finish("PointerMotionTest")
                    })
                })
            })
        })
    }
}
