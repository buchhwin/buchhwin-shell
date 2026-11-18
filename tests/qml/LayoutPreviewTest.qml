//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../shell/settings/pages"

// Settings' bar and notch preview (round 20) over the sandboxed LayoutService:
// it shows what the layout holds, and its remove, add and move are the
// layout's own calls - each one undo step, undone by one undo. Under the lock
// screen's shell id like EditorCardTest (no notification server asked for).
ShellRoot {
    id: root
    property int waits: 0

    FloatingWindow {
        implicitWidth: 900
        implicitHeight: 700
        LayoutPreview { id: strip; width: 860; target: "notch"; zone: "collapsed" }
        LayoutPreview { id: overview; y: 300; width: 860; target: "notch"; zone: "expanded" }
        LayoutPreview { id: bar; y: 600; width: 860; target: "bar" }
    }

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            const there = LayoutService.loaded && LayoutService.stateSettled && !LayoutService.builtinApplying.length
            if (!there && root.waits < 250) return
            stop()
            T.ok(LayoutService.loaded && !LayoutService.readOnly, "the layout loads in the sandbox, writable")
            const ids = list => list.map(item => item.id)
            T.eq(ids(strip.items), ids(NotchService.collapsedItems), "the strip shows the notch's collapsed items, in order")
            T.eq(ids(overview.items), ids(NotchService.expandedItems), "the overview shows the expanded ones")
            const pills = LayoutService.zones.reduce((all, zone) => all.concat(LayoutService.bar[zone] || []), [])
            T.eq(ids(bar.items), ids(pills), "the bar shows its pills, zone after zone")

            // Remove, then undo - on whichever shape holds more than one.
            const view = strip.items.length > 1 ? strip : overview
            const before = ids(view.items)
            T.ok(before.length > 1, "the sandbox notch has a shape with two items or more")
            if (before.length > 1) {
                const steps = LayoutService.undoStack.length
                view.remove(view.items[0])
                T.eq(ids(view.items), before.slice(1), "x removes it")
                T.eq(LayoutService.undoStack.length, steps + 1, "in one undo step")
                LayoutService.undo()
                T.eq(ids(view.items), before, "and undo brings it back")

                // A move to the end, then undo.
                view.moveTo(view.items[0], before.length - 1)
                T.eq(ids(view.items), before.slice(1).concat([before[0]]), "a drop at the end moves it there")
                LayoutService.undo()
                T.eq(ids(view.items), before, "undo puts it back")
            }

            // A block's size in the overview's grid, one step, one undo.
            const block = overview.items.find(item => item.w < 4) || null
            if (block) {
                LayoutService.notchSetSize(block.id, block.w + 1, block.h)
                T.eq(overview.items.find(item => item.id === block.id).w, block.w + 1, "a block grows a column")
                LayoutService.undo()
                T.eq(overview.items.find(item => item.id === block.id).w, block.w, "undo gives it back")
            }

            // Add from the catalogue: only what is not on the notch yet.
            const onNotch = NotchService.collapsedTypes.concat(NotchService.expandedTypes)
            T.ok(strip.offered.every(entry => onNotch.indexOf(entry.type) < 0), "+ offers only what the notch does not hold")
            if (strip.offered.length) {
                const type = strip.offered[0].type
                strip.add(type)
                T.ok(NotchService.collapsedTypes.indexOf(type) >= 0, "a pick from + lands in the strip")
                LayoutService.undo()
                T.ok(NotchService.collapsedTypes.indexOf(type) < 0, "and undo takes it away")
            }
            T.ok(bar.offered.every(entry => !WidgetRegistry.isDockOnly(entry.type)), "the bar's + offers no dock-only widget")
            T.finish("LayoutPreviewTest")
        }
    }
}
