import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.theme
import qs.services

// The one scrim behind every panel, on its own surface below them all, so a
// handover between two panels does not flicker through two separate fades.
PanelWindow {
    id: scrim

    // The open panel decides how deep it is; on a handover only the colour
    // changes under a scrim already at full strength.
    property color tint: PanelService.scrimColor

    // Not for Alt+Tab: the switcher draws its own scrim after its show delay,
    // so a quick Alt+Tab does not flash.
    readonly property bool forSwitcher: PanelService.active === "switcher"

    screen: PanelService.screen
    // Mapped only while a panel wants it or its dim fades out: a full-screen
    // buffer costs VRAM and a render thread.
    visible: (PanelService.scrimHeld || level > 0) && !remapping
    // Hyprland hides Top surfaces mapped before a window goes fullscreen, so
    // the scrim maps itself again when that happens under an open panel.
    property bool remapping: false
    Connections {
        target: PanelService
        function onScrimOverFullscreenChanged() {
            // Not drawn yet: it is being mapped right now, after the fade.
            if (!scrim.visible || !scrim.armed) return
            scrim.remapping = true
            Qt.callLater(() => { scrim.remapping = false })
        }
    }
    onVisibleChanged: if (!visible && !remapping) armed = false
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.namespace: "buchhwin-scrim"
    // Top, not Overlay: inside one layer a client cannot choose the order, so
    // only a lower layer keeps this under every panel.
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Panels are only as big as their card, so the click beside one lands
    // here; the layer rule `order = 1` keeps this under the bar, notch and dock.
    readonly property bool catching: PanelService.active.length > 0 && PanelService.outsideCloses && !forSwitcher
    mask: catching ? null : noInput
    Region { id: noInput }
    MouseArea {
        anchors.fill: parent
        enabled: scrim.catching
        acceptedButtons: Qt.AllButtons
        onClicked: PanelService.close()
    }

    // Not Hyprland's dim_around: that is plain black, pops under no_anim and
    // takes no click.
    readonly property bool dimming: PanelService.scrimDims
    // Set on the first drawn frame, so the fade is not over before it shows;
    // also with motion off, as the fullscreen remap asks for it.
    property bool armed: false
    FrameAnimation {
        running: scrim.visible && !scrim.armed
        onTriggered: scrim.armed = true
    }
    // A PanelWindow has no opacity of its own; the rectangle carries this.
    property real level: (PanelService.scrimWanted && dimming && !forSwitcher && (armed || !Animations.enabled)) ? 1 : 0
    Behavior on level {
        enabled: Animations.enabled
        NumberAnimation {
            duration: PanelService.scrimWanted ? Animations.popupOpen : Animations.popupClose
            easing.type: PanelService.scrimWanted ? Animations.easingEnter : Animations.easingExit
        }
    }

    Rectangle {
        anchors.fill: parent
        color: scrim.tint
        opacity: scrim.level
    }
}
