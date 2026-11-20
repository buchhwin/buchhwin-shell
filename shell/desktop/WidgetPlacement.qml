import Quickshell
import Quickshell.Wayland
import QtQuick

// A small layer surface of its own for a `live` widget or group
// (WidgetRegistry): one that changes every few seconds would redraw the whole
// wallpaper surface each time (DesktopWidgets). It sits below windows, so it
// is visible on the desktop and never blocks clicks elsewhere.
PanelWindow {
    id: window
    required property var screenModel
    required property string placementId

    screen: screenModel
    visible: slot.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: slot.implicitWidth
    implicitHeight: slot.implicitHeight
    anchors { top: true; left: true }
    margins { left: slot.placementPosition ? slot.placementPosition.x : 0; top: slot.placementPosition ? slot.placementPosition.y : 0 }
    WlrLayershell.namespace: "buchhwin-widget"
    WlrLayershell.layer: WlrLayer.Bottom

    WidgetSlot {
        id: slot
        screenModel: window.screenModel
        placementId: window.placementId
    }
}
