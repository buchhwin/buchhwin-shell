import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// How LayoutService changes the layout, pure. A check against the config it
// started from shares every part that came out the same, and the dock
// replaced (a pin, a preset, its undo - the one change left beside the
// profile level since the layout editor went in round 26) is a new dock and
// nothing else - and the result must be the very one a whole copy and a
// whole check give. Every part that did not change is the object it was, so
// a QML binding on the notch or a profile's quick panel is not told about
// it. Then the settings a profile switch writes: the migrations a stored
// state goes through, home paths and the defaults, and a value this version
// refuses.
ShellRoot {
    id: root
    FileView { id: buchhwinFile; path: Qt.resolvedUrl("../../config/builtin-profiles/buchhwin/profile.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: defaultFile; path: Qt.resolvedUrl("../../config/builtin-profiles/default/profile.json").toString().replace("file://", ""); blockLoading: true }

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
        const buchhwin = JSON.parse(buchhwinFile.text())
        const shippedDefault = JSON.parse(defaultFile.text())
        const config = root.freeze(L.sanitize({
            activeProfile: "buchhwin",
            notch: buchhwin.notch, lock: buchhwin.lock,
            profiles: {
                "default": Object.assign({ label: "Default", builtin: "default",
                             state: { settings: shippedDefault.settings, notch: shippedDefault.notch, lock: shippedDefault.lock } },
                                         L.desktopPart(shippedDefault)),
                buchhwin: Object.assign({ label: "buchhwin", builtin: "buchhwin",
                            state: { settings: buchhwin.settings, notch: buchhwin.notch, lock: buchhwin.lock } },
                                        L.desktopPart(buchhwin))
            }
        }))
        T.ok(config.profiles.buchhwin.quick.quick.length > 1, "the fixture is a real layout: buchhwin's shipped desktop")

        // ---- a check with the config it came from ---------------------------
        T.eq(json(L.sanitize(config, config)), json(L.sanitize(config)), "checked again with itself it is what a whole check gives")
        const same = L.sanitize(config, config)
        T.ok(same.notch === config.notch && same.dock === config.dock && same.lock === config.lock
             && same.profiles === config.profiles, "and every part is the object it was")
        const thawed = JSON.parse(JSON.stringify(config))
        T.eq(json(L.sanitize(thawed, config)), json(config), "a copy checked against the config is equal")
        const kept = L.sanitize(thawed, config)
        T.ok(kept.notch === config.notch && kept.profiles.buchhwin.quick === config.profiles.buchhwin.quick
             && kept.profiles["default"].state === config.profiles["default"].state,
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
        T.ok(docked.profiles === config.profiles && docked.notch === config.notch && docked.lock === config.lock
             && docked.adopted === config.adopted, "and the profiles, the notch, the lock screen and the markers the objects they were")
        const undocked = L.withDock(config, config.dock)
        T.ok(undocked.dock === config.dock && undocked.profiles === config.profiles, "the dock it had changes no part")

        // ---- a state put back -------------------------------------------------
        const state = config.profiles["default"].state
        const entered = Object.assign({}, config, { activeProfile: "default" })
        T.eq(json(L.restoreStateLayout(entered, state, config)), json(L.restoreStateLayout(JSON.parse(JSON.stringify(entered)), state)),
             "a state put back: what a whole copy and a whole check give")
        T.ok(L.restoreStateLayout(entered, state, config).profiles === config.profiles, "with every profile the object it was")

        // ---- a new desktop -----------------------------------------------------
        T.eq(Object.keys(L.emptyDesktop()).sort(), ["dashboard", "quick"],
             "a new desktop is the control center and the dashboard - since round 26 no widgets, no desktop mode and no bar")
        T.eq(Object.keys(L.sanitizeDesktop({ widgets: [{ type: "clock" }], groups: [], screens: ["DP-1"], desktopMode: "pills", bar: {} })).sort(),
             ["dashboard", "quick"], "nor does a check give it one")

        // ---- the settings a switch writes -----------------------------------
        const migrated = L.migrateSettings({ notch: { expandOnHover: false }, appearance: { animationMode: "reduced" } })
        T.eq([migrated.notch.hoverMode, migrated.notch.expandOnHover, migrated.appearance.animationMode],
             ["click", undefined, "reduced"], "a state from before a migration is migrated like settings.json")
        const defaults = { wallpaper: { path: "", folder: "", slideshowFolder: "~/Pictures/Slideshow" },
                           notch: { hoverMode: "hover", openDelay: 120 }, power: { lowBatteryLevel: 10 } }
        const leaves = L.profileLeaves(L.migrateSettings({ wallpaper: { path: "~/Pictures/a.png", slideshowFolder: "/home/u/Pictures/Slideshow" },
                                                           notch: { expandOnHover: false } }), defaults, "/home/u")
        T.eq(leaves["wallpaper.slideshowFolder"], "~/Pictures/Slideshow",
             "a stored home path that is the default once expanded is the default")
        T.eq(leaves["wallpaper.path"], "/home/u/Pictures/a.png", "any other home path is expanded as before")
        T.eq([leaves["wallpaper.folder"], leaves["notch.openDelay"]], ["", 120], "what the state does not name is the default")
        T.eq(leaves["notch.hoverMode"], "click", "and the migrated value is the state's")
        T.eq(Object.keys(leaves).filter(path => path.indexOf("power.") === 0), [], "a migration's machine settings stay out")
        T.eq(L.profileLeaves({}, defaults, "/home/u")["wallpaper.slideshowFolder"], "~/Pictures/Slideshow",
             "the default folder is not expanded on its way in")

        const known = { "notch.hoverMode": "hover", "notch.openDelay": 120, "wallpaper.slideshowFolder": "~/Pictures/Slideshow" }
        const allowed = { "notch.hoverMode": ["hover", "click", "off"] }
        const now = { "notch.hoverMode": "click", "notch.openDelay": 300, "wallpaper.slideshowFolder": "~/Pictures/Slideshow" }
        T.eq(L.knownSettings({ "notch.hoverMode": "bogus", "notch.openDelay": "slow", "wallpaper.slideshowFolder": "~/Pictures/Slideshow",
                               "unknown.key": 1 },
                             path => known[path], allowed, path => now[path]),
             { "notch.hoverMode": "hover", "notch.openDelay": 120 },
             "a refused value is the default, not the setting of the profile left; an equal one and an unknown key are left out")
        T.eq(L.knownSettings({ "notch.hoverMode": "off" }, path => known[path], allowed, path => now[path]),
             { "notch.hoverMode": "off" }, "an accepted one is written as it is")

        T.finish("LayoutEditTest")
    }
}
