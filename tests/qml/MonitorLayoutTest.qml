import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/display/DisplayLogic.js" as D
import "../../services/display/MonitorLayoutLogic.js" as P

// Mirrors in the monitor layout (Settings > Displays' "Mirror") and how a
// layout reaches Hyprland (MonitorLayoutLogic). Invented descriptions
// throughout.
ShellRoot {
    // A laptop at a meeting room's projector, as `hyprctl -j monitors all`
    // reports it: the panel at 0,0 and the projector right of it.
    readonly property var room: [
        { id: 0, name: "eDP-1", description: "Sample Panel 14", width: 1920, height: 1200, refreshRate: 60, x: 0, y: 0, scale: 1,
          mirrorOf: "none", focused: true, availableModes: ["1920x1200@60.00Hz"] },
        { id: 1, name: "HDMI-A-1", description: "Sample Beamer", width: 1920, height: 1080, refreshRate: 60, x: 1920, y: 0, scale: 1,
          mirrorOf: "none", availableModes: ["1920x1080@60.00Hz", "1280x720@60.00Hz"] }
    ]

    Component.onCompleted: {
        const live = D.parseMonitors(JSON.stringify(room))
        T.eq(live.map(m => m.mirror), ["", ""], "a monitor of its own mirrors nothing")

        // ---- Reading a mirror ------------------------------------------------
        // Hyprland 0.56 names the source by its id; older builds by name.
        const byId = D.parseMonitors(JSON.stringify([room[0], Object.assign({}, room[1], { mirrorOf: "0", x: 0, y: 0 })]))
        T.eq(byId.find(m => m.name === "HDMI-A-1").mirror, "eDP-1", "mirrorOf as the source's id")
        const byName = D.parseMonitors(JSON.stringify([room[0], Object.assign({}, room[1], { mirrorOf: "eDP-1" })]))
        T.eq(byName.find(m => m.name === "HDMI-A-1").mirror, "eDP-1", "mirrorOf as the source's name")
        T.eq(D.parseMonitors(JSON.stringify([Object.assign({}, room[1], { mirrorOf: "1" })]))[0].mirror, "", "never a mirror of itself")
        T.eq(D.parseMonitors(JSON.stringify([Object.assign({}, room[1], { mirrorOf: "7" })]))[0].mirror, "", "a source nobody lists is none")
        T.eq(D.parseMonitors(JSON.stringify([Object.assign({}, room[1], { mirrorOf: undefined })]))[0].mirror, "", "no field at all is none")
        const mirrored = byId

        // ---- A mirror has no place of its own -----------------------------------
        const beamer = mirrored.find(m => m.name === "HDMI-A-1")
        T.ok(D.isMirror(beamer) && !D.shown(beamer) && D.shown(mirrored[0]), "a mirror is on but not shown in the layout")
        T.eq(D.ruleFor(beamer), "HDMI-A-1,1920x1080@60.00,mirror,eDP-1,1,transform,0,vrr,0", "a mirror's rule has no position")
        T.ok(!D.changed(mirrored, D.update(mirrored, "HDMI-A-1", { x: 1920 })), "so a mirror read back at its source's place is no change")
        T.ok(D.changed(live, mirrored), "becoming a mirror is one")
        T.ok(!D.overlapping(mirrored), "standing on its source is no overlap")
        T.eq(D.shownCount(mirrored), 1, "one screen with a place")
        T.eq(D.normalize(D.update(mirrored, "eDP-1", { x: 100 })).map(m => [m.name, m.x]), [["eDP-1", 0], ["HDMI-A-1", 0]],
             "normalising moves the screens, a mirror keeps its own place")
        T.eq(D.spread(mirrored).map(m => [m.x, m.y]), [[0, 0], [0, 0]], "spread leaves a mirror where it is")
        T.eq(D.placeApart(mirrored, "eDP-1", 0, 0), { x: 0, y: 0 }, "and nothing is pushed out of a mirror")
        T.eq(D.snap(D.update(mirrored, "HDMI-A-1", { x: 1950 }), "eDP-1", 30, 0, 40), { x: 30, y: 0 }, "nor snapped to its edges")
        T.eq(D.mirrorChoices(mirrored, "HDMI-A-1"), ["eDP-1"], "a mirror's source can be any other screen of its own")
        T.eq(D.mirrorChoices(mirrored, "eDP-1"), [], "but never a mirror")
        T.eq(D.mirrorChoices(D.update(live, "HDMI-A-1", { disabled: true }), "eDP-1"), [], "nor a screen that is off")

        // A mirror whose source went (off, gone, a mirror itself) is a screen
        // of its own again, at the end of the layout where its place is taken.
        T.ok(D.settleMirrors(mirrored) === mirrored, "a sound layout comes back as the very same list")
        const sourceOff = D.settleMirrors(D.update(mirrored, "eDP-1", { disabled: true }))
        T.eq(sourceOff.find(m => m.name === "HDMI-A-1").mirror, "", "the source off: the mirror is a screen again")
        const orphan = D.settleMirrors(D.update(mirrored, "HDMI-A-1", { mirror: "DP-9", x: 0, y: 0 }))
        T.eq(orphan.map(m => [m.name, m.mirror, m.x, m.y]), [["eDP-1", "", 0, 0], ["HDMI-A-1", "", 1920, 0]],
             "a source nobody lists: on its own, moved out of the panel to the end of the layout")
        const chain = D.settleMirrors(D.update(D.update(mirrored, "eDP-1", { mirror: "HDMI-A-1" }), "HDMI-A-1", { mirror: "eDP-1" }))
        T.eq(chain.filter(D.isMirror).length, 0, "two that mirror each other are both screens again")
        T.ok(!D.overlapping(chain), "and nothing overlaps afterwards")

        // ---- Saved: Settings > Displays' Keep --------------------------------
        const kept = D.toSaved(mirrored)
        T.eq([kept.monitors["HDMI-A-1"].mirror, kept.monitors["HDMI-A-1"].mirrorDescription], ["eDP-1", "Sample Panel 14"],
             "a mirror is kept with its source's name and description")
        T.eq([kept.monitors["eDP-1"].mirror, kept.monitors["eDP-1"].mirrorDescription], [undefined, undefined],
             "an entry of its own is written as it always was")
        T.eq(Object.keys(D.toSaved(live).monitors["eDP-1"]).sort(),
             ["description", "disabled", "height", "refresh", "scale", "transform", "vrr", "width", "x", "y"], "the same keys as ever")
        const again = D.applySaved(live, kept, "eDP-1")
        T.eq(again.map(m => [m.name, m.mirror]), [["eDP-1", ""], ["HDMI-A-1", "eDP-1"]], "plugged in again, the projector mirrors the panel")
        const renamed = D.parseMonitors(JSON.stringify([Object.assign({}, room[0], { name: "eDP-2" }), room[1]]))
        T.eq(D.applySaved(renamed, kept).find(m => m.name === "HDMI-A-1").mirror, "eDP-2", "the source is found by its description")
        const strangerPanel = D.parseMonitors(JSON.stringify([Object.assign({}, room[0], { description: "Sample Panel 16" }), room[1]]))
        T.eq(D.applySaved(strangerPanel, kept).find(m => m.name === "HDMI-A-1").mirror, "",
             "another screen under the source's name is not the source")
        const keptOff = D.toSaved(D.update(mirrored, "eDP-1", { disabled: true }))
        keptOff.monitors["eDP-1"].lidOpen = true
        const sourceKeptOff = D.applySaved(live, keptOff, "eDP-1")
        T.eq(sourceKeptOff.find(m => m.name === "HDMI-A-1").mirror, "", "the source kept off: no mirror")
        T.ok(!D.overlapping(sourceKeptOff), "and the projector stands clear")
        T.eq(D.applySaved(mirrored, D.toSaved(live), "eDP-1").find(m => m.name === "HDMI-A-1").mirror, "",
             "a file of screens of their own ends a mirror the live state has")
        T.eq(D.repairSaved(kept, D.applySaved(mirrored, kept, "eDP-1"), "eDP-1"), null, "a kept mirror needs no repair")
        const keptOwnPlace = D.toSaved(D.update(mirrored, "HDMI-A-1", { x: 1920 }))
        T.eq(D.repairSaved(keptOwnPlace, mirrored, "eDP-1"), null,
             "a mirror read at its source's place does not overwrite its own in the file")
        T.eq(D.kept(null, mirrored, "eDP-1", false, null).monitors["HDMI-A-1"].mirror, "eDP-1", "Keep writes the mirror")

        // ---- The saved layout and the lid ---------------------------------------
        T.eq(D.savedTarget(live, null, "eDP-1", false, true), null, "no file, lid open: nothing")
        const shut = D.savedTarget(mirrored, null, "eDP-1", true, true)
        T.eq(shut.target.map(m => [m.name, m.disabled, m.mirror]), [["eDP-1", true, ""], ["HDMI-A-1", false, ""]],
             "the lid takes the source: the projector is a screen of its own")

        // ---- A screen back in the layout ---------------------------------------
        const offAway = D.update(live, "HDMI-A-1", { disabled: true, x: 5000 })
        T.eq(P.placeBack(D.update(offAway, "HDMI-A-1", { disabled: false }), ["HDMI-A-1"]).find(m => m.name === "HDMI-A-1").x, 5000,
             "a free place is kept")
        T.eq(P.placeBack(D.update(live, "HDMI-A-1", { x: 0 }), ["HDMI-A-1"]).find(m => m.name === "HDMI-A-1").x, 1920,
             "a place that is taken: at the end")
        T.eq(P.placeBack(live, []), live, "nothing named, nothing moved")

        // ---- The rule Hyprland gets -----------------------------------------
        const rule = P.monitorCommand(beamer)
        T.eq(rule.legacy, "keyword monitor HDMI-A-1,1920x1080@60.00,auto,1,transform,0,vrr,0,mirror,eDP-1", "a mirror in the conf dialect")
        T.eq(rule.lua, "hl.monitor({ output = \"HDMI-A-1\", mode = \"1920x1080@60.00\", position = \"auto\", scale = 1, transform = 0, vrr = 0, disabled = false, mirror = \"eDP-1\" })",
             "and in the Lua dialect")
        T.eq(rule.legacyEmpty, [], "nothing to send empty")
        T.eq(P.monitorCommand(live[1]).legacy, "keyword monitor HDMI-A-1,1920x1080@60.00,1920x0,1,transform,0,vrr,0",
             "a screen of its own: the rule as ever")
        T.eq(P.monitorCommand(Object.assign({}, beamer, { disabled: true })).legacy, "keyword monitor HDMI-A-1,disable", "a mirror switched off is off")
        T.throwsError(() => P.monitorCommand(Object.assign({}, beamer, { mirror: "eDP-1; exec x" })), "a source that is no connector name is refused")

        // ---- One request per layout, in each dialect --------------------------
        const both = P.layoutCommand([live[0], beamer])
        T.eq(both.legacy, "keyword monitor eDP-1,1920x1200@60.00,0x0,1,transform,0,vrr,0"
             + " ; r/keyword monitor HDMI-A-1,1920x1080@60.00,auto,1,transform,0,vrr,0,mirror,eDP-1",
             "conf: one batch, the last keyword with the refresh flag (Hyprland applies monitor rules before its next frame)")
        T.eq(both.lua.split("\n").length, 2, "Lua: one hl.monitor per monitor, in one eval")
        T.ok(both.lua.split("\n").every(line => line.indexOf("disabled = false") > 0), "each says it is on")
        T.eq(both.lua.split("\n")[0].indexOf("mirror = \"\"") > 0, true, "and a screen of its own says it mirrors nothing")
        T.eq(both.legacyEmpty, [], "nothing to send empty")
        T.eq(P.confCommand([Object.assign({}, live[0], { disabled: true })]), "r/keyword monitor eDP-1,disable", "one monitor: the flag on it")
        T.eq(P.luaCommand([Object.assign({}, live[0], { disabled: true })]), "hl.monitor({ output = \"eDP-1\", disabled = true })", "off in Lua")
        T.eq([P.confCommand([]), P.luaCommand(null)], ["", ""], "nothing to send")

        // ---- The steps Hyprland can take ---------------------------------------
        const off = (list, name) => D.update(list, name, { disabled: true })
        const panelOff = off(live, "eDP-1"), beamerOff = off(live, "HDMI-A-1")
        T.eq(P.steps(live, panelOff), [panelOff], "a screen going off with another staying: one step")
        T.eq(P.steps(panelOff, live), [live], "a screen coming on beside one that stays: one step")
        const swap = P.steps(beamerOff, panelOff)
        T.eq(swap.length, 2, "laptop only to external only: two steps")
        T.eq(swap[0].map(m => [m.name, m.disabled]), [["HDMI-A-1", false]], "the projector on first, alone")
        T.eq(swap[1], panelOff, "then the whole layout")
        const dupFromExternal = P.steps(panelOff, mirrored)
        T.eq(dupFromExternal.map(part => part.map(m => m.name)), [["eDP-1"], ["eDP-1", "HDMI-A-1"]],
             "external only to duplicate: the source on before anything mirrors it")
        T.eq(P.steps(mirrored, panelOff).map(part => part.length), [1, 2], "duplicate to external only: the copy a screen first")
        T.eq(P.steps(live, mirrored), [mirrored], "a mirror of a screen that is on: one step")
        T.eq(P.steps(live, D.update(panelOff, "HDMI-A-1", { disabled: true })), [], "every screen off is never sent")
        const fallback = [{ name: "FALLBACK", width: 1920, height: 1080, refresh: 60, x: 0, y: 0, scale: 1, transform: 0, vrr: 0, disabled: false, mirror: "" }]
        T.eq(P.steps(panelOff.concat(fallback), off(off(live, "HDMI-A-1"), "eDP-1").concat(fallback)), [],
             "nor every real screen off beside Hyprland's stand-in")
        const crowded = P.steps(D.update(beamerOff, "HDMI-A-1", { x: 0 }), D.update(panelOff, "HDMI-A-1", { x: 0 }))
        T.eq(crowded[0][0].x, 1920, "a screen coming on where one still stands waits at the end of the layout")
        T.ok(P.cameUp(live, ["HDMI-A-1"]) && !P.cameUp(beamerOff, ["HDMI-A-1"]) && !P.cameUp(mirrored, ["HDMI-A-1"]),
             "the first step is in once the screens it brought up are on and shown")
        T.eq(P.leaving(live, mirrored), ["HDMI-A-1"], "the screens a layout makes a mirror")
        T.eq(P.leaving(mirrored, mirrored), [], "not one that mirrors already")
        T.eq([P.leaving(live, panelOff), P.leaving(live, beamerOff)], [["eDP-1"], ["HDMI-A-1"]], "and the ones it switches off")
        T.eq([P.leaving(panelOff, panelOff), P.leaving(panelOff, live), P.leaving(mirrored, live)], [[], [], []],
             "not one that is off already, nor one that comes on or stops mirroring")
        T.eq(P.leaving(beamerOff, panelOff), ["eDP-1"], "laptop only to external only: the panel leaves, the projector comes")
        T.eq([P.leaving(live, null), P.leaving(null, panelOff)], [[], []], "nothing known, nothing leaves")

        // ---- Hyprland's one pass ---------------------------------------------------
        // A layout in one pass, each monitor switched as it comes (in any order, so
        // there can be a moment with no screen on); a mirror is set only where its
        // source is on before the pass, and moved onto its source.
        const hypr = (before, part) => {
            const result = before.map(monitor => {
                const rule = part.find(entry => entry.name === monitor.name)
                if (!rule) return monitor
                if (rule.disabled) return Object.assign({}, monitor, { disabled: true, mirror: "" })
                if (D.isMirror(rule)) {
                    const source = before.find(other => other.name === rule.mirror)
                    if (!D.shown(source)) return Object.assign({}, monitor, { disabled: false, mirror: "", lost: true })
                    return Object.assign({}, monitor, { disabled: false, mirror: rule.mirror, x: source.x, y: source.y })
                }
                return Object.assign({}, monitor, { disabled: false, mirror: "", x: rule.x, y: rule.y })
            })
            const staying = before.some(monitor => D.shown(monitor) && D.shown(result.find(other => other.name === monitor.name)))
            const rising = result.some(monitor => D.shown(monitor) && !D.shown(before.find(other => other.name === monitor.name)))
            return { list: result, gap: (rising && !staying) || !result.some(D.shown), lost: result.some(monitor => monitor.lost === true) }
        }
        // Without the steps, the two switches that brought the trouble.
        T.ok(hypr(beamerOff, panelOff).gap, "one pass from laptop only to external only has a moment without a screen")
        T.ok(hypr(panelOff, mirrored).lost, "one pass from external only to duplicate mirrors a source that is not on yet")
        // The lid shut on a mirrored panel: the copy becomes a screen of its
        // own first, then the panel goes off (DisplayService.setLidClosed).
        T.eq(P.steps(mirrored, shut.target).map(part => part.map(m => m.name)), [["HDMI-A-1"], ["eDP-1", "HDMI-A-1"]],
             "in two steps")
        // What the steps are for: each part through Hyprland's one pass in turn, no
        // moment without a screen and no mirror of a source that is not on.
        const walk = (from, to) => {
            let list = from
            const trouble = []
            P.steps(from, to).forEach((part, index) => {
                const pass = hypr(list, part)
                if (pass.gap) trouble.push("part " + index + " leaves no screen on")
                if (pass.lost) trouble.push("part " + index + " mirrors a source that is not on")
                list = pass.list.map(monitor => { const kept = Object.assign({}, monitor); delete kept.lost; return kept })
            })
            return trouble
        }
        T.eq([walk(beamerOff, panelOff), walk(panelOff, mirrored), walk(mirrored, panelOff), walk(mirrored, shut.target),
              walk(live, mirrored), walk(panelOff, live), walk(live, panelOff)], [[], [], [], [], [], [], []],
             "the steps of each switch go through Hyprland's pass without a gap or a lost mirror")

        // ---- Which monitors are connected -----------------------------------
        T.eq(P.setKey(live), P.setKey(D.update(live, "eDP-1", { disabled: true })), "on or off is the same set")
        T.ok(P.setKey(live) !== P.setKey([live[0]]), "a monitor taken away is another set")
        T.ok(P.setKey(live) !== P.setKey(strangerPanel), "another screen on the same connector is another set")
        T.eq(P.mirrorNames(mirrored), ["HDMI-A-1"], "the mirrors by name")
        T.eq(P.mirrorNames(D.update(mirrored, "HDMI-A-1", { disabled: true })), [], "a mirror switched off mirrors nothing")
        T.eq(P.mirrorNames(null), [], "nothing known")

        T.finish("MonitorLayoutTest")
    }
}
