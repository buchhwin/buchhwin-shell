import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/appearance/AnimationLogic.js" as A
import "../../services/hypr/HyprAnimations.js" as H

// The floor that keeps a motion at ten frames however fast the speed setting
// is turned up. This is the test that would have caught the regression it was
// written for: the shell's durations enforced the rule themselves until the
// speed setting arrived and divided what they had already chosen.
ShellRoot {
    Component.onCompleted: {
        // ---- the pace ---------------------------------------------------

        T.eq([A.SPEED_MIN, A.SPEED_MAX], [0.5, 2], "the slider runs from half speed to double")
        T.eq([A.speed(1), A.speed(0.1), A.speed(9), A.speed("x"), A.speed(0)], [1, 0.5, 2, 1, 1],
             "a stored speed is clamped to the slider, nonsense is the designed pace")
        // The slider's 1 is the session's base pace (1.5x the designed
        // durations since 2026-10-13); the multiplier is clamped to the
        // slider's range at that pace.
        T.eq([A.pace(1), A.pace(2), A.pace(0.5), A.pace("x")], [1.5, 3, 0.75, 1.5], "1x on the slider plays at the base pace")
        T.eq([A.rate(3), A.rate(9), A.rate(0.1), A.rate(0)], [3, 3, 0.5, 1], "a multiplier stays inside the slider's range at that pace")
        T.eq(A.spring("standard", A.pace(1)).spring, Math.round(4.5 * 2.25 * 100) / 100, "the springs take the base pace too")

        // ---- the floor ---------------------------------------------------

        T.eq(A.FLOOR_MS, 100, "six frames at 60 Hz, in milliseconds")
        T.eq(A.FLOOR_SPEED, 1, "the same six frames in Hyprland's deciseconds")
        T.eq(A.travel(340, 1, true), 340, "1x leaves a panel alone")
        T.eq(A.travel(340, 2, true), 680, "half speed doubles the duration")
        // The regression the old four-fifths floor caused: from 1.25x up every
        // travelling motion stayed where it was, so the slider's top half only
        // reached hover tints. Now 2x is twice as fast.
        T.eq(A.travel(340, 1 / 2, true), 170, "2x halves a panel")
        T.eq(A.travel(200, 1 / 2, true), 100, "and a workspace switch, down to the six frames")
        T.eq(A.travel(150, 1 / 2, true), 100, "which hold below that")
        T.eq(A.travel(70, 1 / 2, true), 70, "a motion shorter than the floor is not lengthened by it")
        T.eq(A.travel(340, 0.6, false), 204, "Reduced keeps its short duration")
        T.eq(A.travel(340, 0, false), 0, "and Off is nothing at all")
        T.eq(A.travelSpeed(2.0, 1 / 2, true), 1, "a 2.0 leaf at 2x")
        T.eq(A.travelSpeed(1.5, 1 / 2, true), 1, "held at six frames")
        T.eq(A.travelSpeed(0.8, 1 / 2, true), 0.8, "a leaf already shorter keeps its base")
        T.eq(A.travelSpeed(2.0, 0.6, false), 1.2, "Reduced is exempt here too")

        // ---- springs -----------------------------------------------------

        // The speed setting scales a spring itself: stiffness by s², damping
        // by s, so the same motion plays s times as fast with the same
        // overshoot.
        const at1 = A.spring("standard", 1)
        const at2 = A.spring("standard", 2)
        T.eq([at1.spring, at1.damping, at1.mass], [4.5, 0.42, 1], "the standard spring at 1x")
        T.eq([at2.spring, at2.damping], [18, 0.84], "at 2x: four times as stiff, twice the damping")
        T.eq(A.spring("standard", 0.5).spring, 1.13, "at half speed a quarter as stiff")
        T.eq(A.spring("nonsense", 1), at1, "an unknown spring is the standard one")
        T.ok(A.spring("fast", 1).spring > at1.spring && A.spring("slow", 1).spring < at1.spring, "fast is stiffer, slow softer")
        T.ok(A.spring("slow", 2).damping <= 1, "damping never goes past critical")
        const scaled = A.scaleSpring({ name: "s", mass: 1, stiffness: 380, dampening: 34 }, 2)
        T.eq([scaled.stiffness, scaled.dampening], [1520, 68], "a Hyprland spring scaled the same way")
        // The damping ratio d / (2·√(k·m)) is what makes it the same motion.
        const ratio = curve => curve.dampening / (2 * Math.sqrt(curve.stiffness * curve.mass))
        T.ok(Math.abs(ratio(scaled) - ratio({ stiffness: 380, dampening: 34, mass: 1 })) < 0.001, "and keeps its damping ratio")

        // ---- and through the compositor's table ---------------------------

        const plain = H.entries("full")
        T.eq(JSON.stringify(plain), JSON.stringify(H.entries("full", 1)), "one argument and 1x are the same table")
        T.eq(plain.filter(e => e.leaf === "windows")[0].spring, "buchhwinSpatial", "windows move on a spatial spring")
        T.eq(plain.filter(e => e.leaf === "layers")[0].spring, "", "layers keep a timed curve")
        T.ok(plain.every(e => e.spring === "" || H.SPRINGS.some(c => c.name === e.spring)), "every spring a leaf names exists")
        T.eq(H.curves("full", 1).filter(c => c.name === "buchhwinSpatial")[0], { name: "buchhwinSpatial", mass: 1, stiffness: 380, dampening: 34 },
             "the springs at 1x are the configuration as written")
        T.eq(H.curves("full", 2).filter(c => c.name === "buchhwinSpatial")[0].stiffness, 1520, "at 2x they are stiffer")
        T.ok(H.curves("reduced", 1)[0].stiffness > H.curves("full", 1)[0].stiffness, "Reduced is quicker, springs too")
        T.ok(H.SPRINGS.every(c => c.dampening / (2 * Math.sqrt(c.stiffness * c.mass)) >= 0.85),
             "no spring rings: every damping ratio is 0.85 or more")

        // ---- the presets ---------------------------------------------------
        T.eq([A.preset("bouncy"), A.preset("ringing"), A.preset(undefined)], ["bouncy", "balanced", "balanced"], "an unknown preset is balanced")
        T.eq(A.spring("standard", 1, "balanced"), at1, "balanced is the table as written")
        T.eq(A.spring("standard", 1), A.spring("standard", 1, "balanced"), "and so is no preset at all")
        T.ok(A.spring("standard", 1, "bouncy").damping < at1.damping && A.spring("standard", 1, "snappy").spring > at1.spring,
             "bouncy is damped less, snappy is stiffer")
        T.eq(A.presetOf("smooth").lengths > 1 && A.presetOf("snappy").lengths < 1, true, "smooth takes longer, snappy less")
        // Round 20: the preset is the shell's panels'; the windows' springs
        // overshoot only under the Bouncy window style.
        const curveOf = (list, name) => list.find(c => c.name === name)
        T.eq(H.WINDOW_CURVES.map(name => curveOf(H.curves("full", 1, "bouncy"), name)), H.WINDOW_CURVES.map(name => curveOf(H.curves("full", 1), name)),
             "the bouncy preset leaves the windows' springs as written")
        const spatial = H.curves("full", 1, "balanced", { windows: "bouncy" }).filter(c => H.WINDOW_CURVES.indexOf(c.name) >= 0)
        T.ok(spatial.length === 2 && spatial.every(c => ratio(c) >= 0.55 && ratio(c) < 0.85), "the Bouncy window style overshoots and still settles (ratio 0.55-0.85)")
        T.eq(curveOf(H.curves("full", 1, "balanced", { windows: "bouncy" }), "buchhwinWorkspace"), curveOf(H.curves("full", 1), "buchhwinWorkspace"),
             "and leaves the workspace springs alone")
        // A workspace change is not the preset's (the user, 18.11.): its springs
        // stay as written under bouncy, and only the Bouncy workspace style
        // shapes them - under any preset.
        const named = (list, name) => list.find(c => c.name === name)
        const asWritten = H.curves("full", 1, "balanced")
        T.eq(H.WORKSPACE_CURVES.map(name => named(H.curves("full", 1, "bouncy"), name)), H.WORKSPACE_CURVES.map(name => named(asWritten, name)),
             "the bouncy preset leaves the workspace springs as written")
        T.eq(H.WORKSPACE_CURVES.map(name => named(H.curves("full", 1, "snappy", { workspaces: "slide" }), name)), H.WORKSPACE_CURVES.map(name => named(asWritten, name)),
             "and so does every other preset")
        const bouncyWorkspaces = H.curves("full", 1, "balanced", { workspaces: "bouncy" })
        T.ok(H.WORKSPACE_CURVES.every(name => ratio(named(bouncyWorkspaces, name)) >= 0.55 && ratio(named(bouncyWorkspaces, name)) < 0.85),
             "the Bouncy workspace style overshoots them under balanced")
        T.eq(named(bouncyWorkspaces, "buchhwinSpatial"), named(asWritten, "buchhwinSpatial"), "and leaves the windows' springs alone")
        T.eq(H.entries("full", 1, "bouncy", {}).find(e => e.leaf === "workspaces").spring, "buchhwinWorkspace", "workspaces move on their own spring")
        T.eq(H.entries("full", 1, "balanced", { workspaces: "bouncy" }).find(e => e.leaf === "workspaces").style, "slide", "a bouncy workspace change is a slide to Hyprland")
        T.eq([A.workspaceStyle("bouncy"), A.workspaceHyprStyle("bouncy"), A.workspaceHyprStyle("fade")], ["bouncy", "slide", "fade"], "the style and its Hyprland name")
        T.eq(H.entries("reduced", 1, "balanced", { workspaces: "bouncy" }).find(e => e.leaf === "workspaces").style, "fade", "Reduced still fades a bouncy workspace change")
        T.ok(H.curves("full", 1, "bouncy").filter(c => c.name.indexOf("Effects") >= 0).every(c => ratio(c) >= 0.99),
             "and its fades stay critically damped")
        T.ok(["snappy", "smooth"].every(name => H.curves("full", 1, name).every(c => ratio(c) >= 0.85)), "snappy and smooth never ring")
        T.eq(JSON.stringify(H.curves("full", 1, "balanced")), JSON.stringify(H.curves("full", 1)), "balanced leaves the compositor's springs as written")
        const styled = styles => H.entries("full", 1, "bouncy", styles)
        T.eq(styled({}).find(e => e.leaf === "windows").style, "popin 87%", "the bouncy preset pops a window in as balanced does")
        T.eq(H.entries("full", 1, "balanced", { windows: "bouncy" }).find(e => e.leaf === "windows").style, "popin 80%",
             "the Bouncy window style pops it in from further away")
        T.eq([A.windowStyle("bouncy"), A.windowHyprStyle("bouncy"), A.windowHyprStyle("popin"), A.windowHyprStyle("slide")],
             ["bouncy", "popin 80%", "popin 87%", "slide"], "the window style and its Hyprland name")
        T.eq(styled({ windows: "slide", workspaces: "slidefade" }).map(e => e.leaf === "windowsOut" || e.leaf === "workspaces" ? e.style : "").filter(s => s.length),
             ["slide", "slidefade"], "the window and workspace styles are the settings'")
        T.eq(styled({ workspaces: "fade" }).find(e => e.leaf === "specialWorkspace").style, "fade", "a fading workspace change fades the special one too")
        T.eq(H.entries("reduced", 1, "bouncy", { windows: "slide" }).find(e => e.leaf === "workspaces").style, "fade", "Reduced's own overrides win")
        T.eq(H.entries("full", 1, "smooth").find(e => e.leaf === "fadeIn").speed, Math.round(1.2 * 1.3 * 100) / 100, "smooth stretches the timed leaves")
        T.eq([A.windowStyle("gnomed"), A.windowStyle("x"), A.workspaceStyle("slidefade"), A.workspaceStyle("slidevert")],
             ["gnomed", "popin", "slidefade", "slide"], "styles Hyprland knows, and the defaults for anything else")
        T.eq(H.entries("full", 2).filter(e => e.leaf === "windows")[0].speed, 1, "the bezier stand-in at 2x")
        T.eq(H.entries("off", 2).every(e => e.enabled === false), true, "Off enables nothing")
        const borderangle = H.entries("full", 2).filter(e => e.leaf === "borderangle")[0]
        T.eq([borderangle.speed, borderangle.enabled], [1, false], "borderangle keeps its base and stays off")
        const tooShort = H.entries("full").filter(e => e.enabled && e.speed < A.FLOOR_SPEED)
        T.eq(tooShort.map(e => e.leaf), [], "no leaf that animates is under six frames at the designed pace")
        T.eq(H.entries("full").filter(e => e.leaf === "windows")[0].style, "popin 87%", "a window grows far enough to be seen")
        T.eq(H.entries("full").filter(e => e.leaf === "windowsOut")[0].style, "popin 87%", "and shrinks the same way")

        // ---- three modes, and what happens to the sessions that had four --

        T.eq(A.MODES, ["full", "reduced", "off"], "three modes")
        T.eq(A.mode("full"), "full", "a stored Full is Full")
        T.eq(A.mode("reduced"), "reduced", "Reduced survives")
        T.eq(A.mode("off"), "off", "so does Off")
        T.eq(A.mode("fast"), "full", "Fast was the default mode and becomes Full")
        T.eq(A.mode("normal"), "full", "and so does Normal")
        T.eq(A.mode("nonsense"), "full", "an unknown mode is Full, the way an unknown theme is dark")
        T.eq(A.mode(undefined), "full", "and so is none at all")

        // The compositor's plan lost a branch with Normal; Full is the table.
        T.eq(H.entries("full").filter(e => e.leaf === "windows")[0].speed, 2, "Full is the table as written")
        T.eq(H.entries("reduced").filter(e => e.leaf === "windows")[0].speed, 1.2, "Reduced is shorter")
        T.eq(H.pointerAnimated("full"), true, "a dragged window follows the pointer in Full")
        T.eq(H.pointerAnimated("reduced"), false, "and stops in Reduced, which no pace could say")

        // Reduced is "shorter, no movement" on the compositor too: workspaces
        // cross-fade, windows appear and go with their fade alone.
        const reduced = H.entries("reduced")
        const leafOf = (table, leaf) => table.filter(e => e.leaf === leaf)[0]
        T.eq(reduced.filter(e => e.enabled && /slide|popin/.test(e.style)).map(e => e.leaf), [], "nothing slides or zooms in Reduced")
        T.eq(["windows", "windowsOut", "windowsMove"].map(leaf => leafOf(reduced, leaf).enabled), [false, false, false],
             "windows neither zoom nor glide")
        T.eq([leafOf(reduced, "workspaces").style, leafOf(reduced, "specialWorkspace").style], ["fade", "fade"], "workspaces cross-fade")
        T.eq(leafOf(reduced, "workspaces").spring, "buchhwinEffects", "on the spring that does not overshoot")
        T.eq([leafOf(reduced, "fade").enabled, leafOf(reduced, "fadeIn").enabled, leafOf(reduced, "layers").enabled], [true, true, true],
             "the fades stay")
        T.ok(reduced.every(e => e.spring === "" || H.SPRINGS.some(c => c.name === e.spring)), "every spring Reduced names exists")
        T.eq([leafOf(H.entries("full"), "workspaces").style, leafOf(H.entries("full"), "windowsMove").enabled], ["slide", true],
             "Full is the table as written")

        T.finish("AnimationTest")
    }
}
