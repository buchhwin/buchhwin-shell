pragma Singleton
import Quickshell
import QtQuick
import "hypr/ScreenEffectsLogic.js" as Logic
import "lock/LockLogic.js" as LockLogic

// The screen zoom (Super and + / - / 0): Hyprland's cursor:zoom_factor set at run time through
// HyprCompat. Not stored, as a magnifier's is not: a shell starts at 100 % (a compositor
// still zoomed from before a restart comes back with Super+0 or a step out). Made by the first
// key or panel that asks; the compositor renders scaled only while zoomed.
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

    // A config reload puts every option back to the files' values (no zoom): it is sent again,
    // so what the shell says is on is on.
    Connections {
        target: HyprlandService
        function onConfigReloaded() {
            if (root.zoomed) root.sendZoom()
        }
    }
}
