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

    // The pill bar went in round 26 and the layout editor's operations on
    // its zones with it; the zones of pills stay, for the dock
    // (LayoutLogic.sanitizeZones), and so do the pieces of its geometry the
    // dock and the notch's band use (BarLogic).
    Component.onCompleted: {
        // Sanitizing: the three zones and nothing else
        T.eq(shape(L.sanitizeZones(undefined)), { left: [], center: [], right: [] }, "nothing stored: three empty zones")
        T.eq(Object.keys(L.sanitizeZones({ reserve: true, style: "bar", edge: "left", screens: ["X"] })).sort(),
             ["center", "left", "right"], "anything but the zones is dropped")
        const dirty = L.sanitizeZones({
            left: [{ id: "a", items: [{ type: "clock", display: "huge", options: { x: 1, bad: {} } }, { type: "" }] }, { id: "a", items: [{ type: "date" }] }, { items: [] }, null],
            center: "nope" })
        T.eq(shape(dirty), { left: ["clock", "date"], center: [], right: [] }, "invalid pills and items dropped")
        T.ok(dirty.left[0].id !== dirty.left[1].id, "duplicate pill ids renamed")
        T.eq(dirty.left[0].items[0], { type: "clock", display: "full", size: "small", w: 1, h: 1, options: { x: 1 } }, "item sanitized")
        T.eq([L.sanitizeZones({ left: [{ id: "a", items: [{ type: "clock", w: 2, h: 3 }] }] }).left[0].items[0].w,
              L.sanitizeZones({ left: [{ id: "a", items: [{ type: "clock", w: 2, h: 3 }] }] }).left[0].items[0].h], [2, 3],
             "a stored grid size survives")
        T.eq([L.sanitizeZones({ left: [{ id: "a", items: [{ type: "clock", w: 99, h: 99 }] }] }).left[0].items[0].w,
              L.sanitizeZones({ left: [{ id: "a", items: [{ type: "clock", w: 99, h: 99 }] }] }).left[0].items[0].h], [4, 6],
             "and a size no grid has room for is clamped")
        T.eq(L.sanitizeZones({ left: [{ id: "m", items: [{ type: "nowPlaying", display: "expanded" }] }] }).left[0].items[0].display, "expanded", "expanded display kept")
        T.eq(shape(L.sanitizeZones({ left: [], center: [], right: [] })), { left: [], center: [], right: [] }, "an emptied set stays empty")

        // A profile keeps neither a desktop mode nor a bar (v5, round 26).
        const read = L.desktopOf(L.sanitize({ profiles: { work: { widgets: [], groups: [], desktopMode: "pills",
            bar: { left: [{ id: "x", items: [{ type: "battery" }] }], center: [], right: [] } } } }), "work")
        T.ok(read.desktopMode === undefined && read.bar === undefined, "a stored desktop mode and bar are dropped as the layout is read")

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
