-- buchhwin-shell — Hyprland Lua configuration (Hyprland 0.57+). Started by
-- session/buchhwin-shell-session; it never replaces the user's own
-- ~/.config/hypr/hyprland.lua.

local home = os.getenv("HOME") or ""
local projectPath = os.getenv("BUCHHWIN_SHELL_PATH") or (home .. "/.local/share/buchhwin-shell")
-- Nested test sessions (scripts/nested-session.sh) set these.
local nested = os.getenv("BUCHHWIN_NESTED") == "1"
local nestedMode = os.getenv("BUCHHWIN_NESTED_MODE") or "1920x1200"
local nestedScale = os.getenv("BUCHHWIN_NESTED_SCALE") or "1"

-- Default apps from Settings > Default Apps (Alacritty, Brave and Dolphin otherwise).
local terminal = projectPath .. "/scripts/launch-default.sh terminal"
local browser = projectPath .. "/scripts/launch-default.sh browser"
local fileManager = projectPath .. "/scripts/launch-default.sh files"
local ipc = "quickshell --path " .. projectPath .. " ipc call "

-- Monitors ----------------------------------------------------------------
if nested then
    hl.monitor({ output = "", mode = nestedMode, position = "0x0", scale = nestedScale })
    -- The headless test output nested-session.sh creates: a rule here survives
    -- `hyprctl reload`, a runtime one does not.
    hl.monitor({ output = "BUCHTEST", mode = nestedMode .. "@60", position = "4000x0", scale = nestedScale })
else
    hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
end

-- Session start -----------------------------------------------------------
hl.on("hyprland.start", function()
    if nested then
        -- start-shell.sh keeps the log in ~/.local/state/buchhwin-shell/.
        hl.exec_cmd(projectPath .. "/scripts/start-shell.sh " .. projectPath)
    else
        -- session-init.sh imports the environment, starts the shell through
        -- start-shell.sh, then restarts the portal and opens the wallet.
        hl.exec_cmd(projectPath .. "/scripts/session-init.sh " .. projectPath)
    end
end)

hl.env("XCURSOR_THEME", "breeze_cursors")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
-- The session name comes first so xdg-desktop-portal loads
-- buchhwin-shell-portals.conf (KWallet secrets, KDE dialogs and settings).
hl.env("XDG_CURRENT_DESKTOP", "buchhwin-shell:Hyprland")
-- KDE applications keep the Plasma look (Breeze, colors, icons) in this session.
hl.env("QT_QPA_PLATFORMTHEME", "kde")
hl.env("XDG_SESSION_DESKTOP", "buchhwin-shell")
hl.env("DESKTOP_SESSION", "buchhwin-shell")
-- The prompt's symbols in the accent: PromptService keeps a copy of the user's
-- starship.toml in the shell's config directory; terminals use it while it exists.
do
    local configHome = os.getenv("XDG_CONFIG_HOME")
    if not configHome or configHome == "" then configHome = home .. "/.config" end
    local prompt = configHome .. "/buchhwin-shell/starship.toml"
    local own = os.getenv("STARSHIP_CONFIG")
    if own and own ~= "" and own ~= prompt then hl.env("BUCHHWIN_STARSHIP_SOURCE", own) end
    local file = io.open(prompt, "r")
    if file then
        file:close()
        hl.env("STARSHIP_CONFIG", prompt)
    end
end

-- The keyboard layout until the shell is up (and for its fallback lock): the one
-- from Settings > Input, else the system's (vconsole.conf, 00-keyboard.conf),
-- else "us". Every read is guarded: nothing here may stop the configuration.
local keyboard = { layout = "us", variant = "" }
do
    local function valid(value) return type(value) == "string" and value:match("^[%w_,%-]+$") ~= nil end
    local function readAll(path)
        local file = io.open(path, "r")
        if not file then return nil end
        local text = file:read("*a")
        file:close()
        return text
    end
    local ok = pcall(function()
        local configHome = os.getenv("XDG_CONFIG_HOME")
        if not configHome or configHome == "" then configHome = home .. "/.config" end
        local settings = readAll(configHome .. "/buchhwin-shell/settings.json") or ""
        local chosen = settings:match('"kbLayout"%s*:%s*"([^"]*)"')
        if valid(chosen) then
            local variant = settings:match('"kbVariant"%s*:%s*"([^"]*)"')
            keyboard = { layout = chosen, variant = valid(variant) and variant or "" }
            return
        end
        local vconsole = readAll("/etc/vconsole.conf") or ""
        local layout = vconsole:match('\nXKBLAYOUT="?([^"\n]*)') or vconsole:match('^XKBLAYOUT="?([^"\n]*)')
        local variant = vconsole:match('\nXKBVARIANT="?([^"\n]*)') or vconsole:match('^XKBVARIANT="?([^"\n]*)')
        if not valid(layout) then
            local xorg = readAll("/etc/X11/xorg.conf.d/00-keyboard.conf") or ""
            layout = xorg:match('Option%s+"XkbLayout"%s+"([^"]*)"')
            variant = xorg:match('Option%s+"XkbVariant"%s+"([^"]*)"')
        end
        if valid(layout) then keyboard = { layout = layout, variant = valid(variant) and variant or "" } end
    end)
    if not ok then keyboard = { layout = "us", variant = "" } end
end

-- Look and feel -------------------------------------------------------------
hl.config({
    -- Off: on several monitors the newer frame scheduling stalled a video on one
    -- output while focus was on another. If laptop animations stutter, look here.
    render = {
        new_render_scheduling = false,
        -- A fullscreen window is scanned out without composing (video, remote desktop).
        direct_scanout = 1,
        -- Colour management costs a shader pass per surface; only HDR/wide-gamut needs it.
        cm_enabled = false,
    },
    general = {
        gaps_in = 6,
        gaps_out = 12,
        border_size = 1,
        col = {
            active_border = "rgba(4f8ff7cc)",
            inactive_border = "rgba(ffffff22)",
        },
        resize_on_border = true,
        allow_tearing = false,
        layout = "dwindle",
    },
    decoration = {
        rounding = 16,
        rounding_power = 2,
        active_opacity = 1.0,
        -- Opaque: a translucent unfocused window costs blending and blur on every hover.
        inactive_opacity = 1.0,
        shadow = {
            enabled = true,
            range = 18,
            render_power = 3,
            color = "rgba(00000059)",
        },
        blur = {
            enabled = true,
            size = 6,
            passes = 2,
            ignore_opacity = true,
            new_optimizations = true,
            -- Off: blur shows the windows behind, not only the wallpaper.
            xray = false,
        },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    -- XWayland clients draw in real device pixels instead of being stretched (sharp
    -- text on scaled screens). X11 apps then get the scale through Xft.dpi
    -- (scripts/apply-x11-dpi.sh); GTK/Qt X11 apps need theirs in their launcher, not
    -- session-wide, or Wayland apps would scale twice. Applies to new surfaces only.
    xwayland = { force_zero_scaling = false },
    misc = {
        disable_hyprland_logo = true,
        force_default_wallpaper = 0,
        -- A restarted lock screen may take over a session whose locker crashed.
        allow_session_lock_restore = true,
        -- XDG_CURRENT_DESKTOP is set on purpose (hl.env above) so portals and
        -- default apps recognise this session; skip the "managed externally" notice.
        disable_xdg_env_checks = true,
        -- Shown until the shell paints the wallpaper.
        background_color = "rgb(0d0f14)",
        -- A dragged tiled window travels to its new slot instead of jumping there.
        animate_mouse_windowdragging = true,
        -- The same for a window resized by dragging its border or SUPER+right.
        animate_manual_resizes = true,
    },
    -- A dragged tiled window stays held where it was grabbed (the default centres
    -- it on the pointer, so drops landed in the wrong slot).
    binds = { drag_center_window = false },
    -- The workspaces follow the fingers, and a swipe past the last one makes
    -- no new one.
    gestures = {
        workspace_swipe_invert = true,
        workspace_swipe_create_new = false,
        workspace_swipe_direction_lock = true,
    },
    input = {
        kb_layout = keyboard.layout,
        kb_variant = keyboard.variant,
        follow_mouse = 1,
        sensitivity = 0,
        touchpad = {
            natural_scroll = true,
            tap_to_click = true,
        },
    },
})

-- The same rhythm as the shell (theme/Animations.qml): springs for movement,
-- timed curves for layer fades. services/hypr/HyprAnimations.js re-emits this
-- table scaled for the animation speed; checks.py keeps both copies in sync.
hl.curve("buchhwinSpatialFast", { type = "spring", mass = 1, stiffness = 700, dampening = 50 })
hl.curve("buchhwinSpatial", { type = "spring", mass = 1, stiffness = 380, dampening = 34 })
hl.curve("buchhwinSpatialSlow", { type = "spring", mass = 1, stiffness = 200, dampening = 26 })
hl.curve("buchhwinWorkspace", { type = "spring", mass = 1, stiffness = 380, dampening = 34 })
hl.curve("buchhwinEffectsFast", { type = "spring", mass = 1, stiffness = 3200, dampening = 113 })
hl.curve("buchhwinEffects", { type = "spring", mass = 1, stiffness = 1400, dampening = 75 })
hl.curve("buchhwinEffectsSlow", { type = "spring", mass = 1, stiffness = 700, dampening = 53 })
hl.curve("buchhwinFast", { type = "bezier", points = { {0.22, 1.0}, {0.36, 1.0} } })
hl.curve("buchhwinSpring", { type = "bezier", points = { {0.2, 1.12}, {0.32, 1.0} } })
hl.curve("buchhwinStandard", { type = "bezier", points = { {0.2, 0.0}, {0.0, 1.0} } })
hl.curve("buchhwinAccel", { type = "bezier", points = { {0.3, 0.0}, {0.8, 0.15} } })
hl.animation({ leaf = "windows", enabled = true, speed = 2.0, spring = "buchhwinSpatial", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.7, spring = "buchhwinSpatialFast", style = "popin 87%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.0, spring = "buchhwinSpatial" })
hl.animation({ leaf = "fade", enabled = true, speed = 1.7, spring = "buchhwinEffects" })
-- A new window's own fade-in is faster than every other fade, so it shows sooner.
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.2, spring = "buchhwinEffectsFast" })
hl.animation({ leaf = "layers", enabled = true, speed = 1.7, bezier = "buchhwinStandard", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.5, bezier = "buchhwinAccel", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.2, spring = "buchhwinWorkspace", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 2.0, spring = "buchhwinSpatialSlow", style = "slidevert" })
hl.animation({ leaf = "border", enabled = true, speed = 2.0, spring = "buchhwinEffectsSlow" })
hl.animation({ leaf = "borderangle", enabled = false, speed = 1, bezier = "buchhwinFast" })

-- Keybindings ---------------------------------------------------------------
-- Lua binds show up as `__lua` in `hyprctl binds`; the descriptions are the
-- titles Settings > Shortcuts shows (services/shortcuts/ShortcutLogic.js).
local function exec(command) return hl.dsp.exec_cmd(command) end
-- A shell action on a key: a Hyprland global shortcut `buchhwin:<target>.<function>[.<arg>]`
-- the shell registered (ShellShortcuts.js); faster than starting the IPC client
-- per press, which `true` here goes back to.
local shortcutsOverIpc = false
local function shell(action)
    if shortcutsOverIpc then return exec(ipc .. action) end
    return hl.dsp.global("buchhwin:" .. action:gsub("%s+", "."))
end
-- The same, with Hyprland's own dispatcher while no shell answers (its wallpaper
-- surface is missing), so workspace keys work during a restart.
local function shellOr(action, fallback)
    if shortcutsOverIpc then return exec(ipc .. action) end
    local shortcut = hl.dsp.global("buchhwin:" .. action:gsub("%s+", "."))
    return function()
        if #hl.get_layers({ namespace = "buchhwin-wallpaper" }) > 0 then hl.dispatch(shortcut)
        else hl.dispatch(fallback) end
    end
end
-- A shortcut's combination as written here: this file is the one place a
-- shortcut is set; Settings > Shortcuts and the Super+F1 sheet only read it.
local function keyFor(combo) return combo end

-- Applications and safe shell recovery.
hl.bind(keyFor("SUPER + RETURN"), exec(terminal), { description = "Terminal" })
hl.bind(keyFor("SUPER + B"), exec(browser), { description = "Web browser" })
hl.bind(keyFor("SUPER + E"), exec(fileManager), { description = "File manager" })
hl.bind(keyFor("SUPER + CTRL + R"), exec(projectPath .. "/scripts/reload-shell.sh"), { description = "Restart buchhwin-shell" })
-- The notch grown into a band across the top.
hl.bind(keyFor("SUPER + R"), shell("notch bar"), { description = "Notch as a bar" })
-- F1, not ?: on a German layout ? is Shift+ss and unreliable as a binding.
hl.bind(keyFor("SUPER + F1"), shell("shortcuts toggleSheet"), { description = "All keyboard shortcuts" })
hl.bind(keyFor("SUPER + D"), shell("launcher toggle"), { description = "Launcher" })
hl.bind(keyFor("SUPER + O"), shell("controlCenter toggle"), { description = "Control center" })
hl.bind(keyFor("SUPER + I"), shell("settings toggle"), { description = "Settings" })
hl.bind(keyFor("SUPER + N"), shell("notifications toggle"), { description = "Notification center" })
hl.bind(keyFor("SUPER + K"), shell("dashboard toggle"), { description = "Dashboard" })
hl.bind(keyFor("SUPER + M"), shell("powerMenu toggle"), { description = "Session menu" })
hl.bind(keyFor("SUPER + W"), shell("overview toggle"), { description = "Overview" })
hl.bind(keyFor("SUPER + SHIFT + W"), shell("wallpaperPicker toggle"), { description = "Wallpaper picker" })
hl.bind(keyFor("SUPER + SHIFT + D"), shell("dock toggle"), { description = "Dock" })
hl.bind(keyFor("SUPER + SHIFT + C"), shell("colorPicker pick"), { description = "Pick a color off the screen" })
-- Alt+Tab switcher: releasing Alt focuses the selection (transparent, so apps
-- still see the release; a confirm without an open switcher does nothing).
hl.bind(keyFor("ALT + TAB"), shell("switcher next"), { description = "Next window" })
hl.bind(keyFor("ALT + SHIFT + TAB"), shell("switcher previous"), { description = "Previous window" })
hl.bind(keyFor("ALT + ALT_L"), shell("switcher confirm"), { release = true, transparent = true, description = "Switch to selected window" })
hl.bind(keyFor("SUPER + V"), shell("clipboard toggle"), { description = "Clipboard history" })
hl.bind(keyFor("SUPER + PERIOD"), shell("emoji toggle"), { description = "Emoji picker" })
hl.bind(keyFor("SUPER + L"), exec(projectPath .. "/scripts/session-action.sh lock"), { description = "Lock screen" })

-- Screenshots.
hl.bind(keyFor("SUPER + S"), exec(projectPath .. "/scripts/screenshot.sh region"), { description = "Screenshot of a region" })
hl.bind(keyFor("SUPER + SHIFT + S"), exec(projectPath .. "/scripts/screenshot.sh screen"), { description = "Screenshot of the screen" })
hl.bind(keyFor("SUPER + ALT + S"), exec(projectPath .. "/scripts/screenshot.sh window"), { description = "Screenshot of a window" })
-- Text from a region of the screen (tesseract), on the clipboard.
hl.bind(keyFor("SUPER + ALT + T"), exec(projectPath .. "/scripts/screenshot.sh text"), { description = "Copy text from the screen" })
hl.bind(keyFor("Print"), exec(projectPath .. "/scripts/screenshot.sh region"), { description = "Screenshot of a region" })
-- Window actions.
hl.bind(keyFor("SUPER + Q"), hl.dsp.window.close(), { description = "Close window" })
hl.bind(keyFor("SUPER + F"), hl.dsp.window.fullscreen({ mode = "fullscreen" }), { description = "Fullscreen" })
-- A tiled window floats centred at a size of its own (HyprlandService.toggleFloating).
hl.bind(keyFor("SUPER + C"), shellOr("window toggleFloating", hl.dsp.window.float({ action = "toggle" })), { description = "Toggle floating" })

-- SUPER + arrows resize repeatedly; in tiled dwindle layouts this moves the split.
hl.bind(keyFor("SUPER + RIGHT"), hl.dsp.window.resize({ x = 30, y = 0, relative = true }), { repeating = true, description = "Resize window" })
hl.bind(keyFor("SUPER + LEFT"), hl.dsp.window.resize({ x = -30, y = 0, relative = true }), { repeating = true, description = "Resize window" })
hl.bind(keyFor("SUPER + DOWN"), hl.dsp.window.resize({ x = 0, y = 30, relative = true }), { repeating = true, description = "Resize window" })
hl.bind(keyFor("SUPER + UP"), hl.dsp.window.resize({ x = 0, y = -30, relative = true }), { repeating = true, description = "Resize window" })

-- Conflict-free focus navigation.
hl.bind(keyFor("SUPER + ALT + LEFT"), hl.dsp.focus({ direction = "left" }), { description = "Move focus left" })
hl.bind(keyFor("SUPER + ALT + RIGHT"), hl.dsp.focus({ direction = "right" }), { description = "Move focus right" })
hl.bind(keyFor("SUPER + ALT + UP"), hl.dsp.focus({ direction = "up" }), { description = "Move focus up" })
hl.bind(keyFor("SUPER + ALT + DOWN"), hl.dsp.focus({ direction = "down" }), { description = "Move focus down" })

-- Arranging the windows of a workspace: the focused one moves the way the
-- arrow points, taking its neighbour's place (dwindle puts it into that slot);
-- at the screen's edge it goes on to the next monitor, as the focus does.
hl.bind(keyFor("SUPER + CTRL + LEFT"), hl.dsp.window.move({ direction = "left" }), { description = "Move window left" })
hl.bind(keyFor("SUPER + CTRL + RIGHT"), hl.dsp.window.move({ direction = "right" }), { description = "Move window right" })
hl.bind(keyFor("SUPER + CTRL + UP"), hl.dsp.window.move({ direction = "up" }), { description = "Move window up" })
hl.bind(keyFor("SUPER + CTRL + DOWN"), hl.dsp.window.move({ direction = "down" }), { description = "Move window down" })

-- Workspaces 1-9 through the shell, which knows the monitor under the focus
-- (workspaces are per monitor); `shellOr` falls back to Hyprland's own.
-- `dont_inhibit`: the keys work even while a VM console inhibits shortcuts.
-- Written out, not in a loop: ShortcutLogic.parseDefaults and checks.py read the
-- literal combos and actions from this file.
hl.bind(keyFor("SUPER + 1"), shellOr("workspaces switchTo 1", hl.dsp.focus({ workspace = 1 })), { dont_inhibit = true, description = "Go to workspace 1" })
hl.bind(keyFor("SUPER + 2"), shellOr("workspaces switchTo 2", hl.dsp.focus({ workspace = 2 })), { dont_inhibit = true, description = "Go to workspace 2" })
hl.bind(keyFor("SUPER + 3"), shellOr("workspaces switchTo 3", hl.dsp.focus({ workspace = 3 })), { dont_inhibit = true, description = "Go to workspace 3" })
hl.bind(keyFor("SUPER + 4"), shellOr("workspaces switchTo 4", hl.dsp.focus({ workspace = 4 })), { dont_inhibit = true, description = "Go to workspace 4" })
hl.bind(keyFor("SUPER + 5"), shellOr("workspaces switchTo 5", hl.dsp.focus({ workspace = 5 })), { dont_inhibit = true, description = "Go to workspace 5" })
hl.bind(keyFor("SUPER + 6"), shellOr("workspaces switchTo 6", hl.dsp.focus({ workspace = 6 })), { dont_inhibit = true, description = "Go to workspace 6" })
hl.bind(keyFor("SUPER + 7"), shellOr("workspaces switchTo 7", hl.dsp.focus({ workspace = 7 })), { dont_inhibit = true, description = "Go to workspace 7" })
hl.bind(keyFor("SUPER + 8"), shellOr("workspaces switchTo 8", hl.dsp.focus({ workspace = 8 })), { dont_inhibit = true, description = "Go to workspace 8" })
hl.bind(keyFor("SUPER + 9"), shellOr("workspaces switchTo 9", hl.dsp.focus({ workspace = 9 })), { dont_inhibit = true, description = "Go to workspace 9" })
hl.bind(keyFor("SUPER + SHIFT + 1"), shellOr("workspaces move 1", hl.dsp.window.move({ workspace = 1, follow = false })), { dont_inhibit = true, description = "Move window to workspace 1" })
hl.bind(keyFor("SUPER + SHIFT + 2"), shellOr("workspaces move 2", hl.dsp.window.move({ workspace = 2, follow = false })), { dont_inhibit = true, description = "Move window to workspace 2" })
hl.bind(keyFor("SUPER + SHIFT + 3"), shellOr("workspaces move 3", hl.dsp.window.move({ workspace = 3, follow = false })), { dont_inhibit = true, description = "Move window to workspace 3" })
hl.bind(keyFor("SUPER + SHIFT + 4"), shellOr("workspaces move 4", hl.dsp.window.move({ workspace = 4, follow = false })), { dont_inhibit = true, description = "Move window to workspace 4" })
hl.bind(keyFor("SUPER + SHIFT + 5"), shellOr("workspaces move 5", hl.dsp.window.move({ workspace = 5, follow = false })), { dont_inhibit = true, description = "Move window to workspace 5" })
hl.bind(keyFor("SUPER + SHIFT + 6"), shellOr("workspaces move 6", hl.dsp.window.move({ workspace = 6, follow = false })), { dont_inhibit = true, description = "Move window to workspace 6" })
hl.bind(keyFor("SUPER + SHIFT + 7"), shellOr("workspaces move 7", hl.dsp.window.move({ workspace = 7, follow = false })), { dont_inhibit = true, description = "Move window to workspace 7" })
hl.bind(keyFor("SUPER + SHIFT + 8"), shellOr("workspaces move 8", hl.dsp.window.move({ workspace = 8, follow = false })), { dont_inhibit = true, description = "Move window to workspace 8" })
hl.bind(keyFor("SUPER + SHIFT + 9"), shellOr("workspaces move 9", hl.dsp.window.move({ workspace = 9, follow = false })), { dont_inhibit = true, description = "Move window to workspace 9" })

-- The neighbouring workspace of the monitor under the focus (WorkspaceLogic.step),
-- by key or Super + wheel; with Shift the window goes along. One wheel step per
-- binds.scroll_event_delay, so a touchpad swipe is one step.
hl.bind(keyFor("SUPER + Next"), shellOr("workspaces next", hl.dsp.focus({ workspace = "m+1" })), { description = "Next workspace" })
hl.bind(keyFor("SUPER + Prior"), shellOr("workspaces previous", hl.dsp.focus({ workspace = "m-1" })), { description = "Previous workspace" })
hl.bind(keyFor("SUPER + SHIFT + Next"), shellOr("workspaces moveNext", hl.dsp.window.move({ workspace = "m+1" })), { description = "Move window to the next workspace" })
hl.bind(keyFor("SUPER + SHIFT + Prior"), shellOr("workspaces movePrevious", hl.dsp.window.move({ workspace = "m-1" })), { description = "Move window to the previous workspace" })
hl.bind(keyFor("SUPER + mouse_down"), shellOr("workspaces scroll down", hl.dsp.focus({ workspace = "m+1" })), { description = "Next workspace" })
hl.bind(keyFor("SUPER + mouse_up"), shellOr("workspaces scroll up", hl.dsp.focus({ workspace = "m-1" })), { description = "Previous workspace" })

-- Touchpad: three fingers sideways switch workspaces, up opens the overview,
-- down closes the open panel; a four-finger pinch opens the launcher.
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 3, direction = "up", action = function() hl.dispatch(shell("gestures overview")) end })
hl.gesture({ fingers = 3, direction = "down", action = function() hl.dispatch(shell("gestures closePanel")) end })
hl.gesture({ fingers = 4, direction = "pinchin", action = function() hl.dispatch(shell("gestures launcher")) end })

-- Screen zoom around the pointer, in the shell's steps with the OSD.
hl.bind(keyFor("SUPER + plus"), shell("zoom increase"), { description = "Zoom in" })
hl.bind(keyFor("SUPER + minus"), shell("zoom decrease"), { description = "Zoom out" })
hl.bind(keyFor("SUPER + 0"), shell("zoom reset"), { description = "Reset zoom" })

-- Keyboard passthrough: every key goes to the focused window (Citrix, a VM) until
-- Super+Esc again, bound in the compositor so it never waits for the shell. The
-- hardware keys below are `submap_universal` and keep working.
hl.bind(keyFor("SUPER + Escape"), hl.dsp.submap("passthrough"), { description = "Pass the keys to the window" })
hl.define_submap("passthrough", function()
    hl.bind(keyFor("SUPER + Escape"), hl.dsp.submap("reset"), { description = "Give the keys back" })
end)

-- Pointer moving and resizing. SUPER + left button drags a window; ALT + left
-- button on the notch moves the notch (shell/notch/NotchDrag.qml), its shapes
-- read from NotchService.rectsPath at the press. Plain press/release binds, not a
-- mouse bind: beside a mouse bind no release bind fires. Only the first call of a
-- press acts (a dispatching press bind runs twice). The notch drag is told to the
-- shell through a file (NotchService.dragSignalPath), since a release bind after a
-- dispatched global shortcut never fires. ALT's bind is non_consuming, so ALT +
-- click stays the apps' own elsewhere.
local pointerDrag = "none"
local notchSignals = 0
local function notchFile(kind)
    local runtime = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
    return runtime .. "/buchhwin-shell/notch-" .. kind .. "-" .. (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "")
end
local function tellShell(words)
    notchSignals = notchSignals + 1
    local file = io.open(notchFile("drag"), "w")
    if file then
        file:write(words .. " " .. notchSignals .. "\n")
        file:close()
    end
end
-- The screen whose notch is under the pointer, and the pointer, or nil.
local function notchUnderCursor()
    local file = io.open(notchFile("rects"), "r")
    if not file then return nil end
    local cursor = hl.get_cursor_pos()
    local hit = nil
    if cursor then
        for line in file:lines() do
            local name, x, y, w, h = line:match("^(%S+) (%-?%d+) (%-?%d+) (%d+) (%d+)$")
            if name and cursor.x >= tonumber(x) and cursor.x <= tonumber(x) + tonumber(w)
                and cursor.y >= tonumber(y) and cursor.y <= tonumber(y) + tonumber(h) then
                hit = name .. " " .. math.floor(cursor.x) .. " " .. math.floor(cursor.y)
                break
            end
        end
    end
    file:close()
    return hit
end
hl.bind(keyFor("SUPER + mouse:272"), function()
    if pointerDrag ~= "none" then return end
    pointerDrag = "window"
    hl.dispatch(hl.dsp.window.drag())
end, { description = "Move window" })
hl.bind(keyFor("ALT + mouse:272"), function()
    if pointerDrag ~= "none" then return end
    local notch = notchUnderCursor()
    if notch then
        pointerDrag = "notch"
        tellShell("start " .. notch)
    end
end, { non_consuming = true, description = "Move the notch" })
hl.bind(keyFor("SUPER + mouse:272"), function()
    if pointerDrag == "window" then
        hl.dispatch(hl.dsp.window.drag())
        pointerDrag = "none"
    end
end, { release = true, description = "Drop the window" })
-- The button's release ends the notch drag whatever the modifiers are.
hl.bind("mouse:272", function()
    if pointerDrag ~= "notch" then return end
    pointerDrag = "none"
    tellShell("end")
end, { release = true, ignore_mods = true, non_consuming = true, description = "Drop the notch" })
-- A window drag also ends when SUPER is let go (evdev 125/126, +8): the combo's
-- release never comes then.
hl.on("input.keyboard.key", function(code)
    if pointerDrag == "window" and (code == 133 or code == 134) then pointerDrag = "none" end
end)
hl.bind(keyFor("SUPER + mouse:273"), hl.dsp.window.resize(), { mouse = true, description = "Resize window" })

-- Hardware keys work in every submap (`submap_universal`). Volume goes through
-- the shell's PipeWire connection (a held key repeats ~25/s; wpctl per repeat is
-- costly); without a shell they run wpctl.
hl.bind(keyFor("XF86AudioRaiseVolume"), shellOr("audio up", exec("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+")), { locked = true, submap_universal = true, repeating = true, description = "Volume up" })
hl.bind(keyFor("XF86AudioLowerVolume"), shellOr("audio down", exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-")), { locked = true, submap_universal = true, repeating = true, description = "Volume down" })
hl.bind(keyFor("XF86AudioMute"), shellOr("audio mute", exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")), { locked = true, submap_universal = true, description = "Mute audio" })
hl.bind(keyFor("XF86AudioMicMute"), shellOr("audio micMute", exec("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle")), { locked = true, submap_universal = true, description = "Mute microphone" })
-- Backlight through the shell, which steps with brightnessctl and re-reads at
-- once for the OSD; without a shell the key runs brightnessctl.
hl.bind(keyFor("XF86MonBrightnessUp"), shellOr("brightness up", exec("brightnessctl -e4 -n2 set 5%+")), { locked = true, submap_universal = true, repeating = true, description = "Brightness up" })
hl.bind(keyFor("XF86MonBrightnessDown"), shellOr("brightness down", exec("brightnessctl -e4 -n2 set 5%-")), { locked = true, submap_universal = true, repeating = true, description = "Brightness down" })
-- The keyboard LED's name carries its driver's prefix, so match by its end.
local kbdLight = "brightnessctl -q -c leds -d '*kbd_backlight' "
hl.bind(keyFor("XF86KbdBrightnessUp"), exec(kbdLight .. "set 1+"), { locked = true, submap_universal = true, repeating = true, description = "Keyboard light up" })
hl.bind(keyFor("XF86KbdBrightnessDown"), exec(kbdLight .. "set 1-"), { locked = true, submap_universal = true, repeating = true, description = "Keyboard light down" })
hl.bind(keyFor("XF86KbdLightOnOff"), exec("[ \"$(" .. kbdLight .. "get)\" -gt 0 ] && " .. kbdLight .. "set 0 || " .. kbdLight .. "set 100%"), { locked = true, submap_universal = true, description = "Keyboard light on or off" })
hl.bind(keyFor("XF86AudioPlay"), exec("playerctl play-pause"), { locked = true, submap_universal = true, description = "Play or pause" })
hl.bind(keyFor("XF86AudioPause"), exec("playerctl play-pause"), { locked = true, submap_universal = true, description = "Play or pause" })
hl.bind(keyFor("XF86AudioNext"), exec("playerctl next"), { locked = true, submap_universal = true, description = "Next track" })
hl.bind(keyFor("XF86AudioPrev"), exec("playerctl previous"), { locked = true, submap_universal = true, description = "Previous track" })
-- Without a shell `quickshell ipc` fails and session-action.sh still locks (and
-- suspends as the shell would).
hl.bind(keyFor("switch:on:Lid Switch"), exec(ipc .. "power lidClosed || " .. projectPath .. "/scripts/session-action.sh lid-closed"), { locked = true, submap_universal = true, description = "Lid closed" })
hl.bind(keyFor("switch:off:Lid Switch"), exec(ipc .. "power lidOpened"), { locked = true, submap_universal = true, description = "Lid opened" })

-- Rules ---------------------------------------------------------------------
-- Blur only behind pixels more opaque than ignore_alpha: panels (at least 40 %
-- opaque) keep their blur, scrims and shadows (at most 35 %) stay sharp. The
-- session menu's stronger scrim needs the higher threshold.
hl.layer_rule({ name = "buchhwin-layers", match = { namespace = "^(buchhwin-.*)$" }, blur = true, ignore_alpha = 0.35 })
hl.layer_rule({ name = "buchhwin-session-menu", match = { namespace = "^(buchhwin-powerMenu)$" }, ignore_alpha = 0.5 })
-- No blur behind surfaces that cover a lot and show little (wallpaper, notch,
-- screen corners, scrim): it costs a two-pass blur of their area every frame.
-- The rule above is a catch-all, so a new large layer belongs here.
hl.layer_rule({ name = "buchhwin-wallpaper", match = { namespace = "^(buchhwin-wallpaper)$" }, blur = false })
hl.layer_rule({ name = "buchhwin-notch-noblur", match = { namespace = "^(buchhwin-notch|buchhwin-notch-bar)$" }, blur = false })
hl.layer_rule({ name = "buchhwin-corners-noblur", match = { namespace = "^(buchhwin-screencorners)$" }, blur = false })
hl.layer_rule({ name = "buchhwin-scrim-noblur", match = { namespace = "^(buchhwin-scrim)$" }, blur = false })
-- The scrim at the bottom of the Top layer, below notch, bar and dock: it is
-- re-created on every open and would otherwise stack over them. Higher `order`
-- is closer to the screen.
hl.layer_rule({ name = "buchhwin-scrim-below", match = { namespace = "^(buchhwin-scrim)$" }, order = 1 })
-- The lock screen preview covers every screen opaquely.
hl.layer_rule({ name = "buchhwin-lock-preview-noblur", match = { namespace = "^(buchhwin-lock-preview)$" }, blur = false })
-- The colour picker's frozen frame is opaque; its panel keeps its blur.
hl.layer_rule({ name = "buchhwin-colorPicker-frame-noblur", match = { namespace = "^(buchhwin-colorPicker-frame)$" }, blur = false })
-- The notch drag overlay redraws every move; blur behind it would triple the GPU time.
hl.layer_rule({ name = "buchhwin-notch-drag-noblur", match = { namespace = "^(buchhwin-notch-drag)$" }, blur = false })
-- Surfaces that animate themselves (ShellPanel/PopupPanel cards, switcher, OSD,
-- dock): the compositor's layer animation on top doubled the fade and slid the
-- dock on remaps. Notification popups keep the compositor's fade-out. One regex
-- without a comma: checks.py's parser splits a rule at its first comma.
hl.layer_rule({ name = "buchhwin-self-animated", match = { namespace = "^(buchhwin-(batteryPopup|bluetoothPopup|clipboard|controlCenter|dashboard|emoji|eventEditor|eventsPopup|launcher|mediaPopup|networkPopup|notifications|overview|pairing|powerMenu|privacyPopup|settings|shortcutSheet|systemPopup|volumePopup|vpnPopup|wallpaperPicker|weatherPopup|wifiPassword|switcher|osd|dockMenu|dock|dock-preview|colorPicker|trayMenu|notch-bar))$" }, no_anim = true })
-- Citrix's own dialogs (class Wfica, title "wfica") open on a workspace of their
-- choosing: floating, centred and pinned they show where the session is.
hl.window_rule({
    name = "citrix-dialogs",
    match = { class = "^(Wfica)$", title = "^(wfica)$" },
    float = true,
    center = true,
    pin = true,
})
-- Citrix's Teams media engine lays a see-through frame over a shared screen:
-- no blur or shadow behind it, or the whole session blurs while sharing.
hl.window_rule({
    name = "citrix-share-frame",
    match = { class = "^(HdxRtcEngine)$" },
    no_blur = true,
    no_shadow = true,
})
-- The shell's Settings window: floating and centred when it opens.
hl.window_rule({
    name = "buchhwin-settings",
    match = { class = "^(org.quickshell|quickshell)$", title = "^(Settings)$" },
    float = true,
    center = true,
    -- Opaque without blur: Settings covers much of a 4K screen and dropped frames.
    no_blur = true,
    opaque = true,
})
-- Helper windows that must run but never show (list shared with
-- services/hypr/HiddenWindows.js); xwaylandvideobridge otherwise opens a black window.
hl.window_rule({
    name = "buchhwin-hidden-windows",
    match = { class = "^(xwaylandvideobridge)$" },
    workspace = "special:buchhwin-hidden silent",
    float = true,
    size = "1 1",
    max_size = "1 1",
    opacity = "0.0 override",
    no_focus = true,
    no_initial_focus = true,
    no_anim = true,
    no_blur = true,
    no_shadow = true,
})
-- Browser picture-in-picture: floating on every workspace, a quarter of the
-- screen's width at 16:9 bottom right, aspect kept, focus left alone. The place
-- uses the rule's size, not window_w/window_h (those are pre-rule).
hl.window_rule({
    name = "picture-in-picture",
    match = { title = "^(Picture[- ]in[- ][Pp]icture)$" },
    float = true,
    pin = true,
    keep_aspect_ratio = true,
    no_initial_focus = true,
    size = "monitor_w*0.25 monitor_w*0.140625",
    move = "monitor_w*0.75-24 monitor_h-monitor_w*0.140625-88",
})
-- Chromium's "... is sharing your screen" bar (Teams in Brave): floating at the
-- bottom centre, no focus. English and German titles; `[.]` instead of a backslash.
hl.window_rule({
    name = "screen-share-indicator",
    match = { title = "^(.* is sharing (your screen|a window|a tab)[.]|.* gibt (Ihren Bildschirm|ein Fenster|einen Tab) frei[.])$" },
    float = true,
    pin = true,
    no_initial_focus = true,
    move = "monitor_w*0.5-window_w*0.5 monitor_h-window_h-88",
})
-- The session's password prompts (polkit, KDE wallet) centred over everything on
-- the visible workspace.
hl.window_rule({
    name = "system-prompts",
    match = { class = "^(org[.]kde[.]polkit-kde-authentication-agent-1|polkit-kde-authentication-agent-1|org[.]kde[.]ksecretd|org[.]kde[.]kwalletd6)$" },
    float = true,
    center = true,
    pin = true,
})
