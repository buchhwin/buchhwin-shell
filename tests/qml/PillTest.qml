import Quickshell
import QtQuick
import qs.services
import qs.shell.bar
import "Harness.js" as T

// One group of the band (shell/bar/Pill.qml) with real widgets: the clock always shows,
// the privacy chip only while the screen is shared or the microphone records, so here never.
// - It counts the items that show and hides while none does.
// - A new but equal pill (every write of the layout hands one) keeps its items.
// - A click opens the item's panel centred on the item, out of the band, on its screen.
ShellRoot {
    id: root
    property var pill: ({ id: "test", items: [{ type: "clock" }, { type: "privacy" }] })

    FloatingWindow {
        visible: true
        implicitWidth: 400
        implicitHeight: 60
        Pill {
            id: group
            x: 20
            pill: root.pill
            screenName: "TEST-1"
            surface: "notchBar"
            darkInk: true
            barThickness: 32
            height: 32
        }
    }

    function segments() {
        const found = []
        const walk = item => {
            if (item.showing !== undefined && item.pads !== undefined) found.push(item)
            for (const child of item.children) walk(child)
        }
        walk(group)
        return found
    }

    Component.onCompleted: T.waitUntil(root, () => group.showingCount === 1, 3000, ready => {
        T.ok(ready, "the clock shows, the privacy chip does not")
        T.eq([group.hasContent, group.visible], [true, true], "so the group shows")
        const before = segments()
        T.eq(before.length, 2, "a segment per item")
        root.pill = ({ id: "test", items: [{ type: "clock" }, { type: "privacy" }] })
        const after = segments()
        T.ok(after.length === 2 && after.every((segment, index) => segment === before[index]),
             "an equal pill handed anew keeps every item")

        const clock = after.find(segment => segment.modelData.type === "clock")
        clock.open()
        const args = PanelService.args
        const left = clock.mapToItem(null, 0, 0).x
        T.eq([PanelService.active, args.fromBar, args.onScreen, args.anchorX],
             ["dashboard", true, "TEST-1", Math.round(left + clock.width / 2)],
             "a click opens the clock's panel out of the band, centred on the item, on the band's screen")
        PanelService.close()

        root.pill = ({ id: "test", items: [{ type: "privacy" }] })
        T.waitUntil(root, () => group.showingCount === 0, 2000, gone => {
            T.ok(gone, "without the clock nothing shows")
            T.eq([group.hasContent, group.visible], [false, false], "and the group hides")
            T.finish("PillTest")
        })
    })
}
