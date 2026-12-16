import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/hypr/ScreenEffectsLogic.js" as E
import "../../services/hypr/HyprCommands.js" as H

// The screen zoom's steps
// (ScreenEffectsLogic), and what they become as compositor options.
ShellRoot {
    Component.onCompleted: {
        // Zoom: a ladder, the same way in and out.
        T.eq(E.zoomStep(1, 1), 1.25, "the first step in is 125 %")
        T.eq(E.zoomStep(1.25, 1), 1.5, "then 150 %")
        T.eq(E.zoomStep(2, -1), 1.5, "a step out goes back the same way")
        T.eq(E.zoomStep(1, -1), 1, "out from 100 % stays at 100 %")
        T.eq(E.zoomStep(8, 1), 8, "in at the top stays at the top")
        T.eq(E.zoomStep(1.7, 1), 2, "between two rungs, in goes to the next one up")
        T.eq(E.zoomStep(1.7, -1), 1.5, "and out to the next one down")
        T.eq(E.zoomStep(2, 0), 2, "no direction is no step")
        let factor = 1
        for (let i = 0; i < 3; ++i) factor = E.zoomStep(factor, 1)
        for (let i = 0; i < 3; ++i) factor = E.zoomStep(factor, -1)
        T.eq(factor, 1, "three in and three out land where they started")
        T.eq([E.clampZoom("x"), E.clampZoom(0.5), E.clampZoom(20), E.clampZoom(2.345)], [1, 1, 8, 2.35],
             "a factor from IPC is held to 1-8")
        T.eq([E.zoomActive(1), E.zoomActive(1.25)], [false, true], "zoomed above 100 %")
        T.eq([E.zoomNeedsSend(1, 1), E.zoomNeedsSend(2, 1), E.zoomNeedsSend(1, 2), E.zoomNeedsSend(2, 2), E.zoomNeedsSend(2, 2.001)],
             [true, true, true, false, false],
             "a change is sent, and 100 % always: a shell restarted while zoomed still has its way back")
        T.eq([E.zoomLabel(1), E.zoomLabel(2), E.zoomLabel(1.25)], ["Off", "2×", "1.25×"], "what the OSD says")
        T.eq(E.zoomOptions(3), { "cursor:zoom_factor": 3 }, "Hyprland's option")
        const zoom = H.options(E.zoomOptions(2))
        T.eq([zoom.legacy, zoom.lua], ["keyword cursor:zoom_factor 2", "hl.config({ cursor = { zoom_factor = 2 } })"],
             "the option in both dialects")

        T.finish("ScreenEffectsTest")
    }
}
