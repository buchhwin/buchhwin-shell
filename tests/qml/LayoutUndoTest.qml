import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// What LayoutService.undo decides besides the config a step holds - pure, so
// it runs without the service: the profiles' stored states, the settings a
// step puts back, and what a step of one desktop and a step of the whole
// layout bring back. And a preset's description, which the sanitizer once
// cut short.
ShellRoot {
    id: root
    FileView { id: islandFile; path: Qt.resolvedUrl("../../config/notch-presets/island.json").toString().replace("file://", ""); blockLoading: true }

    function profile(state) {
        const entry = { label: "P", widgets: [], groups: [], screens: [] }
        if (state) entry.state = state
        return entry
    }

    Component.onCompleted: {
        // ---- where a step undoes (round 22) ---------------------------------
        {
            const desk = { label: "D", widgets: [], groups: [], screens: [], bar: { left: [] }, quick: [{ id: "q1" }] }
            const config = { activeProfile: "d", profiles: { d: desk }, notch: { collapsed: [] }, dock: {}, lock: {} }
            const notchNow = { "notch.shape": "notch", "desktop.quickWidth": 0 }
            const value = key => key === "dock.enabled" ? true : undefined
            const stepOf = change => JSON.stringify(Object.assign({ config: { notch: config.notch, dock: config.dock, lock: config.lock },
                desktop: { profile: "d", value: L.desktopPart(desk) }, notch: notchNow }, change))
            T.eq(L.undoPlaces(JSON.parse(stepOf({})), config, "d", notchNow, value), [], "a step that matches what is there undoes nothing")
            const quickStep = stepOf({ desktop: { profile: "d", value: Object.assign(L.desktopPart(desk), { quick: [] }) } })
            T.eq(L.undoPlaces(JSON.parse(quickStep), config, "d", notchNow, value), ["quick"], "a control center tile change is the quick place's")
            T.eq([L.undoesOnly([quickStep], "notch", config, "d", notchNow, value), L.undoesOnly([quickStep], "quick", config, "d", notchNow, value)],
                 [false, true], "so the notch's Undo leaves it, the control center's would take it")
            const notchStep = stepOf({ config: { notch: { collapsed: [{ id: "x" }] }, dock: {}, lock: {} },
                                       notch: { "notch.shape": "pill", "desktop.quickWidth": 0 } })
            T.ok(L.undoesOnly([quickStep, notchStep], "notch", config, "d", notchNow, value), "a notch layout and option step is the notch's")
            const lockStep = stepOf({ config: { notch: config.notch, dock: {}, lock: { cells: [] } } })
            T.eq(L.undoesOnly([lockStep], ["notch", "bar"], config, "d", notchNow, value), false, "a lock screen step is no Bar & notch step")
            const barStep = stepOf({ desktop: { profile: "d", value: Object.assign(L.desktopPart(desk), { bar: { left: [{ id: "p" }] } }) } })
            T.ok(L.undoesOnly([barStep], "bar", config, "d", notchNow, value), "a pill change is the bar's")
            T.eq(L.undoPlaces({ config: { profiles: {} } }, config, "d", notchNow, value), ["profiles"], "a profile step is the profiles'")
            T.eq(L.undoesOnly([], "notch", config, "d", notchNow, value), false, "an empty stack undoes nothing")
        }

        // ---- the profiles' states -------------------------------------------
        const mine = { settings: { appearance: { accent: "#123456" } }, notch: null, lock: null }
        const applied = { settings: { appearance: { accent: "#654321" } }, notch: null, lock: null }
        const now = { profiles: { "default": root.profile(applied), buchhwin: root.profile(null), work: root.profile(mine) } }

        // A step holds no states: each profile keeps the one it has now.
        let step = { profiles: { "default": root.profile(null), buchhwin: root.profile(null), work: root.profile(null) } }
        L.withUndoStates(step, now, null)
        T.eq(step.profiles["default"].state, applied, "a profile keeps the state it has now")
        T.eq("state" in step.profiles.buchhwin, false, "one without a state stays without")
        T.eq(step.profiles.work.state, mine, "and every other keeps its own")

        // Reset of a built-in profile not in use dropped its state and handed
        // it to the step: undone, it comes back with the desktop.
        step = { profiles: { "default": root.profile(null), buchhwin: root.profile(null) } }
        L.withUndoStates(step, now, { buchhwin: mine })
        T.eq(step.profiles.buchhwin.state, mine, "a state the step was handed comes back to a profile without one")
        T.eq(step.profiles["default"].state, applied, "and the others are the config's")

        // A state the profile has now wins over the one handed: what entering
        // it applied since is not taken back.
        step = { profiles: { work: root.profile(null) } }
        L.withUndoStates(step, now, { work: applied })
        T.eq(step.profiles.work.state, mine, "a profile with a state now keeps it")

        // A removal undone: the profile is not in the config any more.
        step = { profiles: { gone: root.profile(null), work: root.profile(null) } }
        L.withUndoStates(step, now, { gone: mine })
        T.eq(step.profiles.gone.state, mine, "a removed profile comes back with its state")
        step = { profiles: { gone: root.profile(null) } }
        L.withUndoStates(step, now, undefined)
        T.eq("state" in step.profiles.gone, false, "and without one when its step had none")
        T.eq(L.withUndoStates({}, now, null), {}, "a step without profiles is left alone")

        // ---- the settings a step puts back -----------------------------------
        // Every step carries the notch's options (undoKeys); a dock preset's
        // step also carries the dock.* options it changed. Undone, the
        // layout came back and the taskbar's options stayed: the old dock
        // stretched along the whole edge with a reserved zone.
        const keys = ["notch.reserve", "desktop.quickWidth"]
        const presetStep = { notch: { "notch.reserve": true, "desktop.quickWidth": 0, "notch.other": 1 },
                             settings: { "dock.visibility": "intellihide", "dock.span": "fit", "dock.iconSize": 48,
                                         "dock.margin": 8, "dock.enabled": false } }
        T.eq(L.undoSettings(presetStep, keys),
             { "notch.reserve": true, "desktop.quickWidth": 0, "dock.visibility": "intellihide", "dock.span": "fit",
               "dock.iconSize": 48, "dock.margin": 8, "dock.enabled": false },
             "a preset undone: the carried keys and the dock's options, the dock off again")
        T.eq(L.undoSettings({ notch: { "notch.reserve": false } }, keys), { "notch.reserve": false },
             "an ordinary step: only the carried keys - Settings > Dock since is not taken back")
        T.eq(L.undoSettings({ settings: { "dock.span": null } }, keys), {}, "nothing for a value that is not there")
        T.eq(L.undoSettings(null, keys), {}, "no step, nothing")

        // ---- what a step brings back ----------------------------------------
        // A step of one desktop holds the desktop of the profile in use and
        // the global surfaces; it is laid over the config at hand, whose other
        // profiles, states, presets and markers stay.
        const desktop = (desktopMode, gaps) => ({ widgets: [], groups: [], screens: ["eDP-1"], desktopMode: desktopMode,
                                                  bar: { gaps: gaps } })
        const current = { activeProfile: "p", notch: { n: "now" }, dock: { d: "now" }, lock: { l: "now" },
                          notchPresets: [{ id: "mine" }], adopted: ["m"],
                          profiles: { p: Object.assign({ label: "P", state: { s: 1 }, builtin: "default" }, desktop("pills", 13)),
                                      q: Object.assign({ label: "Q" }, desktop("notch", 2)) } }
        const editStep = { config: { notch: { n: "then" }, dock: { d: "then" }, lock: { l: "then" } },
                           desktop: { profile: "p", value: desktop("none", 3) } }
        const laid = L.undoTarget(editStep, current)
        T.eq([laid.notch, laid.dock, laid.lock], [{ n: "then" }, { d: "then" }, { l: "then" }],
             "a step of one desktop brings back the global surfaces it was taken with")
        T.eq([laid.profiles.p.desktopMode, laid.profiles.p.bar], ["none", { gaps: 3 }], "and the desktop it holds")
        T.eq([laid.profiles.p.label, laid.profiles.p.builtin], ["P", "default"], "over the profile's own label and id")
        T.ok(laid.profiles.q === current.profiles.q && laid.profiles.p.state === current.profiles.p.state
             && laid.notchPresets === current.notchPresets && laid.adopted === current.adopted,
             "every other profile, state, preset and marker is the config's")
        T.eq([current.profiles.p.desktopMode, current.notch.n], ["pills", "now"], "and the config at hand is not changed")
        const stray = L.undoTarget({ config: {}, desktop: { profile: "gone", value: desktop("none", 1) } }, current)
        T.eq(Object.keys(stray.profiles), ["p", "q"], "a desktop of a profile that has gone since brings nothing back")
        const wholeStep = { config: { profiles: { p: Object.assign({ label: "P" }, desktop("notch", 1)) } },
                            states: { p: { s: 2 } } }
        const whole = L.undoTarget(wholeStep, current)
        T.eq([Object.keys(whole.profiles), whole.profiles.p.desktopMode, whole.profiles.p.state, whole.notchPresets, whole.adopted],
             [["p"], "notch", { s: 1 }, [{ id: "mine" }], ["m"]],
             "a step of the profile level is the whole layout, with the states, presets and markers of the config at hand")

        // ---- a preset's description -----------------------------------------
        // Island's own text is 143 characters; the sanitizer cut it at 120.
        const islandData = JSON.parse(islandFile.text())
        const island = L.sanitizeNotchPreset(islandData, true)
        T.ok(islandData.description.length > 120, "Island's description is longer than the old limit")
        T.eq(island.description, islandData.description, "and the preset keeps all of it")
        const lengthy = L.sanitizeNotchPreset({ label: "Long", description: "x".repeat(1000) }, false)
        T.eq(lengthy.description.length, L.PRESET_DESCRIPTION_MAX, "a hand-edited one is still capped")
        T.eq(L.sanitizeNotchPreset({ label: "None" }, false).description, "", "and a missing one is empty")

        T.finish("LayoutUndoTest")
    }
}
