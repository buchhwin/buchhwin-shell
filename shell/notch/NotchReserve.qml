import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.theme
import qs.services
import "../../services/notch/NotchLogic.js" as Logic

// The notch's band at the top of a screen while it stands off the top centre, so the
// windows stay below it. At home the notch keeps its band itself; off home it is anchored
// at the top left to be moved by its margin, and a surface anchored to a corner keeps no
// exclusive zone. So this one, one pixel, nothing drawn, no input, keeps it - and exists
// only on a screen whose notch is off home with "Reserve space" on (2 threads and 1.7 MB
// per such screen).
Variants {
    model: {
        if (!LayoutService.loaded || !NotchService.reserve) return []
        return Quickshell.screens.filter(screen => NotchService.reservesOffHome(screen.name))
    }

    PanelWindow {
        id: window
        required property var modelData
        // The band the notch keeps at home, to the pixel, so moving it along the top does
        // not move a single window.
        readonly property int zone: Logic.reserveHeight("notch", NotchService.bodyHeight,
                                                        Metrics.notchPillMargin, SettingsService.gapsOut)
        // A mapped layer surface keeps the zone it was mapped with.
        property bool remapping: false
        onZoneChanged: if (visible) { remapping = true; remapTimer.restart() }
        Timer { id: remapTimer; interval: Animations.notchHoverDelay; onTriggered: window.remapping = false }

        screen: modelData
        visible: !remapping
        color: "transparent"
        anchors.top: true
        implicitWidth: 1
        implicitHeight: 1
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: zone
        WlrLayershell.namespace: "buchhwin-notch-reserve"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}
    }
}
