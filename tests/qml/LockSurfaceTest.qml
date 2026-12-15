import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/lock/LockCatalogue.js" as C
import "../../services/LayoutLogic.js" as L

ShellRoot {
    Component.onCompleted: {
        const types = lock => L.lockTypes(lock)
        const sizes = lock => L.lockItems(lock).map(item => [item.w, item.h])

        // ---- the catalogue ------------------------------------------------
        T.ok(C.catalogue.every(item => item.type && item.label && item.icon),
             "every entry has a type, a name and a glyph")
        T.ok(C.catalogue.every(item => item.w <= L.GRID_MAX_W && item.h <= L.GRID_MAX_H),
             "no entry starts outside the grid")
        T.ok(C.catalogue.every(item => item.w >= C.minSize(item.type).w
                                       && item.h >= C.minSize(item.type).h),
             "nor below its own floor - a start size that is clamped is not a start size")
        T.eq(C.label("clock"), "Time", "a known type is named")
        T.eq(C.label("nothing at all"), "nothing at all", "an unknown one says what it was asked")
        T.eq(C.icon("nothing at all"), "", "and carries no glyph")
        T.eq(C.size("nothing at all"), { w: 1, h: 1 }, "and starts at one step")
        T.eq(C.isKnown("media"), true, "the player is in the catalogue")
        T.eq(C.isKnown("password"), false,
             "the login block is not: nothing interactive is")
        T.eq(C.minSize("clock"), { w: 2, h: 2 }, "rolling digits name a floor")
        T.eq(C.minSize("date"), { w: 1, h: 1 }, "a line of text does not")

        // ---- the surface ---------------------------------------------------
        const d = L.defaultLock()
        T.eq(types(d), ["clock", "date"], "what a fresh lock screen carries (no player: it is added by hand)")
        T.ok(L.lockItems(d).every(item => item.id.indexOf("lock-") === 0), "its ids are its own")
        T.eq(sizes(d), [[2, 5], [2, 1]], "and each starts at its catalogue size")
        T.eq(types(L.sanitizeLock(null)), types(d), "a missing surface is the default one")
        T.eq(types(L.sanitizeLock({ lock: [] })), types(d), "and so is an empty one")

        // One item per pill, like the other two tile surfaces.
        const smuggled = L.sanitizeLock({ lock: [{ id: "lock-1", items: [
            { type: "clock", display: "full", size: "small", w: 2, h: 2, options: {} },
            { type: "date", display: "full", size: "small", w: 1, h: 1, options: {} }] }] })
        T.eq(types(smuggled), ["clock"], "a second item in one pill is dropped, not shown twice")

        // ---- reading a stored list (fixed since round 26) --------------------
        const stored = items => L.sanitizeLock({ lock: items.map((item, index) => ({ id: "lock-" + index, items: [item] })) })
        T.eq(sizes(stored([{ type: "clock", w: 99, h: 99 }])), [[4, 6]], "a cell is never past the grid")
        T.eq(sizes(stored([{ type: "clock", w: 1, h: 1 }])), [[2, 2]], "and never below its own floor")
        const before = JSON.stringify(d)
        L.sanitizeLock(d)
        T.eq(JSON.stringify(d), before, "reading never touches the input")

        // ---- it lives beside the others, and never in them -------------------
        const config = L.sanitize({ configVersion: 4, profiles: { default: {} } })
        const mode = L.desktopOf(config, "default")
        T.ok(config.lock !== undefined && config.notch !== undefined,
             "the lock screen sits outside the profiles, next to the notch")
        T.eq(mode.lock, undefined, "and not inside a profile's desktop")
        T.eq(types(config.lock), types(d), "a file without one gets the default, with no migration")
        const ids = L.lockItems(config.lock).map(item => item.id)
            .concat(L.notchItems(config.notch, "expanded").map(item => item.id))
            .concat(L.quickItems(mode.quick).map(item => item.id))
            .concat(L.dashboardItems(mode.dashboard).map(item => item.id))
        T.eq(ids.length, new Set(ids).size, "and no surface's ids collide with another's")

        T.finish("LockSurfaceTest")
    }
}
