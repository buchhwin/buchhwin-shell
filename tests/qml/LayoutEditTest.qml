import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// How LayoutService changes the layout, pure: one desktop at a time. An edit
// copies the desktop it changes and the global surfaces, shares everything
// else with the config it started from, and checks only what it copied - and
// the result must be the very one a whole copy and a whole check give. Every
// part that did not change is the object it was, so a QML binding on the
// notch, the dock or another profile's bar is not told about it. Then the settings a profile
// switch writes: the migrations a stored state goes through, home paths and
// the defaults, and a value this version refuses.
ShellRoot {
    id: root
    FileView { id: buchhwinFile; path: Qt.resolvedUrl("../../config/builtin-profiles/buchhwin/profile.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: defaultFile; path: Qt.resolvedUrl("../../config/builtin-profiles/default/profile.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: templateFile; path: Qt.resolvedUrl("../../config/profiles/default.json").toString().replace("file://", ""); blockLoading: true }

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

    // What every edit did before: a whole copy, the callback, a whole check.
    function wholeEdit(config, profile, callback) {
        const next = JSON.parse(JSON.stringify(config))
        if (!next.profiles[profile]) next.profiles[profile] = { label: L.DEFAULT_PROFILE_LABEL, widgets: [], groups: [], screens: [] }
        callback(next.profiles[profile], next)
        return L.sanitize(next)
    }

    // A shipped profile's desktop with a widget on it, so an edit elsewhere
    // has a widget list to leave alone.
    function withWidget(data) {
        return Object.assign({}, L.desktopPart(data), { screens: ["DP-1"], widgets: [
            { id: "clock-DP-1", type: "clock", screen: "DP-1", anchorX: "right", x: 0.98, y: 0.02 }] })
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
                                        root.withWidget(buchhwin))
            }
        }))
        T.ok(config.profiles.buchhwin.bar.left.length > 0 && config.profiles.buchhwin.widgets.length === 1,
             "the fixture is a real layout: buchhwin's shipped desktop, with a widget")

        // ---- a check with the config it came from ---------------------------
        T.eq(json(L.sanitize(config, config)), json(L.sanitize(config)), "checked again with itself it is what a whole check gives")
        const same = L.sanitize(config, config)
        T.ok(same.notch === config.notch && same.dock === config.dock && same.lock === config.lock
             && same.profiles === config.profiles, "and every part is the object it was")
        const thawed = JSON.parse(JSON.stringify(config))
        T.eq(json(L.sanitize(thawed, config)), json(config), "a copy checked against the config is equal")
        const kept = L.sanitize(thawed, config)
        T.ok(kept.notch === config.notch && kept.profiles.buchhwin.bar === config.profiles.buchhwin.bar
             && kept.profiles["default"].state === config.profiles["default"].state,
             "and the parts that came out the same are the config's objects, not the copy's")
        T.eq(json(L.sanitize(root.freeze(JSON.parse(JSON.stringify(config))))), json(config),
             "a check does not change its input in place")

        // ---- one edit -------------------------------------------------------
        const edits = [
            ["a bar option", (mode, next) => { mode.bar = Object.assign({}, mode.bar, { edge: "bottom" }) }],
            ["a pill moved", (mode, next) => { mode.bar = L.movePill(mode.bar, mode.bar.left[0].id, 1) }],
            ["the desktop mode", (mode, next) => { mode.desktopMode = "notch" }],
            ["a widget moved", (mode, next) => { mode.widgets[0].x = 0.5 }],
            ["the notch", (mode, next) => { next.notch = L.defaultNotch() }],
            ["the dock", (mode, next) => { next.dock = L.dockPinAt(next.dock, "org.example.App", 0) }],
            ["the lock screen", (mode, next) => { next.lock = L.defaultLock() }],
            ["a marker", (mode, next) => { next.adopted = L.withAdopted(next, "testMarker") }],
            ["nothing at all", (mode, next) => {}]
        ]
        for (const entry of edits) {
            const made = L.edit(config, "buchhwin", entry[1])
            T.eq(json(made), json(root.wholeEdit(config, "buchhwin", entry[1])),
                 entry[0] + ": the result is the one a whole copy and a whole check give")
            T.ok(made.profiles["default"] === config.profiles["default"], entry[0] + ": the other profile is the object it was")
            T.ok(made.profiles.buchhwin.state === config.profiles.buchhwin.state, entry[0] + ": and so is the profile's state")
        }
        const barEdit = L.edit(config, "buchhwin", mode => { mode.bar = Object.assign({}, mode.bar, { edge: "bottom" }) })
        const before = config.profiles.buchhwin
        const after = barEdit.profiles.buchhwin
        T.ok(barEdit.notch === config.notch && barEdit.dock === config.dock && barEdit.lock === config.lock
             && barEdit.notchPresets === config.notchPresets && barEdit.adopted === config.adopted,
             "a bar edit leaves the notch, the dock, the lock screen, the presets and the markers the objects they were")
        T.ok(after.bar !== before.bar && after.bar.edge === "bottom", "the bar is new")
        T.ok(after.quick === before.quick && after.dashboard === before.dashboard && after.launcher === before.launcher
             && after.widgets === before.widgets && after.groups === before.groups,
             "and the desktop's other parts are the objects they were")
        const notchEdit = L.edit(config, "buchhwin", (mode, next) => { next.notch = L.defaultNotch() })
        T.ok(notchEdit.notch !== config.notch && notchEdit.profiles === config.profiles && notchEdit.dock === config.dock,
             "a notch edit is a new notch and nothing else")
        const nothing = L.edit(config, "buchhwin", () => {})
        T.ok(nothing.profiles === config.profiles && nothing.notch === config.notch, "an edit that changes nothing changes no part")
        // A profile that is not in the file yet.
        const plain = L.sanitize({ activeProfile: "default", profiles: { "default": { label: "Default" } } })
        const intoNew = mode => { mode.desktopMode = "pills" }
        T.eq(json(L.edit(plain, "default", intoNew)), json(root.wholeEdit(plain, "default", intoNew)),
             "a profile's desktop is changed in place by its first edit")
        T.eq(json(L.edit(plain, "other", intoNew)), json(root.wholeEdit(plain, "other", intoNew)),
             "and a profile not in the file is made by it")

        // ---- one desktop replaced, a state put back ---------------------------
        const desktop = JSON.parse(JSON.stringify(L.desktopPart(config.profiles.buchhwin)))
        desktop.desktopMode = "none"
        const replaced = L.withDesktop(config, "buchhwin", desktop)
        const whole = JSON.parse(JSON.stringify(config))
        Object.assign(whole.profiles.buchhwin, desktop)
        T.eq(json(replaced), json(L.sanitize(whole)), "a desktop replaced: what a whole check gives")
        T.ok(replaced.profiles["default"] === config.profiles["default"] && replaced.profiles.buchhwin.bar === config.profiles.buchhwin.bar
             && replaced.notch === config.notch, "with the rest the objects they were")
        const state = config.profiles["default"].state
        const entered = Object.assign({}, config, { activeProfile: "default" })
        T.eq(json(L.restoreStateLayout(entered, state, config)), json(L.restoreStateLayout(JSON.parse(JSON.stringify(entered)), state)),
             "a state put back: what a whole copy and a whole check give")
        T.ok(L.restoreStateLayout(entered, state, config).profiles === config.profiles, "with every profile the object it was")

        // ---- a desktop from the template -----------------------------------
        const template = JSON.parse(templateFile.text())
        const fresh = L.freshDesktop(template)
        T.eq([fresh.desktopMode, fresh.widgets, fresh.screens], ["notch", [], []],
             "a new desktop has the template's desktop mode, the notch, and no widgets")
        T.ok(template.widgets === undefined, "the template ships no widgets")
        T.eq(L.sanitizeDesktop(L.freshDesktop({ widgets: [] })).desktopMode, "notch", "a template without one: the notch")
        const barred = { desktopMode: "pills", bar: { left: [], center: [], right: [] } }
        T.ok(L.freshDesktop(barred).bar !== barred.bar && json(L.freshDesktop(barred).bar) === json(barred.bar),
             "a copy of the template's bar")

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

        // ---- screens that are none (LayoutLogic.realScreen) -----------------
        // Hyprland's FALLBACK output and the empty name of a monitor being
        // plugged in got widget sets of their own that stayed in layout.json.
        const junk = L.sanitizeDesktop({ screens: ["DP-1", "", "FALLBACK", "eDP-1"],
            widgets: [{ id: "clock-DP-1", type: "clock", screen: "DP-1" },
                      { id: "clock-", type: "clock", screen: "" },
                      { id: "clock-FALLBACK", type: "clock", screen: "FALLBACK" },
                      { id: "date-FALLBACK", type: "date", screen: "FALLBACK", group: "group-FALLBACK" },
                      { id: "any", type: "clock", screen: "*" }],
            groups: [{ id: "group-FALLBACK", screen: "FALLBACK", members: ["date-FALLBACK"] }] })
        T.eq(junk.screens, ["DP-1", "eDP-1"], "a stored FALLBACK or empty screen name goes")
        T.eq(junk.widgets.map(w => w.id), ["clock-DP-1", "any"], "and the widgets made for them, not those kept for any screen")
        T.eq(junk.groups, [], "and their groups")
        T.ok(L.realScreen("eDP-1") && !L.realScreen("FALLBACK") && !L.realScreen(""),
             "ensureScreens makes no set for them either")

        T.finish("LayoutEditTest")
    }
}
