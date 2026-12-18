import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/display/DisplayLogic.js" as D

// The glue around the display and passthrough logic, as the services run it: what DisplayService and
// HyprlandService send to Hyprland for the lid, a layout on trial, a corrected scale, the XWayland
// announce, the passthrough and a span undone. Nothing reaches a compositor: the runner has none, and
// HyprCompat is kept asking, so every command waits in its queue, where it is read.
ShellRoot {
    id: root
    readonly property var sample: [
        { name: "eDP-1", description: "", make: "Sample", model: "Panel", width: 1920, height: 1200, refreshRate: 60, x: 0, y: 0, scale: 1,
          transform: 0, vrr: false, disabled: false, focused: true, availableModes: ["1920x1200@60.00Hz"] },
        { name: "DP-1", description: "Sample Monitor 27", make: "Sample", model: "27", width: 2560, height: 1440, refreshRate: 60,
          x: 1920, y: 0, scale: 1.6, transform: 0, vrr: false, disabled: false, focused: false,
          availableModes: ["2560x1440@60.00Hz", "2560x1440@59.95Hz"] }
    ]
    // The queue's text from `from` on, in the legacy dialect (the one read most easily).
    function sentSince(from) {
        return HyprCompat.queue.slice(from).map(item => item.kind === "batch"
            ? item.command.map(step => step.legacy).join(" ; ") : item.command.legacy).join("\n")
    }

    Component.onCompleted: {
        // Never settled: the probe keeps asking, and nothing leaves the queue.
        HyprCompat.probes = -100000
    }

    Timer {
        interval: 400
        running: true
        onTriggered: {
            T.ok(!HyprCompat.detected, "the commands stay queued")
            const live = D.parseMonitors(JSON.stringify(root.sample))
            DisplayService.monitors = live
            DisplayService.draft = live.slice()

            // ---- a scale Hyprland corrected -------------------------------------------
            DisplayService.setScale("DP-1", 1.5)
            T.ok(!DisplayService.dirty, "1.5 on 1440p is the 1.6 Hyprland runs: nothing to apply")
            DisplayService.setScale("DP-1", 1.25)
            T.ok(DisplayService.dirty, "another scale is")
            DisplayService.discard()

            // ---- what the draft takes ------------------------------------------------------
            DisplayService.setTransform("DP-1", 9)
            DisplayService.setVrr("DP-1", 3)
            DisplayService.setRefresh("DP-1", 75)
            T.ok(!DisplayService.dirty, "a transform, VRR mode or rate the monitor cannot take is refused")
            DisplayService.setTransform("DP-1", 5)
            T.eq(DisplayService.monitor("DP-1").transform, 5, "a flipped transform is taken")
            DisplayService.setRefresh("DP-1", "59.95")
            T.eq(DisplayService.monitor("DP-1").refresh, 59.95, "a rate of its mode is taken")
            DisplayService.setVrr("DP-1", 2)
            T.eq(DisplayService.monitor("DP-1").vrr, 2, "and a VRR mode")
            DisplayService.discard()

            // ---- the lid at the desk ------------------------------------------------------
            let mark = HyprCompat.queue.length
            DisplayService.setLidClosed(true)
            T.ok(DisplayService.lidClosed && DisplayService.lidRestore && DisplayService.lidRestore.name === "eDP-1",
                 "the lid shut beside another screen keeps the panel to bring back")
            T.ok(root.sentSince(mark).indexOf("keyword monitor eDP-1,disable") >= 0, "and switches it off: " + root.sentSince(mark))
            DisplayService.monitors = D.update(live, "eDP-1", { disabled: true })
            mark = HyprCompat.queue.length
            DisplayService.setLidClosed(false)
            const back = root.sentSince(mark)
            T.ok(/keyword monitor eDP-1,1920x1200@60\.00,/.test(back) && back.indexOf("eDP-1,disable") < 0,
                 "opening it switches it on again: " + back)
            T.eq(DisplayService.lidRestore, null, "and forgets it")
            DisplayService.monitors = live

            // ---- VRR as set ---------------------------------------------------------------
            DisplayService.vrrSet = ({})
            DisplayService.run([Object.assign({}, live[1], { vrr: 2 })])
            T.eq(DisplayService.vrrSet["DP-1"], { description: "Sample Monitor 27", vrr: 2 }, "the mode sent is kept")
            T.eq(D.withSetVrr(live, DisplayService.vrrSet)[1].vrr, 2, "and read back over the inactive flag")
            DisplayService.vrrSet = ({})

            // ---- a layout on trial --------------------------------------------------------
            DisplayService.savedLoaded = true
            DisplayService.saved = D.toSaved(D.update(live, "DP-1", { disabled: true }))
            DisplayService.draft = D.update(live, "DP-1", { x: 1930 })
            T.ok(DisplayService.apply(), "a layout goes on trial")
            T.ok(!DisplayService.announceToXWayland(), "no announce while it waits to be kept")
            mark = HyprCompat.queue.length
            DisplayService.applySavedIfNeeded()
            T.eq(root.sentSince(mark), "", "the saved layout is not sent over the trial")
            T.ok(DisplayService.savedWaiting, "but waits for its end")
            T.ok(DisplayService.revert(), "the trial ends")
            T.ok(!DisplayService.savedWaiting, "and the saved layout is asked for again")
            DisplayService.saved = null

            // ---- the XWayland announce ----------------------------------------------------
            T.ok(DisplayService.layoutPending, "the revert is on its way")
            T.ok(!DisplayService.announceToXWayland(), "no announce while a layout is on its way")

            // ---- the passthrough ----------------------------------------------------------
            HyprlandService.submap = "passthrough"
            T.ok(HyprlandService.passthrough, "Hyprland's submap says the keys are with a window")
            mark = HyprCompat.queue.length
            HyprlandService.setPassthrough(false)
            T.ok(root.sentSince(mark).indexOf("submap reset") >= 0, "giving them back resets the submap: " + root.sentSince(mark))
            HyprlandService.submap = ""
            T.ok(!HyprlandService.passthrough, "and the shell follows Hyprland's word")

            // ---- a span undone ----------------------------------------------------------------
            const session = { address: "0xabc", class: "Wfica", title: "Session", floating: true, at: [3840, 0], size: [7680, 2160] }
            HyprlandService.spannedAddress = "0xabc"
            HyprlandService.spannedBefore = { x: 100, y: 200, width: 1600, height: 900 }
            mark = HyprCompat.queue.length
            HyprlandService.spanFrom([session], "unspan")
            const unspanned = root.sentSince(mark)
            T.ok(unspanned.indexOf("resizewindowpixel exact 1600 900,address:0xabc") >= 0
                 && unspanned.indexOf("movewindowpixel exact 100 200,address:0xabc") >= 0,
                 "a session that floated before goes back to its size and place: " + unspanned)
            T.eq([HyprlandService.spannedAddress, HyprlandService.spannedBefore], ["", null], "and the span is forgotten")
            HyprlandService.spannedAddress = "0xabc"
            HyprlandService.spannedBefore = null
            mark = HyprCompat.queue.length
            HyprlandService.spanFrom([session], "unspan")
            T.eq(root.sentSince(mark), "togglefloating address:0xabc", "one the span floated goes back into the layout")

            T.finish("DisplayServiceTest")
        }
    }
}
