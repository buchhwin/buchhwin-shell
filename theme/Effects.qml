pragma Singleton
import Quickshell
import QtQuick
import qs.services
import "../services/appearance/ContrastLogic.js" as Contrast

Singleton {
    // Default panel opacity (live while the Settings slider is dragged).
    readonly property real panelOpacity: PanelStyleService.defaultOpacity
    readonly property real disabledOpacity: 0.4
    readonly property real mutedOpacity: 0.65
    // Held back so the window previews on an overview card stay the thing being read.
    readonly property real overviewWallpaperOpacity: 0.55
    readonly property real hoverScaleFrom: 0.98
    // Press feedback: the control dips a little under the finger.
    readonly property real pressScale: 0.96
    // Wide surfaces (list rows, tiles, chips) dip much less than a button.
    readonly property real pressScaleWide: 0.985
    // The switch knob stretches slightly while pressed.
    readonly property real knobPressScale: 1.12
    readonly property int shadowBlur: 24
    readonly property int shadowOffset: 6

    // Elevation; MultiEffect takes shadowBlur as 0..1 of blurMax, so each step has its own max.
    //   2  a panel over the desktop
    //   3  a panel over a strong scrim (session menu, dialogs)
    // Cards cast none: a MultiEffect per card would render each into its own texture.
    readonly property int elevation2Max: 48
    readonly property real elevation2Blur: 0.8
    readonly property real elevation2Opacity: 0.34
    readonly property int elevation2Offset: 8
    readonly property int elevation3Max: 72
    readonly property real elevation3Blur: 0.9
    readonly property real elevation3Opacity: 0.46
    readonly property int elevation3Offset: 14
    // The lock backdrop is a tiny capture; this smooths it when scaled up.
    readonly property int lockBlurMax: 64
    readonly property real lockSaturation: 0.25
    readonly property real lockBrightness: -0.04
    readonly property real lockZoom: 0.07             // backdrop zoom while entering/leaving
    // How much larger an incoming wallpaper starts and an outgoing one ends (WallpaperLayer).
    readonly property real wallpaperZoom: 1.05
    // The picker's strip: the middle picture's scale, and the fade of the others.
    readonly property real pickerCentreScale: 1.35
    readonly property real pickerFarOpacity: 0.55
    // The shadow under the lock's date and status lines.
    readonly property real lockClockShadow: 0.45
    // The lock clock's frosted glass (LockClock): the capture behind brightened and saturated.
    readonly property real lockClockGlassLift: 0.15
    readonly property real lockClockGlassSaturation: 0.4
    readonly property real lockClockGlassShadow: 0.4
    // How far the shine reaches in from the glass digits' outline (px).
    readonly property int lockClockGlassRim: 20
    // The notch clock's glass: only a little, so the time stays readable (about 12:1 on black).
    readonly property real notchClockGlass: 0.8
    // Workspace dots: the accent let through at these alphas; the active capsule gets a halo.
    readonly property real workspaceDotOccupied: 0.42
    readonly property real workspaceDotEmpty: 0.16
    readonly property real workspaceDotHover: 0.75
    readonly property real workspaceGlowBlur: 1
    readonly property real workspaceGlowOpacity: 1
    readonly property real workspaceGlowScale: 1.12
    // Media popup: the cover, blurred and faint, tints the card behind it.
    readonly property int mediaBackdropBlur: 64
    // As strong as the worst-case cover allows while muted captions keep 4.5:1, capped at the max.
    readonly property real mediaBackdropMax: 0.32
    readonly property real mediaBackdropOpacity: Contrast.maxOverlay(String(Colors.mutedText),
        Colors.surfaceDark ? "#ffffff" : "#000000", String(Colors.panelBase), Contrast.TEXT_RATIO, mediaBackdropMax)
    // Media popup vinyl: hole, label, groove and sheen strength.
    readonly property real vinylHole: 0.075        // share of the disc radius
    readonly property real vinylLabel: 0.62       // label diameter / disc diameter
    readonly property real vinylGrooves: 0.07
    readonly property real vinylSheen: 0.14
    // The grooves fade in and out around the disc; the lower highlight is weaker.
    readonly property real vinylGrooveBase: 0.6
    readonly property real vinylGrooveSwing: 0.4
    readonly property real vinylSheenLower: 0.6
    // A full-day event's calendar colour, tinted down so its text stays readable.
    readonly property real eventAllDayFill: 0.55
    readonly property real shadowBlurSm: 1

    // A starting app's icon: its deepest shrink (Full) or fade (Reduced, Off); the hover square.
    readonly property real dockLaunchShrink: 0.14
    readonly property real dockLaunchFade: 0.45
    readonly property real dockHoverOpacity: 0.8
    // A pinned app pulled off the dock far enough to be unpinned on release.
    readonly property real dockRemoveOpacity: 0.15
}
