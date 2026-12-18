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

// Applies appearance settings that live outside QML: Hyprland blur, window rounding, borders,
// gaps and animations, and the cursor theme. Session environment updates happen only in the
// real session (BUCHHWIN_SHELL_PATH set by its launcher), never in nested test sessions.
Singleton {
    id: root
    // Rounded screen corners (shell/desktop/ScreenCorners.qml) at the window rounding, so the
    // display's corners and a maximized window's are the same curve.
    readonly property bool screenCorners: SettingsService.value("appearance.screenCorners") === true
    readonly property int screenCornerRadius: screenCorners ? Math.max(0, SettingsService.windowRadius) : 0
    // The installed cursor themes, read when Settings' cursor section asks (loadCursors), never
    // at the start nor in the lock process: nothing else reads them.
    property var cursorThemes: []
    property bool cursorsScanned: false
    // Nested test sessions also export BUCHHWIN_SHELL_PATH (for the Lua config) but must never
    // touch the host's systemd environment.
    readonly property bool realSession: (Quickshell.env("BUCHHWIN_SHELL_PATH") || "").length > 0
        && Quickshell.env("BUCHHWIN_NESTED") !== "1"
    // The lock process can reach this service through its face; it applies nothing from
    // there (the X11 scale would also create DisplayService in the lock).
    readonly property bool lockProcess: LockLogic.lockProcess(Quickshell)
    readonly property bool macCursorInstalled: cursorThemes.some(theme => theme.name.toLowerCase().startsWith("macos"))

    function label(name) {
        const known = { "breeze_cursors": "Breeze", "Breeze_Light": "Breeze Light", "Adwaita": "Adwaita",
                        "macOS": "macOS", "macOS-White": "macOS White" }
        return known[name] || name.replace(/[_-]+/g, " ")
    }

    // The accent as Hyprland's six hex digits: the one the shell draws (Colors.accent), not
    // the stored setting, so the window border matches the panels.
    readonly property string accentHex: Contrast.toHex(Colors.accent).slice(1)
    onAccentHexChanged: debounce.restart()

    // Options and animations: at the start and after a reload. A change of one setting sends
    // only its half (the debounce, below).
    function applyHyprland() {
        applyOptions()
        applyAnimations()
    }

    function applyOptions() {
        if (lockProcess) return
        const blur = SettingsService.blurStrength
        const blurSize = Math.round(2 + SettingsService.blurStrength * 10)
        HyprCompat.setOptions({
            "decoration:blur:enabled": blur > 0,
            "decoration:blur:size": blurSize,
            "decoration:rounding": SettingsService.windowRadius,
            "general:border_size": SettingsService.borderEnabled ? SettingsService.borderSize : 0,
            // The focused window's border in the accent, at the alpha the files ship (cc).
            "general:col.active_border": "rgba(" + root.accentHex + "cc)",
            "general:gaps_in": SettingsService.gapsIn,
            "general:gaps_out": SettingsService.gapsOut,
            // Decided by the screen count (AnimationLogic.frameScheduling): the files ship the
            // safe value, this turns it on again on a single screen.
            "render:new_render_scheduling": Anim.frameScheduling(Quickshell.screens.length),
            // "Sharp X11 applications": changes nothing at scale 1; with fractional scaling it
            // is a trade rather than a fix. The files ship `false`.
            "xwayland:force_zero_scaling": SettingsService.xwaylandSharp
        })
    }

    // The animation mode reaches the compositor too. Hyprland has no global speed multiplier,
    // so each leaf is re-emitted; the numbers come from HyprAnimations, which the
    // configuration is checked against.
    function applyAnimations() {
        if (lockProcess) return
        const mode = SettingsService.animationMode
        const pace = Anim.pace()
        const preset = SettingsService.animationPreset
        const styles = { windows: SettingsService.windowAnimation, workspaces: SettingsService.workspaceAnimation }
        HyprCompat.configure(Commands.animationMode(Anim.entries(mode, pace, preset, styles),
                                                   Anim.enabled(mode),
                                                   Anim.pointerAnimated(mode),
                                                   Anim.curves(mode, pace, preset, styles)))
    }

    // With sharp X11, X11 believes its screen is 96 DPI and every X11 window is too small.
    // `Xft.dpi` is the one scale X11 clients read and Wayland clients never see, so it carries
    // the largest scale any screen runs at (DisplayLogic.x11Scale) - 144 for 1.5. A dock or
    // undock can change it, so it follows the monitors. Only apps started afterwards read it.
    readonly property real x11Scale: lockProcess || !SettingsService.xwaylandSharp ? 1
        : DisplayLogic.x11Scale(DisplayService.monitors)

    // Before the monitors are known the largest scale reads as 1: the X11 scale and the
    // cursor's X11 size wait for them (x11Waiting), or an app starting at login could read a
    // wrong reset and the cursor script ran twice, the first time at the wrong size.
    function monitorsUnknown() { return SettingsService.xwaylandSharp && !DisplayService.monitors.length }
    property bool x11Waiting: false
    function applyX11Scale() {
        if (lockProcess || !realSession) return
        if (monitorsUnknown()) { x11Waiting = true; return }
        const dpi = x11Scale > 1 ? String(Math.round(96 * x11Scale)) : "reset"
        Quickshell.execDetached([Paths.script("apply-x11-dpi.sh"), dpi])
    }

    function applyCursor() {
        if (lockProcess) return
        if (monitorsUnknown()) { x11Waiting = true; return }
        x11Waiting = false
        const theme = SettingsService.cursorTheme
        const size = String(SettingsService.cursorSize)
        Quickshell.execDetached(["hyprctl", "setcursor", theme, size])
        // XWayland draws its own cursor from the X resource, in real pixels when X11 is sharp:
        // it gets the scaled size, or the pointer shrinks over an X11 window.
        const x11Size = String(Math.round(SettingsService.cursorSize * x11Scale))
        // The dialect saves the script asking hyprctl again; "unknown" before HyprCompat's
        // probe has answered makes it ask.
        if (realSession) Quickshell.execDetached([Paths.script("apply-cursor-env.sh"), theme, size, x11Size, HyprCompat.dialect])
    }

    // The monitors came: what waited for them runs once, unless the X11 scale's own change
    // (onX11ScaleChanged) has already run it in the same turn.
    Connections {
        target: root.x11Waiting ? DisplayService : null
        function onMonitorsChanged() { if (DisplayService.monitors.length) Qt.callLater(root.x11CatchUp) }
    }
    function x11CatchUp() {
        if (!x11Waiting || monitorsUnknown()) return
        applyX11Scale()
        applyCursor()
    }

    // Sharp X11 switched on in the real session: the X11 pointer plugin, which login loads
    // only while it is on (session-init.sh). Never from a test or nested shell or the lock.
    readonly property bool pluginLoadWanted: SettingsService.xwaylandSharp && realSession && !lockProcess

    function loadCursors() { if (!lockProcess && !cursorScan.running) cursorScan.running = true }

    Connections {
        target: SettingsService
        function onBlurStrengthChanged() { debounce.restart() }
        function onWindowRadiusChanged() { debounce.restart() }
        function onBorderEnabledChanged() { debounce.restart() }
        function onBorderSizeChanged() { debounce.restart() }
        function onAccentChanged() { debounce.restart() }
        function onGapsInChanged() { debounce.restart() }
        function onGapsOutChanged() { debounce.restart() }
        function onAnimationModeChanged() { root.animationsDue = true; debounce.restart() }
        function onAnimationPresetChanged() { root.animationsDue = true; debounce.restart() }
        function onWindowAnimationChanged() { root.animationsDue = true; debounce.restart() }
        function onWorkspaceAnimationChanged() { root.animationsDue = true; debounce.restart() }
        // Sharp X11 switched on: the X11 pointer plugin (pluginLoadWanted), cached per
        // Hyprland build, and nothing if already loaded.
        // Not for the settings' first read, which login's own load already covers.
        function onXwaylandSharpChanged() {
            debounce.restart()
            root.announceX11Sizes(true)
            if (SettingsService.loaded && root.pluginLoadWanted) Quickshell.execDetached([Paths.script("hypr-plugin.sh"), "load"])
        }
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

    // "Sharp X11 applications" reaches XWayland only when Hyprland announces the screens again
    // (DisplayService.announceToXWayland): after the start and every config reload while it
    // is on, and after it is switched either way. Late enough that the saved arrangement is
    // back first (800 ms after a reload), and retried while the screens are not known yet.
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

    // The scale and the cursor's X11 size both move with it: one change writes both, the
    // cursor last as at start.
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

    // `render:new_render_scheduling` follows the screen count, so a dock or undock applies it
    // again.
    Connections {
        target: Quickshell
        function onScreensChanged() { if (SettingsService.loaded) debounce.restart() }
    }

    // The options always; the animation script (every curve and leaf, a second request) only
    // when an animation setting changed - not for an accent, a gap or a dock.
    property bool animationsDue: false
    Timer {
        id: debounce
        interval: 150
        onTriggered: {
            root.applyOptions()
            if (root.animationsDue) root.applyAnimations()
            root.animationsDue = false
        }
    }

    Process {
        id: cursorScan
        stderr: ErrorLog { label: "AppearanceService.cursorScan" }
        command: ["sh", "-c", "for d in \"$HOME/.local/share/icons\" \"$HOME/.icons\" /usr/share/icons; do [ -d \"$d\" ] && find \"$d\" -mindepth 2 -maxdepth 2 -type d -name cursors; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const seen = {}
                root.cursorThemes = text.split("\n").filter(line => line.length)
                    .map(line => line.split("/").slice(-2, -1)[0])
                    .filter(name => !seen[name] && (seen[name] = true))
                    .sort((a, b) => root.label(a).localeCompare(root.label(b)))
                    .map(name => ({ name: name, label: root.label(name) }))
                root.cursorsScanned = true
            }
        }
    }
}
