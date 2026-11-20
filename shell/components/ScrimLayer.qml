import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.theme
import qs.services

// The one scrim behind every panel.
//
// It used to belong to each panel: every `ShellPanel` drew its own
// full-screen rectangle and faded it with its own open and close. That works
// while one panel is on screen at a time, and **two are** whenever one hands
// over to another - the event editor over the dashboard, a Wi-Fi dialog over
// the control center. Then there are two scrims, fading on two different
// clocks (a close is 240 ms, an open 340) and separated by the round trip a
// new layer surface needs before it can draw at all. What reaches the screen
// is a flicker.
//
// Measured on a nested session with every duration stretched four times,
// sampling a corner of the screen well away from any card, 101 of 255 being
// one scrim and 129 being none:
//
//   each panel fades its own              101 → 107   the two fades do not add up
//   both hold theirs at full              101 →  79   two scrims, visibly darker
//   the one going out drops it at once    101 → 126   no scrim at all for a frame
//   the one going out holds it until gone 101 →  81   still one frame of two
//
// `layerrule = animation none` on the two namespaces changed none of them, so
// the compositor's own fade is not what it is. There is no arrangement of two
// scrims that is one scrim.
//
// So there is one, on its own surface, below every panel. It fades in when the
// first panel opens and out when the last one closes, and a handover does not
// touch it at all - which is the whole point.
PanelWindow {
    id: scrim

    // The panel that is on screen decides how deep it is: a dialog and the
    // session menu ask for a stronger one than a popup. On a handover the
    // colour changes under a scrim that is already at full strength, which is
    // a step in one value rather than a gap in the picture.
    property color tint: PanelService.scrimColor

    // **Not for Alt+Tab.** The switcher opens through PanelService like any
    // panel, so this used to fade the whole screen in the moment Alt+Tab was
    // pressed - while the switcher itself waits 110 ms (switcherShowDelay)
    // precisely so that a quick Alt+Tab does not flash, and nearly every
    // Alt+Tab is a quick one. Held, its own scrim lay over this one: 0.39
    // black instead of 0.22, in whatever tint the last panel had reported.
    // The switcher draws its own, after its delay, on its own full-screen
    // surface, which also takes the click beside its strip; so this one
    // neither dims nor catches for it.
    readonly property bool forSwitcher: PanelService.active === "switcher"

    screen: PanelService.screen
    // **Mapped only while a panel wants it** (round 22), and while its dim
    // fades out after the last close. It was mapped for the whole session
    // whenever the dimming was on (see `level` for why), and that cost a
    // render thread and a full-screen buffer around the clock - 20-26 MB of
    // shared VRAM nested at 1920x1200, ~100 MB live at 4K - for a surface
    // that is drawn for the seconds a panel is open. `PanelService.scrimHeld`
    // says when: a panel is up, a handover included, that it dims or whose
    // outside click it takes. With the dimming off it is the click alone.
    visible: (PanelService.scrimHeld || level > 0) && !remapping
    // **Over a fullscreen window** (2026-10-23): Hyprland fades the Top
    // layer's surfaces out when a window goes fullscreen on the workspace,
    // and a surface mapped before that stays out. One mapped after the fade
    // is drawn (nested: the corner beside the dashboard 255 before, 199
    // after). Every open maps this surface anew now, so an open over a
    // fullscreen window is drawn as it is; what is left is a window going
    // fullscreen under a panel that is already open (PanelService,
    // `scrimCovered`), and for that it maps itself again, one round trip,
    // still below every panel. Changing the layer instead did not reach
    // Hyprland (`hyprctl layers` kept it in Top).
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
    // **Top, not Overlay.** Every panel is an Overlay surface, and the order
    // inside one layer is not something a client can decide - declaring this
    // first did not put it underneath, it put it over the power menu's own
    // card. A layer below them is the only ordering there is.
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // **The click beside a panel lands here** (2026-10-13). A panel's surface
    // used to be the whole screen and caught that click itself; now it is the
    // size of its card (ShellPanel, `compactSurface`), so this surface - full
    // screen, in the Top layer below every panel (they are Overlay) and above
    // every window - takes it while a panel is open, and nothing at all
    // otherwise. Not above the bar, the notch or the dock: they are Top
    // surfaces too, and inside one layer the compositor stacks by creation -
    // which put this surface over them whenever it was made after them (a
    // move to another screen did it before round 22, every open since). The
    // layer rule `order = 1` on `buchhwin-scrim` (hypr/hyprland.lua, hypr/
    // windowrules.conf) keeps it under them however late it is made
    // (`hyprctl layers`: scrim, notch, dock from the bottom up) - it never
    // dims them, and a click on them goes to them; the panel's focus grab
    // closes the panel then. Leaving the dock undimmed is decided.
    readonly property bool catching: PanelService.active.length > 0 && PanelService.outsideCloses && !forSwitcher
    mask: catching ? null : noInput
    Region { id: noInput }
    MouseArea {
        anchors.fill: parent
        enabled: scrim.catching
        acceptedButtons: Qt.AllButtons
        onClicked: PanelService.close()
    }

    // How much of it is there. A `PanelWindow` is a window, not an item, so it
    // has no opacity of its own: the rectangle carries it and this carries the
    // curve.
    //
    // **Mapped per open again, and measured both ways.** Round 14 kept the
    // surface mapped for the session, because a layer surface needs a
    // compositor round trip before it may draw and `visible: level > 0` paid
    // it on every open. Nested, five opens per panel per arm, the median
    // worst frame gap in ms:
    //
    //                          dashboard  controlCenter  launcher  overview
    //   dimming off                   18             33        24        20
    //   dimming on, remapped          19             50        34        17
    //   dimming on, mapped            17             28        20        17
    //
    // Round 22 measured it again, nested at 1920x1200, five opens each of
    // the dashboard, the control center and the launcher per arm. The panel
    // pays that round trip itself by now - its surface is the size of its
    // card and made on every open (ShellPanel) - and the scrim's surface is
    // mapped 1-8 ms after the panel's (Hyprland's `openlayer` events, median
    // 4 ms: inside one refresh). The panels' own counter (`editor get` ->
    // openFrames) said 14 frames for every open in both arms, worst gap
    // median 17-18 ms mapped all session, 17 ms mapped per open; the first
    // open after a move to the other screen was 29-34 ms before, 17 now (a
    // move is free while unmapped). At rest it is one render thread fewer and
    // ~20 MB of shared VRAM less nested (61 -> 41 MB).
    //
    // The fade waits for the first frame, as the panel's does (ShellPanel,
    // `progress.armed`): started on the clock at the map, most of it would be
    // over before the surface could show any of it.
    //
    // The quad is free while it is mapped at zero: under `ignore_alpha 0.35`,
    // and `layerrule = blur off, match:namespace ^(buchhwin-scrim)$` takes it
    // out of the catch-all as well.
    //
    // **Not Hyprland's `dim_around`** (round 22, nested on 0.57.2): the layer
    // rule does dim, but in plain black at one strength for every surface
    // (`decoration:dim_around`, 0.4) where this one follows the panel (the
    // stronger dialog scrim, none for the hot corner's panel) and the
    // setting; the panels carry `no_anim`, which takes the compositor's fade
    // and with it the dim's (it is the layer's fade alpha), so it popped in
    // and out; it is drawn under the panel's own layer, which dims the bar,
    // the notch and the dock too; and it takes no click - a surface for the
    // click beside the panel is needed anyway, and that surface is the cost.
    //
    // Settings > Appearance can turn the dimming off altogether; then nothing
    // here is ever drawn, and the surface is mapped only for the click.
    readonly property bool dimming: PanelService.scrimDims
    // Also with motion off, where the level does not wait for it: the remap
    // over a fullscreen window asks whether the surface has drawn yet.
    property bool armed: false
    FrameAnimation {
        running: scrim.visible && !scrim.armed
        onTriggered: scrim.armed = true
    }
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
