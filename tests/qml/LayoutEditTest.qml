import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// How LayoutService changes the layout, pure. A check against the config it
// started from shares every part that came out the same, and the dock
// replaced (a pin - the one change left since the layout editor went in round
// 26) is a new dock and nothing else - and the result must be the very one a
// whole copy and a whole check give. Every part that did not change is the
// object it was, so a QML binding on the notch or the quick panel is not told
// about it.
ShellRoot {
    id: root

    function json(value) { return JSON.stringify(value) }

    // Frozen all the way down: a check that changed its input in place would
    // fail silently on it and come out different from a check of a copy.
    function freeze(value) {
        if (value && typeof value === "object") {
            Object.freeze(value)
            for (const key of Object.keys(value)) root.freeze(value[key])
        }
        return value
    }

    Component.onCompleted: {
        const config = root.freeze(L.sanitize({
            configVersion: 5,
            quick: { quick: [{ id: "q1", items: [{ type: "wifi" }] }, { id: "q2", items: [{ type: "media", w: 2, h: 2 }] }] },
            dashboard: { dashboard: [{ id: "d1", items: [{ type: "calendar" }] }] },
            notch: { collapsed: [{ id: "n1", items: [{ type: "clock" }] }, { id: "n2", items: [{ type: "battery" }] }] },
            lock: { lock: [{ id: "l1", items: [{ type: "clock" }] }] },
            dock: { pins: ["@files", "org.example.Editor"] }
        }))
        T.ok(config.quick.quick.length > 1, "the fixture is a real layout")

        // ---- a check with the config it came from ---------------------------
        T.eq(json(L.sanitize(config, config)), json(L.sanitize(config)), "checked again with itself it is what a whole check gives")
        const same = L.sanitize(config, config)
        T.ok(same.notch === config.notch && same.dock === config.dock && same.lock === config.lock
             && same.quick === config.quick && same.dashboard === config.dashboard, "and every part is the object it was")
        const thawed = JSON.parse(JSON.stringify(config))
        T.eq(json(L.sanitize(thawed, config)), json(config), "a copy checked against the config is equal")
        const kept = L.sanitize(thawed, config)
        T.ok(kept.notch === config.notch && kept.quick === config.quick && kept.lock === config.lock,
             "and the parts that came out the same are the config's objects, not the copy's")
        T.eq(json(L.sanitize(root.freeze(JSON.parse(JSON.stringify(config))))), json(config),
             "a check does not change its input in place")

        // ---- the dock replaced ------------------------------------------------
        const pinned = L.dockPinAt(config.dock, "org.example.App", 0)
        const docked = L.withDock(config, pinned)
        const whole = JSON.parse(JSON.stringify(config))
        whole.dock = pinned
        T.eq(json(docked), json(L.sanitize(whole)), "the dock replaced: what a whole copy and a whole check give")
        T.ok(docked.dock !== config.dock && docked.dock.pins[0] === "org.example.App", "a new dock")
        T.ok(docked.quick === config.quick && docked.dashboard === config.dashboard && docked.notch === config.notch
             && docked.lock === config.lock, "and the tiles, the cards, the notch and the lock screen the objects they were")
        const undocked = L.withDock(config, config.dock)
        T.ok(undocked.dock === config.dock && undocked.quick === config.quick, "the dock it had changes no part")

        // ---- what a layout holds ------------------------------------------------
        T.eq(Object.keys(L.sanitize({ widgets: [{ type: "clock" }], groups: [], screens: ["DP-1"], desktopMode: "pills", bar: {} })).sort(),
             ["configVersion", "dashboard", "dock", "lock", "notch", "quick"],
             "the five surfaces - since round 26 no widgets, no desktop mode and no bar")

        T.finish("LayoutEditTest")
    }
}
