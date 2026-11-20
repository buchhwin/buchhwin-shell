import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../services/dock/DockLogic.js" as DockLogic

// A small layer surface of its own for a `live` widget or group
// (WidgetRegistry): one that changes every few seconds would redraw the whole
// wallpaper surface each time (DesktopWidgets). It sits below windows, so it
// is visible on the desktop and never blocks clicks elsewhere.
//
// Its size is not its content's. A live reading changes width with what it
// reads - the active window's title on every focus change, a CPU figure
// going from 9 to 10 % - and a layer surface that resizes while it is drawn
// shows a frame or two of its old buffer in the wrong place, and Hyprland's
// layer animation stretches it (testing.md pitfall 213). So it is sized as
// the dock is (DockLogic.surfaceLength): larger at once, in whole steps,
// smaller only while it is hidden; the slot sits inside it on the side it is
// anchored to, so the surface's own place does not move with the reading,
// and the input mask is the slot, so the rest takes no clicks.
PanelWindow {
    id: window
    required property var screenModel
    required property string placementId

    // A reading changes by a few pixels at a time; a step absorbs that and
    // costs only a little transparent room.
    readonly property int surfaceStep: 64
    property real surfaceWidth: 0
    property real surfaceHeight: 0
    // What the surface is sized from, each a plain value so a change to any
    // of them asks again: the slot's size, whether it is drawn, the screen.
    readonly property real needWidth: slot.implicitWidth
    readonly property real needHeight: slot.implicitHeight
    readonly property bool drawn: slot.shown
    readonly property real roomWidth: screenModel ? screenModel.width : 0
    readonly property real roomHeight: screenModel ? screenModel.height : 0
    function sizeSurface() {
        const shrink = !drawn
        const nextW = DockLogic.surfaceLength(needWidth, surfaceWidth, roomWidth, surfaceStep, shrink, 0)
        const nextH = DockLogic.surfaceLength(needHeight, surfaceHeight, roomHeight, surfaceStep, shrink, 0)
        if (nextW !== surfaceWidth) surfaceWidth = nextW
        if (nextH !== surfaceHeight) surfaceHeight = nextH
    }
    onNeedWidthChanged: sizeSurface()
    onNeedHeightChanged: sizeSurface()
    onDrawnChanged: sizeSurface()
    onRoomWidthChanged: sizeSurface()
    onRoomHeightChanged: sizeSurface()
    Component.onCompleted: sizeSurface()

    // Where the surface sits: the slot's place (WidgetSlot.placementPosition,
    // which keeps it on the screen) widened from the side it is anchored to -
    // a right-anchored reading grows to the left, so the surface's left edge
    // stays put while the slot moves inside it.
    readonly property real slotX: slot.placementPosition ? slot.placementPosition.x : 0
    readonly property real slotY: slot.placementPosition ? slot.placementPosition.y : 0
    readonly property real surfaceX: {
        const spare = Math.max(0, surfaceWidth - slot.implicitWidth)
        const anchor = slot.item ? slot.item.anchorX : "left"
        const wanted = anchor === "right" ? slotX - spare : anchor === "center" ? slotX - spare / 2 : slotX
        const room = screenModel ? screenModel.width - surfaceWidth : 0
        return Math.round(Math.max(0, Math.min(wanted, room)))
    }
    readonly property real surfaceY: Math.round(Math.max(0, Math.min(slotY, screenModel ? screenModel.height - surfaceHeight : 0)))

    screen: screenModel
    visible: slot.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: Math.max(1, surfaceWidth)
    implicitHeight: Math.max(1, surfaceHeight)
    anchors { top: true; left: true }
    margins { left: window.surfaceX; top: window.surfaceY }
    mask: Region { item: slot }
    WlrLayershell.namespace: "buchhwin-widget"
    WlrLayershell.layer: WlrLayer.Bottom

    WidgetSlot {
        id: slot
        x: window.slotX - window.surfaceX
        y: window.slotY - window.surfaceY
        screenModel: window.screenModel
        placementId: window.placementId
    }
}
