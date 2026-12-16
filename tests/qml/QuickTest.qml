import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L
import "../../services/quick/QuickLogic.js" as Q

// The control center's tiles: the model behind them and their catalogue. The
// tiles sit on the same zone -> pill -> item shape as the dock, with one zone
// and one tile per pill. Which tiles a profile shows is fixed since round 26:
// the panel's arrange mode (moving, adding, removing, sizing) is gone.
ShellRoot {
    function types(quick) { return L.quickTypes(quick) }

    Component.onCompleted: {
        // ---- defaults ------------------------------------------------------
        const fresh = L.defaultQuick()
        // The built-in Default profile's tiles (round 26; BuiltinProfileTest
        // holds the two together): the switches two by two, then the bars and
        // the player across the panel.
        T.eq(types(fresh), ["wifi", "dnd", "bluetooth", "battery", "audio", "brightness", "media"],
             "in the built-in Default profile's order")
        T.ok(types(fresh).every(type => Q.isKnown(type)), "every default tile is in the catalogue")
        T.eq(fresh.quick.map(pill => pill.items.length), types(fresh).map(() => 1), "one tile per pill")

        // ---- reading a file back --------------------------------------------
        T.eq(types(L.sanitizeQuick(null)), types(fresh), "no list at all falls back to the defaults")
        T.eq(types(L.sanitizeQuick({ quick: [] })), types(fresh), "an empty list falls back too")
        const two = L.sanitizeQuick({ quick: [
            { id: "a", items: [{ type: "wifi" }] },
            { id: "b", items: [{ type: "media" }] }
        ] })
        T.eq(types(two), ["wifi", "media"], "a short list is kept as it is")
        const smuggled = L.sanitizeQuick({ quick: [{ id: "a", items: [{ type: "wifi" }, { type: "media" }] }] })
        T.eq(types(smuggled), ["wifi"], "a pill with two tiles keeps the first, not both")
        const clash = L.sanitizeQuick({ quick: [
            { id: "same", items: [{ type: "wifi" }] },
            { id: "same", items: [{ type: "media" }] }
        ] })
        T.ok(clash.quick[0].id !== clash.quick[1].id, "two tiles never share an id")
        T.eq(types(L.sanitizeQuick({ quick: [{ id: "a", items: [] }, { id: "b", items: [{ type: "dnd" }] }] })),
             ["dnd"], "a pill without a tile is dropped")

        // Reading never touches what it was given.
        const drives = { quick: [{ id: "d", items: [{ type: "drives", w: 1, h: 1 }] }] }
        L.sanitizeQuick(drives)
        T.eq(drives.quick[0].items[0].w, 1, "the original list is never changed")

        // ---- the catalogue ---------------------------------------------------
        T.eq(Q.label("wifi"), "Wi-Fi", "a tile has a name")
        T.eq(Q.label("nonsense"), "nonsense", "an unknown type is its own name")
        T.eq(Q.isKnown("drives"), true, "the drives tile is known")
        T.eq(Q.isKnown("nonsense"), false, "and nonsense is not")
        T.eq([Q.size("brightness"), Q.size("wifi")], [{ w: 2, h: 2 }, { w: 1, h: 2 }],
             "where a tile starts in the grid: the whole row or half of it")
        T.eq(["fingerprint", "battery", "audio", "media"].map(type => Q.size(type).h), [2, 2, 2, 2],
             "every tile starts at one height")
        T.eq(Q.size("nothing"), { w: 1, h: 2 }, "an unknown type starts as a plain tile")
        // The stored tiles carry it.
        const first = L.quickItems(L.defaultQuick())[0]
        T.eq([first.w, first.h], [1, 2], "a default tile is stored with its size")
        T.eq(L.quickItems(L.sanitizeQuick({ quick: [{ id: "w", items: [{ type: "wifi", w: 99, h: 99 }] }] }))[0].h, 6,
             "a stored size is never past the grid")
        // The catalogue's floor holds for the file: a drives tile written one
        // column wide loads at its two.
        const flat = L.quickItems(L.sanitizeQuick({ quick: [{ id: "d", items: [{ type: "drives", w: 1, h: 1 }] },
                                                             { id: "m", items: [{ type: "media", w: 1, h: 1 }] }] }))
        T.eq(flat.map(item => [item.w, item.h]), [[2, 1], [1, 2]], "a file below the floor is raised to it on load")

        // ---- the one-shot markers -------------------------------------------
        // They live in the layout file, with the data they guard. The tiles'
        // marker used to live in settings.json while the sizes lived here, so
        // restoring one file without the other reset every hand-set size.
        const plain = L.sanitize(null)
        T.eq(plain.adopted, [], "a fresh file has run nothing")
        T.ok(!L.hasAdopted(plain, "quickSizes"), "and says so")
        const marked = L.sanitize(Object.assign({}, plain, { adopted: L.withAdopted(plain, "quickSizes") }))
        T.ok(L.hasAdopted(marked, "quickSizes"), "a marker survives being written and read back")
        T.eq(L.withAdopted(marked, "quickSizes"), ["quickSizes"], "marking twice marks once")
        T.eq(L.sanitize({ adopted: ["quickSizes", 7, ""] }).adopted, ["quickSizes"],
             "anything that is not a name is dropped")

        // A desktop widget a stored list carries stays: the layout library
        // cannot see the registry, so it cannot tell it from a typo.
        T.eq(types(L.sanitizeQuick({ quick: [{ id: "c", items: [{ type: "cpu" }] }] })), ["cpu"],
             "a widget on the panel is kept")

        // ---- what the tiles ask of the services ------------------------------
        T.eq(Q.watches(["wifi"], true), { fingerprint: false }, "no reader is asked without its tile")
        T.eq(Q.watches(["fingerprint"], true), { fingerprint: true }, "the fingerprint tile has the reader read")
        T.eq(Q.watches(["fingerprint"], false), { fingerprint: false }, "nothing while the overview is not shown")
        T.eq(Q.watches(undefined, true), { fingerprint: false }, "no tiles known")

        // ---- what a tile draws at its size -----------------------------------
        T.eq(Q.audioParts("small", 3), { tabs: false, device: true }, "a one-column audio tile of three rows has its device")
        T.eq(Q.audioParts("small", 2), { tabs: false, device: false }, "two rows: the volume and the way to the page")
        T.eq(Q.audioParts("wide", 2), { tabs: false, device: false }, "wide and short: the same")
        T.eq(Q.audioParts("tall", 5), { tabs: true, device: true }, "tall: tabs, device and volume")
        T.eq(Q.audioParts("large", 3), { tabs: true, device: true }, "large: the same")

        // ---- the header's way to Settings and Escape --------------------------
        T.eq(["network", "bluetooth", "audio", "power", "dnd", "drives", "tray"].map(Q.settingsPage),
             ["network", "bluetooth", "audio", "power", "notifications", "desktop", "installed"],
             "each detail page has the Settings page that belongs to it")
        T.eq(["drives", "tray", "network"].map(Q.settingsSection), ["Drives", "Apps at login", ""], "and the section there, where it is not the page's top")
        T.eq(Q.settingsPage(""), "", "the overview leaves Settings where it was")
        T.eq(Q.settingsPage("constructor"), "", "an unknown page too, inherited names included")
        T.eq(Q.pageAfterEscape("network"), "", "Escape on a detail page goes back to the overview")
        T.eq(Q.pageAfterEscape(""), null, "and on the overview it is not the page's to take")

        T.finish("QuickTest")
    }
}
