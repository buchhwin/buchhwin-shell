pragma Singleton
import Quickshell
import QtQuick
import qs.services
import "../services/appearance/AnimationLogic.js" as Logic

// Animation Mode scales the durations: Full (default), Reduced (shorter, no movement) and Off.
Singleton {
    readonly property string mode: SettingsService.animationMode
    // `factor` multiplies durations, so a faster speed divides it.
    readonly property real modeFactor: mode === "off" ? 0 : mode === "reduced" ? 0.6 : 1
    // The session's pace (AnimationLogic.BASE_PACE), the compositor's too.
    readonly property real speed: Logic.BASE_PACE
    // The motion preset (AnimationLogic.PRESETS): spring stiffness and damping, and a duration factor.
    readonly property string preset: Logic.preset(SettingsService.animationPreset)
    readonly property real factor: modeFactor * Logic.presetOf(preset).lengths / speed
    readonly property bool motionEnabled: mode === "full"
    readonly property bool enabled: factor > 0

    // Motion that covers ground never drops below six frames, or it reads as stepping.
    // In-place changes (a hover tint) take no floor, so the speed setting still works.
    function travel(base) { return Logic.travel(base, factor, motionEnabled) }

    // ---- springs -----------------------------------------------------------
    // Anything that follows a value moves on a spring, so it can be redirected
    // mid-way without a jump (SpringMotion.qml). Only in Full.
    readonly property var springFast: Logic.spring("fast", speed, preset)
    readonly property var springStandard: Logic.spring("standard", speed, preset)
    readonly property var springSlow: Logic.spring("slow", speed, preset)
    function spring(kind) { return kind === "fast" ? springFast : kind === "slow" ? springSlow : springStandard }

    // Durations at 1x; the speed setting divides them afterwards.
    readonly property int hover: Math.round(170 * factor)
    readonly property int press: Math.round(140 * factor)
    readonly property int control: Math.round(240 * factor)
    // Movement only in Full; Reduced and Off jump to the new place and keep the fades.
    function move(duration) { return motionEnabled ? duration : 0 }
    // A panel travels hundreds of pixels, so it needs enough frames to read as a glide.
    readonly property int popupOpen: travel(340)
    readonly property int popupClose: travel(240)
    readonly property int navigation: travel(210)
    readonly property int workspace: travel(200)
    // A new wallpaper: the cross-fade, and the settle from a little larger
    // that runs with it and lands after it (WallpaperLayer).
    readonly property int wallpaperFade: workspace * 3
    readonly property int wallpaperSettle: workspace * 4
    // One turn of a busy indicator; only runs while motion is enabled.
    readonly property int spinner: 900
    // A quick Alt+Tab switches without flashing the switcher; not scaled.
    readonly property int switcherShowDelay: 110
    // A fresh preview needs a frame or two for its first capture; the icon waits so it does not flash.
    readonly property int previewIconDelay: 250
    // Lock screen: staggered entrance, rolling clock digits, zoom-out unlock.
    readonly property int lockEnter: travel(720)
    // A digit fades in over part of the roll, so the swap reads as one move.
    readonly property int lockDigitFade: Math.round(lockDigit * 0.6)
    readonly property int lockStagger: Math.round(120 * factor)
    // One list row after the next as a list comes in (the simple launcher).
    readonly property int stagger: Math.round(22 * factor)
    readonly property int lockDigit: travel(460)
    readonly property int lockExit: travel(380)
    readonly property int lockPop: travel(180)
    // The key's glyph while it waits for its touch (LockNotch).
    readonly property int lockBreath: 1400
    // One turn of the media popup's vinyl record (33⅓ rpm would be 1800).
    readonly property int vinylTurn: 5000

    // A rejected password shakes the field: three fast swings, then rest.
    readonly property int shakeOut: Math.round(70 * factor)
    readonly property int shakeSwing: Math.round(110 * factor)
    readonly property int easingShake: Easing.OutQuad
    // Reduced and Off shake nothing: the refused input shows in the danger colour this long.
    readonly property int lockRefusedFlash: 500

    // One wheel notch glides this long, and a notch during the glide adds to it. Not
    // scaled by speed: it answers a hand on the wheel and must not trail it.
    readonly property int scroll: move(180)
    // Time constant in ms of a touchpad fling's decay. Only in Full.
    readonly property int scrollFling: 250
    // A wait, not a transition, so not scaled. Long enough that crossing a column
    // of info buttons does not flicker their bubbles.
    readonly property int toolTipDelay: 1000

    // The pause before a remapped surface (the notch, its reserve, the dock) shows again.
    readonly property int notchRemapDelay: 150
    // How long a destructive button stays armed after the first click; not scaled.
    readonly property int confirmTimeout: 4000
    // An armed button's second click counts from this long on, so a double click cannot
    // answer its own question; not scaled.
    readonly property int confirmGuard: 500
    // A switch tile holds the requested state this long while its service catches up;
    // then the real state stands. The services' time, so not scaled.
    readonly property int switchRequestTimeout: 8000
    // Notch: content fade after the shape, and the morph (a spring in Full).
    readonly property int notchContentDelay: Math.round(110 * factor)
    readonly property int notchContentFade: Math.round(190 * factor)
    readonly property int notchMorph: travel(260)
    readonly property var notchSpringParams: Logic.spring("notch", speed, preset)
    readonly property real notchSpring: notchSpringParams.spring
    // Damped enough not to ring: every wobble frame rebuilds the notch's outline and input region.
    readonly property real notchDamping: notchSpringParams.damping
    readonly property real notchMass: 1
    // Stop within a quarter pixel instead of chasing sub-pixel differences.
    readonly property real notchEpsilon: 0.25

    readonly property int easing: Easing.OutCubic
    // OutCubic, not OutQuint: the fifth power rushes most of the distance into the first frames.
    // The bouncy preset lands with a hint of overshoot, as its springs do.
    readonly property int easingEnter: preset === "bouncy" ? Easing.OutBack : Easing.OutCubic
    readonly property int easingExit: Easing.InQuad
    // Leaving for good, gathering speed to the end (the lock screen as it unlocks).
    readonly property int easingLeave: Easing.InCubic
    // Controls: fast start, soft landing with a hint of spring.
    readonly property int easingControl: Easing.OutBack
    readonly property real overshoot: 1.2
    // Something breathing in place, back and forth (the lock screen's pulse).
    readonly property int easingBreathe: Easing.InOutSine

    // ---- waits -------------------------------------------------------------
    // Not transitions, so not scaled: services and the compositor take as long with motion off.
    //
    // At start the services report existing state; the OSD stays quiet meanwhile.
    readonly property int startupQuiet: 2500
    // A new output brings its own volume; the jump to it is not a key the OSD should answer.
    readonly property int sinkSettle: 2000
    // Debounce after the last compositor event, so a burst of them is one read.
    readonly property int overviewRefresh: 250
    // Waits until the overlay has given the keyboard back, or Hyprland focuses the previous window.
    readonly property int overviewDispatchDelay: 120
    // A preview dropped on another workspace comes back after this if the move never happened.
    readonly property int overviewSentTimeout: 2000

    // The dock: rest on the edge before it shows, and linger before it hides; shorter
    // when a window covers it, so a window opening under it does not flicker it.
    readonly property int dockRevealDelay: 180
    readonly property int dockHideDelay: 450
    readonly property int dockCoverDelay: 150
    // Long enough that a pointer passing through the corner opens nothing.
    // Debounce for the dock's cover check; floating windows are polled (DockLogic.needsPoll).
    readonly property int dockCoverRefresh: 120
    // The app's name over its icon.
    readonly property int dockLabelDelay: 350
    // Sliding in and out.
    readonly property int dockSlide: travel(220)
    // A launching app's icon gives up breathing after this if no window shows (DockLogic.launchDone).
    readonly property int dockLaunchLimit: 10000
    // One breath of a starting app's icon.
    readonly property int dockLaunchPulse: Math.round(900 * factor)
}
