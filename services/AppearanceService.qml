pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.theme
import "hypr/HyprCommands.js" as Commands
import "appearance/ContrastLogic.js" as Contrast
import "hypr/HyprAnimations.js" as Anim
import "display/DisplayLogic.js" as DisplayLogic
import "lock/LockLogic.js" as LockLogic
import "power/EffectsLogic.js" as EffectsLogic

// Applies appearance settings that live outside QML: Hyprland blur, window
// rounding, borders and gaps, and the cursor theme. Session environment
// updates only happen in the real buchhwin-shell session (BUCHHWIN_SHELL_PATH
// is set by its launcher), never in nested test sessions.
Singleton {
    id: root
    // Rounded screen corners (shell/desktop/ScreenCorners.qml). The radius is
    // the window rounding itself, so the display's corners and a maximized
    // window's corners are the same curve.
    readonly property bool screenCorners: SettingsService.value("appearance.screenCorners") === true
    readonly property int screenCornerRadius: screenCorners ? Math.max(0, SettingsService.windowRadius) : 0
    property var cursorThemes: []
    // Nested test sessions also export BUCHHWIN_SHELL_PATH (for the Lua config)
    // but must never touch the host's systemd environment.
    readonly property bool realSession: (Quickshell.env("BUCHHWIN_SHELL_PATH") || "").length > 0
        && Quickshell.env("BUCHHWIN_NESTED") !== "1"
    // The lock process (lock.qml) can reach this service through something
    // its face shows. It applies nothing from there: the compositor options,
    // the cursor and the X11 scale are the shell's, and the X11 scale would
    // also create DisplayService in the lock.
    readonly property bool lockProcess: LockLogic.lockProcess(Quickshell)
    readonly property bool macCursorInstalled: cursorThemes.some(theme => theme.name.toLowerCase().startsWith("macos"))

    function label(name) {
        const known = { "breeze_cursors": "Breeze", "Breeze_Light": "Breeze Light", "Adwaita": "Adwaita",
                        "macOS": "macOS", "macOS-White": "macOS White" }
        return known[name] || name.replace(/[_-]+/g, " ")
    }

    // The accent as Hyprland's six hex digits: the one the shell draws
    // (Colors.accent - the look's ink under Nothing, the wallpaper's when it
    // picks one), not the stored setting. The window borders were the stored
    // cyan under the Nothing look while every panel showed white (round 20).
    // Settings > Theme > Blur shows the windows behind (decoration:blur:xray).
    readonly property bool blurBehind: SettingsService.value("appearance.blurWindowsBehind") === true
    onBlurBehindChanged: debounce.restart()
    // Settings > Displays > Direct scanout (display.directScanout, round 22).
    readonly property bool directScanout: SettingsService.value("display.directScanout") === true
    onDirectScanoutChanged: debounce.restart()
    readonly property string accentHex: Contrast.toHex(Colors.accent).slice(1)
    onAccentHexChanged: debounce.restart()

    function applyHyprland() {
        if (lockProcess) return
        // No blur while the lighter effects on battery are on (Settings >
        // Power); the size stays the user's, for when it comes back.
        const blur = EffectsLogic.blurStrength(SettingsService.blurStrength, SettingsService.lightEffects === true)
        const blurSize = Math.round(2 + SettingsService.blurStrength * 10)
        HyprCompat.setOptions({
            "decoration:blur:enabled": blur > 0,
            "decoration:blur:size": blurSize,
            // Settings > Theme > Windows & effects (round 20): the windows
            // behind a translucent one blurred, at a GPU cost, or the
            // wallpaper alone (the files' xray, measured smoother).
            "decoration:blur:xray": !root.blurBehind,
            "decoration:rounding": SettingsService.windowRadius,
            "general:border_size": SettingsService.borderEnabled ? SettingsService.borderSize : 0,
            // The focused window's border in the accent, at the alpha the
            // files ship (cc). They can only ship a fixed blue, and the
            // border stayed blue whatever the accent was (15.10.).
            "general:col.active_border": "rgba(" + root.accentHex + "cc)",
            "general:gaps_in": SettingsService.gapsIn,
            "general:gaps_out": SettingsService.gapsOut,
            // Decided by how many screens there are, not by taste - see
            // AnimationLogic.frameScheduling. The configuration files ship the
            // safe value; this is what turns it on again on a single screen.
            "render:new_render_scheduling": Anim.frameScheduling(Quickshell.screens.length),
            // Settings > Displays > "Sharp X11 applications". Off by default
            // and it changes nothing at all while every screen is at scale 1,
            // where logical and physical are the same size; it only means
            // something with fractional scaling, and there it is a trade
            // rather than a fix. The files ship `false` so a fresh install
            // behaves as it always did.
            "xwayland:force_zero_scaling": SettingsService.xwaylandSharp,
            // A fullscreen window straight to the screen (display.directScanout);
            // the files ship 0, the setting's default.
            "render:direct_scanout": root.directScanout ? 1 : 0
        })
        applyAnimations()
    }

    // The animation mode reaches the compositor, not only the shell's own
    // surfaces. Hyprland has no global speed multiplier, so each leaf is
    // re-emitted; the numbers come from HyprAnimations, which is also what the
    // two configuration files are checked against.
    function applyAnimations() {
        if (lockProcess) return
        const mode = EffectsLogic.animationMode(SettingsService.animationMode, SettingsService.lightEffects === true || SettingsService.focusMotion === true)
        const pace = Anim.pace(SettingsService.animationSpeed)
        const preset = SettingsService.animationPreset
        const styles = { windows: SettingsService.windowAnimation, workspaces: SettingsService.workspaceAnimation }
        HyprCompat.configure(Commands.animationMode(Anim.entries(mode, pace, preset, styles),
                                                   Anim.enabled(mode),
                                                   Anim.pointerAnimated(mode),
                                                   Anim.curves(mode, pace, preset, styles)))
    }

    // Settings > Displays > "Sharp X11 applications" makes XWayland draw in
    // real pixels, and X11 then believes its screen is 96 DPI: every X11
    // window a third smaller on a screen at 1.5. `Xft.dpi` is the one scale
    // X11 clients read and Wayland clients never see, so it carries the
    // largest scale any screen runs at (DisplayLogic.x11Scale) - 144 for 1.5.
    // Off, the key goes and X11 is back at 96 with XWayland stretching it, as
    // before. A dock or undock can change the largest scale, which is why this
    // follows the monitors and not only the switch. Like the compositor
    // option, only applications started afterwards read it.
    // The user may name the scale instead (Settings > Displays > X11 scale):
    // a remote desktop at the screen's own 1.5 can still be a little small
    // to read, and a session that is mostly one may well want 1.75 on a
    // 4K screen. 0 is "the largest screen".
    readonly property real x11Scale: lockProcess || !SettingsService.xwaylandSharp ? 1
        : SettingsService.x11ScaleSetting > 0 ? SettingsService.x11ScaleSetting
        : DisplayLogic.x11Scale(DisplayService.monitors)

    function applyX11Scale() {
        if (lockProcess || !realSession) return
        // Before the monitors are known the largest scale reads as 1, and a
        // reset written then is a wrong answer for a moment - and a moment is
        // enough for an application starting at login to read it.
        if (SettingsService.xwaylandSharp && SettingsService.x11ScaleSetting === 0 && !DisplayService.monitors.length) return
        const dpi = x11Scale > 1 ? String(Math.round(96 * x11Scale)) : "reset"
        Quickshell.execDetached([Paths.script("apply-x11-dpi.sh"), dpi])
    }

    function applyCursor() {
        if (lockProcess) return
        const theme = SettingsService.cursorTheme
        const size = String(SettingsService.cursorSize)
        Quickshell.execDetached(["hyprctl", "setcursor", theme, size])
        // XWayland draws its own cursor from the X resource, in real pixels
        // when X11 is sharp - so that one gets the scaled size, or the pointer
        // shrinks by a third the moment it crosses into an X11 window.
        const x11Size = String(Math.round(SettingsService.cursorSize * x11Scale))
        // The dialect saves the script asking hyprctl again; "unknown" before
        // HyprCompat's probe has answered makes it ask.
        if (realSession) Quickshell.execDetached([Paths.script("apply-cursor-env.sh"), theme, size, x11Size, HyprCompat.dialect])
    }

    function refreshCursorThemes() { cursorScan.running = true }

    Connections {
        target: SettingsService
        function onBlurStrengthChanged() { debounce.restart() }
        function onWindowRadiusChanged() { debounce.restart() }
        function onBorderEnabledChanged() { debounce.restart() }
        function onBorderSizeChanged() { debounce.restart() }
        function onAccentChanged() { debounce.restart() }
        function onGapsInChanged() { debounce.restart() }
        function onGapsOutChanged() { debounce.restart() }
        function onAnimationModeChanged() { debounce.restart() }
        function onAnimationSpeedChanged() { debounce.restart() }
        function onAnimationPresetChanged() { debounce.restart() }
        function onWindowAnimationChanged() { debounce.restart() }
        function onWorkspaceAnimationChanged() { debounce.restart() }
        function onLightEffectsChanged() { debounce.restart() }
        function onFocusMotionChanged() { debounce.restart() }
        function onXwaylandSharpChanged() { debounce.restart(); root.announceX11Sizes(true) }
        function onCursorThemeChanged() { root.applyCursor() }
        function onCursorSizeChanged() { root.applyCursor() }
        function onLoadedChanged() {
            if (!SettingsService.loaded) return
            root.applyHyprland()
            root.applyX11Scale()
            root.applyCursor()
            root.announceX11Sizes(false)
        }
    }

    // "Sharp X11 applications" reaches XWayland only when Hyprland announces
    // the screens again (DisplayService.announceToXWayland): after the start
    // and every config reload while it is on - the files ship it off, and the
    // shell's own value comes after them - and after it is switched either
    // way. Late enough that the saved arrangement is back first (DisplayService
    // re-applies it 800 ms after a reload), and again while the screens are
    // not known yet.
    function announceX11Sizes(changed) {
        if (lockProcess || !realSession) return
        if (!changed && !SettingsService.xwaylandSharp) return
        announceTimer.tries = 0
        announceTimer.restart()
    }
    Timer {
        id: announceTimer
        property int tries: 0
        interval: 1500
        onTriggered: {
            if (DisplayService.announceToXWayland() || tries >= 5) return
            tries += 1
            restart()
        }
    }

    // The scale and the cursor's X11 size both move with it, so one change
    // writes both resources - the cursor last, as it is at start.
    onX11ScaleChanged: { if (SettingsService.loaded) { applyX11Scale(); applyCursor() } }

    Connections {
        target: root.lockProcess ? null : HyprlandService
        function onConfigReloaded() {
            if (!SettingsService.loaded) return
            root.applyHyprland()
            root.applyX11Scale()
            root.applyCursor()
            root.announceX11Sizes(false)
        }
    }

    // `render:new_render_scheduling` follows the screen count (above), so a
    // dock or an undock has to apply it again. Nothing did: the count was read
    // in `applyHyprland` but no change of it ran `applyHyprland`, and the
    // option stayed as the last settings change had left it - on, with three
    // monitors - until the next one.
    Connections {
        target: Quickshell
        function onScreensChanged() { if (SettingsService.loaded) debounce.restart() }
    }

    Timer { id: debounce; interval: 150; onTriggered: root.applyHyprland() }

    Process {
        id: cursorScan
        stderr: ErrorLog { label: "AppearanceService.cursorScan" }
        running: true
        command: ["sh", "-c", "for d in \"$HOME/.local/share/icons\" \"$HOME/.icons\" /usr/share/icons; do [ -d \"$d\" ] && find \"$d\" -mindepth 2 -maxdepth 2 -type d -name cursors; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const seen = {}
                root.cursorThemes = text.split("\n").filter(line => line.length)
                    .map(line => line.split("/").slice(-2, -1)[0])
                    .filter(name => !seen[name] && (seen[name] = true))
                    .sort((a, b) => root.label(a).localeCompare(root.label(b)))
                    .map(name => ({ name: name, label: root.label(name) }))
            }
        }
    }
}
