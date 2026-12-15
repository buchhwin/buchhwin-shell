import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L
import "../../services/bar/BarLogic.js" as B

ShellRoot {
    function shape(bar) {
        const describe = zone => bar[zone].map(pill => pill.items.map(item => item.type + (item.display === "icon" ? "*" : "")).join("+"))
        return { left: describe("left"), center: describe("center"), right: describe("right") }
    }

    // The pill bar went in round 26; its zones of pills and their operations
    // stay, for the dock (LayoutLogic.dockZoneOp), and so do the pieces of
    // its geometry the dock and the notch's band use (BarLogic).
    function start() {
        return L.sanitizeBar({
            left: [{ id: "pill-1", items: [{ type: "nowPlaying", display: "icon", options: {} }] }],
            center: [{ id: "pill-2", items: [{ type: "clock", display: "full", options: {} }] }],
            right: [{ id: "pill-3", items: [{ type: "network", display: "icon", options: {} }] }] })
    }

    Component.onCompleted: {
        // Sanitizing: the three zones and nothing else
        T.eq(shape(L.sanitizeBar(undefined)), { left: [], center: [], right: [] }, "nothing stored: three empty zones")
        T.eq(Object.keys(L.sanitizeBar({ reserve: true, style: "bar", edge: "left", screens: ["X"] })).sort(),
             ["center", "left", "right"], "the bar's own options are dropped")
        const dirty = L.sanitizeBar({
            left: [{ id: "a", items: [{ type: "clock", display: "huge", options: { x: 1, bad: {} } }, { type: "" }] }, { id: "a", items: [{ type: "date" }] }, { items: [] }, null],
            center: "nope" })
        T.eq(shape(dirty), { left: ["clock", "date"], center: [], right: [] }, "invalid pills and items dropped")
        T.ok(dirty.left[0].id !== dirty.left[1].id, "duplicate pill ids renamed")
        T.eq(dirty.left[0].items[0], { type: "clock", display: "full", size: "small", w: 1, h: 1, options: { x: 1 } }, "item sanitized")
        T.eq([L.sanitizeBar({ left: [{ id: "a", items: [{ type: "clock", w: 2, h: 3 }] }] }).left[0].items[0].w,
              L.sanitizeBar({ left: [{ id: "a", items: [{ type: "clock", w: 2, h: 3 }] }] }).left[0].items[0].h], [2, 3],
             "a stored grid size survives")
        T.eq([L.sanitizeBar({ left: [{ id: "a", items: [{ type: "clock", w: 99, h: 99 }] }] }).left[0].items[0].w,
              L.sanitizeBar({ left: [{ id: "a", items: [{ type: "clock", w: 99, h: 99 }] }] }).left[0].items[0].h], [4, 6],
             "and a size no grid has room for is clamped")
        T.eq(L.sanitizeBar({ left: [{ id: "m", items: [{ type: "nowPlaying", display: "expanded" }] }] }).left[0].items[0].display, "expanded", "expanded display kept")
        T.eq(shape(L.sanitizeBar({ left: [], center: [], right: [] })), { left: [], center: [], right: [] }, "an emptied set stays empty")

        // A profile keeps neither a desktop mode nor a bar (v5, round 26).
        const read = L.desktopOf(L.sanitize({ profiles: { work: { widgets: [], groups: [], desktopMode: "pills",
            bar: { left: [{ id: "x", items: [{ type: "battery" }] }], center: [], right: [] } } } }), "work")
        T.ok(read.desktopMode === undefined && read.bar === undefined, "a stored desktop mode and bar are dropped as the layout is read")

        // Operations never mutate their input
        let bar = start()
        const before = JSON.stringify(bar)
        bar = L.addPill(bar, "right", "battery", "full")
        T.eq(JSON.stringify(start()), before, "operations return copies")
        T.eq(shape(bar).right, ["network*", "battery"], "add pill")
        T.eq(shape(L.addPill(bar, "top", "clock")).right, ["network*", "battery"], "unknown zone ignored")
        const batteryPill = bar.right[1].id
        bar = L.addItem(bar, batteryPill, "volume", "icon")
        T.eq(shape(bar).right, ["network*", "battery+volume*"], "add item to pill")
        bar = L.moveItem(bar, batteryPill, 1, -1)
        T.eq(shape(bar).right, ["network*", "volume*+battery"], "move item")
        T.eq(shape(L.moveItem(bar, batteryPill, 0, -1)).right, ["network*", "volume*+battery"], "move beyond start ignored")
        bar = L.setItemDisplay(bar, batteryPill, 0, "full")
        T.eq(shape(bar).right, ["network*", "volume+battery"], "display changed")
        bar = L.splitItem(bar, batteryPill, 1)
        T.eq(shape(bar).right, ["network*", "volume", "battery"], "split item into own pill")
        const networkPill = bar.right[0].id
        bar = L.mergeWithNext(bar, networkPill)
        T.eq(shape(bar).right, ["network*+volume", "battery"], "merge with next pill")

        // Moving pills within and across zones
        bar = L.movePill(bar, networkPill, 1)
        T.eq(shape(bar).right, ["battery", "network*+volume"], "move pill right within zone")
        bar = L.movePill(bar, networkPill, 1)
        T.eq(shape(bar).right, ["battery", "network*+volume"], "rightmost pill stays")
        const clockPill = bar.center[0].id
        bar = L.movePill(bar, clockPill, 1)
        T.eq([shape(bar).center, shape(bar).right], [[], ["clock", "battery", "network*+volume"]], "move past zone end into next zone")
        bar = L.movePill(bar, clockPill, -1)
        T.eq([shape(bar).center, shape(bar).right[0]], [["clock"], "battery"], "move back into previous zone")
        const mediaPill = bar.left[0].id
        T.eq(shape(L.movePill(bar, mediaPill, -1)).left, ["nowPlaying*"], "leftmost zone start stays")

        // Dropping a pill on an exact place (editor drag and drop)
        T.eq(shape(L.movePillTo(bar, mediaPill, "right", 1)),
             { left: [], center: ["clock"], right: ["battery", "nowPlaying*", "network*+volume"] }, "drop into another zone at an index")
        T.eq(shape(L.movePillTo(bar, mediaPill, "left", 0)).left, ["nowPlaying*"], "dropping on its own place keeps the order")
        T.eq(shape(L.movePillTo(bar, mediaPill, "center", 99)).center, ["clock", "nowPlaying*"], "an index past the end appends")
        T.eq(shape(L.movePillTo(bar, mediaPill, "center", -3)).center, ["nowPlaying*", "clock"], "a negative index prepends")
        T.eq(shape(L.movePillTo(bar, mediaPill, "top", 0)), shape(bar), "unknown zone ignored")
        T.eq(shape(L.movePillTo(bar, "missing", "right", 0)), shape(bar), "unknown pill ignored")
        T.eq(shape(L.movePillTo(bar, bar.right[0].id, "right", 1)).right, ["network*+volume", "battery"], "reorder inside a zone")
        const beforeDrop = JSON.stringify(bar)
        L.movePillTo(bar, mediaPill, "right", 0)
        T.eq(JSON.stringify(bar), beforeDrop, "movePillTo returns a copy")

        // Removing
        bar = L.removeItem(bar, bar.left[0].id, 0)
        T.eq(shape(bar).left, [], "pill without items disappears")
        bar = L.removePill(bar, clockPill)
        T.eq(shape(bar).center, [], "remove pill")
        T.eq(L.findPill(bar, "missing"), null, "unknown pill")
        T.eq(L.findPill(bar, networkPill).zone, "right", "find pill")
        T.ok(L.barPillIds(L.addPill(L.addPill(bar, "left", "clock"), "left", "date")).every((id, index, all) => all.indexOf(id) === index), "new pill ids are unique")

        // What is left of the bar's geometry (BarLogic)
        T.eq([B.edge("bottom"), B.edge("left"), B.edge("right"), B.edge(undefined)],
             ["bottom", "left", "right", "top"], "all four edges, and an absent one is the top")
        T.eq([B.vertical("top"), B.vertical("bottom"), B.vertical("left"), B.vertical("right")],
             [false, false, true, true], "left and right run down the screen")
        T.eq([B.highlightRadius(12, 3, 26), B.highlightRadius(2, 3, 26), B.highlightRadius(40, 3, 26)], [9, 0, 13], "hover highlight concentric and capped")
        T.eq(B.highlightRadius(12, 3, 26, true), 13, "round cover: round highlight ends")

        // Separators between visible groups
        T.eq(B.separators([true, true, true]), [false, true, true], "between groups")
        T.eq(B.separators([false, true, false, true]), [false, false, false, true], "hidden groups skipped")
        T.eq(B.separators([false, false]), [false, false], "nothing visible")
        T.eq(B.separators(null), [], "no groups")

        // Segment padding and popup anchor
        const pads = { cover: 4, highlight: 3, icon: 8, text: 10 }
        T.eq(B.segmentPadding(false, false, false, pads), { start: 10, end: 10 }, "text item padding")
        T.eq(B.segmentPadding(false, false, true, pads), { start: 8, end: 8 }, "icon item padding")
        T.eq(B.segmentPadding(true, false, false, pads), { start: 1, end: 10 }, "cover at the start keeps the inset gap")
        T.eq(B.segmentPadding(true, true, true, pads), { start: 1, end: 1 }, "cover only")
        T.eq([B.anchorAlong(100, 40), B.anchorAlong(100.4, 41)], [120, 121], "popup centred on the item along the bar")

        // Beside a taskbar: the readouts it shows already leave the band's pills.
        const zone = [{ id: "a", items: [{ type: "clock" }, { type: "date" }] },
                      { id: "b", items: [{ type: "network" }, { type: "volume" }, { type: "battery" }] },
                      { id: "c", items: [{ type: "workspace" }] }]
        const kept = B.withoutTypes(zone, ["clock", "date", "network", "volume", "battery"])
        T.eq(kept.map(pill => [pill.id, pill.items.map(item => item.type)]), [["c", ["workspace"]]],
             "a pill of nothing but repeated readouts goes, the workspaces stay")
        T.eq(B.withoutTypes(zone, ["date"]).map(pill => pill.items.map(item => item.type)),
             [["clock"], ["network", "volume", "battery"], ["workspace"]], "a pill that keeps an item stays, without the rest")
        T.ok(B.withoutTypes(zone, []) === zone, "nothing to leave out: the very list")
        T.eq([B.withoutTypes(null, ["clock"]), B.withoutTypes([{ id: "x" }], ["clock"])], [[], []], "no list, or a pill without items")
        T.eq(zone[0].items.length, 2, "and the layout's own pills are not touched")
        T.finish("BarTest")
    }
}
