pragma Singleton
import Quickshell
import QtQuick
import "hypr/ScreenEffectsLogic.js" as Logic
import "lock/LockLogic.js" as LockLogic

// The screen zoom (Super and + / - / 0): a compositor option set at run
// time, Hyprland's cursor:zoom_factor, through HyprCompat in the dialect of
// the session. It is not stored, as a magnifier's is not: a shell starts at
// 100 % (a compositor still zoomed from before a restart comes back with
// Super+0 or a step out).
//
// Nothing here runs until it is used: the service is made by the first key
// or panel that asks for it, and the compositor renders scaled only while it
// is zoomed.
Singleton {
    id: root

    readonly property bool lockProcess: LockLogic.lockProcess(Quickshell)
    property real zoom: 1
    readonly property bool zoomed: Logic.zoomActive(zoom)
    readonly property string zoomLabel: Logic.zoomLabel(zoom)


    // ---- Zoom ---------------------------------------------------------------
    // One step in (`direction` > 0) or out, and the factor it lands on.
    function zoomBy(direction) {
        setZoom(Logic.zoomStep(zoom, direction))
        return zoom
    }
    function setZoom(factor) {
        const next = Logic.clampZoom(factor)
        if (!Logic.zoomNeedsSend(zoom, next)) return
        zoom = next
        sendZoom()
    }
    function resetZoom() { setZoom(1) }
    function sendZoom() {
        if (!lockProcess) HyprCompat.setOptions(Logic.zoomOptions(zoom))
    }

    // A config reload (a save in Settings > Shortcuts, an edit under hypr/)
    // puts every option back to the files' values: no zoom. It is sent
    // again, so what the shell says is on is on.
    Connections {
        target: HyprlandService
        function onConfigReloaded() {
            if (root.zoomed) root.sendZoom()
        }
    }
}
