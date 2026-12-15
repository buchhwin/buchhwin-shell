pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "LayoutLogic.js" as LayoutLogic
import "lock/LockLogic.js" as LockLogic

// User preferences in ~/.config/buchhwin-shell/settings.json. Missing keys fall
// back to defaults; only known primitive values are written back.
Singleton {
    id: root

    readonly property var defaults: ({
        "configVersion": 1,
        "appearance": {
            "theme": "dark",
            // The look (theme/Looks.js): "default", or "nothing" - black and
            // white, dot-matrix digits, rounder corners. A profile's.
            "look": "default",
            // The shell's icon theme (a folder under the icon directories);
            // "" is KDE's ([Icons] Theme), else by the panels. Read once by
            // start-shell.sh: a change restarts the shell (SessionService).
            "iconTheme": "",
            "fontFamily": "Inter Medium",
            "monoFontFamily": "JetBrains Mono",
            "accent": "#4f8ff7", // style: the default the user can change, not a look
            "animationMode": "full",
            "fontScale": 1,
            "cursorTheme": "breeze_cursors",
            "cursorSize": 24,
            "accentFromWallpaper": false,
            // The accent is the text's ink (white on dark, black on light)
            // instead of a swatch: the Ink swatch, Nothing's starting value.
            "accentInk": false,
            // How clocks and readouts draw their digits: "text" in the
            // interface font, "dots" as a dot matrix (DigitText).
            "digits": "text",
            // The small caps over sections and cards: "interface" or "mono".
            "labelFont": "interface",
            // The battery in the bar and the notch: its symbol with the
            // number beside it, or the symbol alone (round 20).
            "batteryNumber": true,
            // Blur shows the windows behind a translucent one (Hyprland's
            // decoration:blur:xray off). On by default (the user, round 20);
            // off is the wallpaper alone, measured smoother.
            "blurWindowsBehind": true,
            // What a good state wears - a battery charging, a tunnel up:
            // "status" the green, "accent" the accent (Colors.positive,
            // Settings > Power). A low battery and every warning keep red
            // and amber either way. Per profile, like the accent itself.
            "statusColors": "status",
            "panelOpacity": 0.74,
            // Whether the rest of the screen dims while a panel is open. One
            // scrim for all of them (shell/components/ScrimLayer.qml), so this
            // is one switch rather than one per surface.
            "panelScrim": true,
            "panelColor": "auto",
            "blurStrength": 0.5,
            // The character of the motion (AnimationLogic.PRESETS: balanced
            // is the session as tuned, snappy, bouncy, smooth), how a window
            // comes and goes and how workspaces change - Hyprland's style
            // names (AnimationLogic.WINDOW_STYLES, WORKSPACE_STYLES).
            "animationPreset": "balanced",
            "windowAnimation": "popin",
            "workspaceAnimation": "slide",
            "windowRadius": 16,
            "shellRadius": 20,
            // Rounds the screen's own corners, like a laptop bezel. The radius
            // is the window rounding, so the display and the windows match.
            "screenCorners": true,
            "borderEnabled": true,
            "borderSize": 1,
            "gapsIn": 6,
            "gapsOut": 12,
            "locale": "en_GB",
            // "locale" follows the language above; "24" and "12" override it.
            // The shell could only ever show 24 hours before this, whatever
            // the locale said - the date followed it, the time did not.
            "clockFormat": "locale",
            // What "auto" follows: "clock" (dark from 19:00 to 07:00) or "sun"
            // (sunset to sunrise at the weather place, SunService).
            "autoTheme": "clock"
        },
        "desktop": {
            "clockIndicators": true,
            // The pointer resting in a screen's bottom right corner opens the
            // control center there, in one column (round 21; ScreenCorners).
            "hotCorner": true,
            "osd": true,
            // The control center's own size, dragged from the corner of the
            // panel while its tiles are being arranged. 0 means "not set yet".
            "quickWidth": 0,
            "quickHeight": 0,
            // The dashboard keeps its own, the same way: 0 means "never
            // dragged", and the panel then follows the width its view asks for.
            "dashboardWidth": 0,
            "dashboardHeight": 0,
            // Settings' own size as the window was last closed (Hyprland sizes
            // it); 0 is the designed size (Metrics.settingsWidth/Height).
            "settingsWidth": 0,
            "settingsHeight": 0,
            // The launcher's own size, pulled from the grip on its corner.
            // 0 means "never dragged" and it takes the width it is designed at.
            "launcherWidth": 0,
            // "simple": a search line over one list; "grid": the arranged blocks.
            "launcherStyle": "simple",
            "launcherHeight": 0,
            // The dashboard's world clock (shell/dashboard/WorldClockCard.qml):
            // its places as tz names, one comma-string ("Europe/London,
            // Asia/Tokyo") because the file cannot hold a list. The machine's
            // (ProfileLogic.GLOBAL_SETTINGS), like the weather's place.
            "worldClocks": ""
        },
        // Desktop mode "notch" (shell/notch): exclusive zone, fullscreen and hover.
        "notch": {
            // Windows keep out of the notch's band (an exclusive zone).
            "reserve": true,
            "fullscreen": "hide",
            // On the screen always, or "autohide": off the top edge until the
            // pointer rests there, reserving nothing (NotchLogic.VISIBILITIES).
            "visibility": "always",
            // How the overview opens: on hover, only on a click, or never
            // (services/notch/NotchLogic.js). A click on the collapsed notch
            // opens the overview (the dashboard under "off"). The delays are milliseconds before
            // opening and before closing again; NotchLogic.delay clamps them.
            "hoverMode": "hover",
            "openDelay": 150,
            "closeDelay": 400,
            // The middle and the right button on the collapsed notch
            // (NotchLogic.BUTTON_ACTIONS); the left one opens the overview.
            "middleAction": "none",
            // A scroll or swipe over the collapsed notch moves between the
            // date, the strip and what is playing (NotchLogic.swipeSettle).
            "swipe": true,
            // Where a panel opens in notch mode: below the notch, or out of
            // it - glued to the top edge with the notch's ears, the notch
            // gone while it is open (ShellPanel `fromNotch`).
            "panelOrigin": "below",
            // The status glyphs (network, Bluetooth, battery, volume …) in
            // the accent instead of the notch's white: nowhere, only in the
            // overview, or in the strip as well (NotchService.accentGlyphs).
            // Glyphs that show a state (charging, low, unread) keep its colour.
            "accentGlyphs": "off",
            "rightAction": "none",
            // The collapsed body: how round its bottom corners are and how
            // much air the strip keeps at both ends, at the Default step's
            // 32 px. These are the theme's tokens (Metrics.notchRadius /
            // notchPadding, Island's 14 / 22); the notch before Island was
            // 11 / 16, and the Classic preset carries that.
            // NotchLogic.bodySize clamps them.
            "bodyRadius": 14,
            // The body's height, a step: 28 / 32 / 38 / 46 px, the strip's
            // contents scaled with it (NotchLogic.SIZES).
            "size": "default",
            "bodyPadding": 22,
            // The notch is not nailed to a size: both shapes are dragged in
            // the layout editor. The strip only horizontally - its height is
            // the notch's own - and the overview freely. A width of 0 means
            // "not set yet" and the clamp fills the default in.
            // "notch" hangs from the top edge with concave ears; "pill" lets
            // go of it and is rounded all the way round. Everything it carries
            // and everything it does stays the same.
            "shape": "notch",
            "collapsedWidth": 0,
            "expandedWidth": 0,
            // A floor, not a ceiling: the overview still grows when what it
            // carries needs more room than this.
            "expandedHeight": 0,
            // A screen whose dock is a whole-edge taskbar carrying the status
            // or the clock: the notch strip there keeps its own clock, Wi-Fi
            // and battery ("keep") or leaves them to the taskbar ("hide").
            "dockDuplicates": "keep",
            // The open notch: "custom" is the overview arranged in the
            // editor, "simple" one fixed line - the time and date, what is
            // playing, the workspaces (NotchSimple).
            "overviewStyle": "simple",
            // The screens that show the notch, a comma-string of output names
            // like dock.screens, "" for every screen. A profile's (round 21),
            // as the bar's screens are.
            "screens": "",
            // Where the notch stands on each monitor, dragged there with
            // SUPER+ALT held: a JSON object as text, "" for the top centre
            // everywhere (NotchLogic.parsePlaces; round 25).
            "places": "",
            // The monitors whose notch is grown into a band across the top
            // (SUPER+R, round 26): a JSON object as text, "" for none
            // (NotchLogic.parseBars).
            "bars": ""
        },
        "workspaces": {
            "mode": "open",
            // Small round dots, the one you are on a glowing capsule in the
            // accent (round 24: the user's own style made the default).
            "style": "bars",
            "count": 5,
            // Each monitor its own 1-N. On by default because with a single
            // screen it is the behaviour that was always there - offset 0,
            // ids 1-10, the same keys - so it only differs once there is
            // something to differ about.
            "perMonitor": true,
            // Off: Hyprland forgets an empty workspace the moment no monitor
            // shows it, as it always did. On: each one stays until the
            // overview's x closes it (HyprlandService.keepsEmpty).
            "keepEmpty": false
        },
        "wallpaper": {
            "path": "",
            // Empty: "Desktop" in the pictures directory of user-dirs.dirs
            // (~/Bilder/Desktop on a German system). Chosen in the picker or
            // in Settings > Wallpaper; the last few are kept in recentFolders,
            // a comma string like autostart.apps.
            "folder": "",
            "recentFolders": "",
            "slideshow": false,
            "intervalMinutes": 15,
            "order": "sequential",
            // The quick picker's look (Super+Shift+W): one line with the
            // chosen picture in the middle, or the wall of thumbnails.
            "pickerStyle": "strip",
            // Which images the slideshow rotates through: every one in the
            // folder, the favourites, or a list the user picks. It replaced a
            // boolean that made favourites do two jobs at once.
            "slideshowSource": "all",
            "slideshowFolder": ""
        },
        "login": {
            // Which wallpaper the greeter shows. Empty means "whatever the
            // desktop has", which is what sddm-theme.sh already does when it
            // is given no --wallpaper. A path pins it to one picture instead.
            "wallpaper": "",
            "blur": true,
            "accent": "shell",
            "font": "shell"
        },
        "notifications": {
            "popupTimeoutMs": 6000,
            "suppressFullscreen": true,
            "suppressGames": true,
            // While a screen, a window or a region is shared through the
            // portal (NotificationService.screenShares): popups wait in the
            // history, an urgent one shows its title without its text.
            "suppressSharing": true,
            // Window classes whose fullscreen window lets popups through
            // (QuietLogic.classList): a Citrix desktop is a workplace.
            "fullscreenExceptions": "Wfica",
            // A short sound for a popup that is shown (pw-play, the
            // freedesktop sound theme).
            "sounds": false,
            // The newest 50 kept in a file only the user can read, across a
            // restart; the machine's (ProfileLogic.GLOBAL_SETTINGS).
            "keepHistory": false
        },
        "emoji": {
            "tone": 0
        },
        // A timer's or a Focus session's end rings (TimerService: the
        // freedesktop alarm clock through pw-play), in Do Not Disturb too -
        // the user started it.
        "timer": {
            "sound": true
        },
        // The short tour on the first start; closing it at any point sets this.
        "onboarding": {
            "completed": false
        },
        // X11 applications and how they are scaled: whether they draw in real
        // pixels, and at what scale X11 is then told it runs - 0 follows the
        // largest screen, anything else is the scale itself (1.25 to 2).
        // A remote desktop at the screen's 1.5 can still be a little small,
        // and X11 has one DPI, so the number is the user's (see Settings >
        // Displays).
        "display": {
            "xwaylandSharp": false,
            "x11Scale": 0,
            // A color filter over the whole screen (Settings > Appearance,
            // Super+Ctrl+C; ScreenEffectsService): which one, and whether it
            // is on. A profile's since round 22 (the user), like night light;
            // the rest of "display" is the machine's.
            "colorFilter": "grayscale",
            "colorFilterOn": false,
            // The external monitors' own brightness over DDC/CI (ddcutil):
            // sliders on Settings > Displays and the brightness keys on the
            // focused external screen. Asked once per hotplug, and only once
            // something wants it (BrightnessService).
            "ddc": true,
            // Direct scanout (round 22, an idea of the review): a fullscreen
            // window's buffer goes to the screen as it is, without Hyprland
            // composing it - less GPU for a fullscreen video or a Citrix
            // desktop. Off by default: some apps flicker with it, and only the
            // live screens can tell (a nested Hyprland has no planes to test
            // it on). The machine's, like the X11 sizes.
            "directScanout": false
        },
        "launcher": {
            "fileSearch": true,
            "searchEngine": "duckduckgo",
            "searchUrl": "",
            // The order of the mode switch, as a comma-string of mode ids -
            // this file cannot store a list (see the note in LayoutLogic).
            // Empty is the shell's own order; `ModeOrder` fills in whatever the
            // string does not name, so a mode added later is never lost.
            "modeOrder": "",
            // The apps kept in front of the search field, as a comma-string of
            // desktop entry ids (see services/launcher/Pinned.js, and the
            // reason this is the only fixed thing on a search surface).
            "pinned": "",
            "showPinned": true,
            // What a typed search lists besides apps and commands
            // (LauncherService): open windows to switch to, the folders VS
            // Code opened last and those under ~/git, recently used files
            // (recently-used.xbel, read when a query asks and let go when
            // the launcher closes) and conversions through qalc.
            "windows": true,
            "codeFolders": true,
            "recentFiles": true,
            "conversions": true,
            // Currency conversions use the rates qalc has; on, it fetches the
            // day's (the European Central Bank's, over the network) once a
            // day before one. Off by default: nothing goes out on its own.
            "exchangeRates": false
        },
        // The dock (shell/dock/Dock.qml): its own block next to the notch,
        // the bar and the widgets, in any desktop mode, and off until it is
        // switched on. What it holds - its pins, the apps, the start button,
        // any widget - is layout.json's `dock`, not here. `screens` is a
        // comma-string of output names, "" for all - this file cannot store a
        // list - and a profile's (round 21), as the bar's screens are.
        "dock": {
            "enabled": false,
            // Its own transparency, or -1 for the panels' (Settings > Dock).
            "opacity": -1,
            "visibility": "intellihide",
            "position": "bottom",
            // "fit": as long as what is on it; "full": the whole edge, like a
            // taskbar.
            "span": "fit",
            // "floating": a panel at its margin from the edge; "attached": on
            // the edge itself, shaped like the notch (black, concave ears, the
            // notch's shadow).
            "shape": "floating",
            "iconSize": 48,
            "margin": 8,
            "screens": "",
            "showRunning": true,
            "magnification": false,
            // What the start button opens: the start menu (shell/startmenu)
            // or the launcher, as it did before there was a start menu.
            "startOpens": "startMenu",
            // Each dock's running apps: those of every screen ("all"), or those
            // with a window on the dock's own screen ("screen": a taskbar per
            // screen). The pins are on every dock either way.
            "runningOn": "all",
            // A click on the app in front: "cycle" to its next window (the
            // dock as it was), or "minimize" it as a Windows or KDE taskbar
            // does - the Taskbar preset's (DockLogic.clickPlan). Set by the
            // presets and `dock setOption`; no row since round 23.
            "activeClick": "cycle",
            // Off until Settings > Dock turns them on: unread counts on the
            // icons (a web app's from its title, else its unread
            // notifications; dock/BadgeLogic.js), an app's windows under the
            // pointer (shell/dock/DockPreview.qml), and the wheel over an app
            // for its volume.
            "badges": false,
            "previews": false,
            "wheelVolume": false
        },
        "autostart": {
            "apps": "",
            "system": true
        },
        "lock": {
            "showStatus": false,
            "showPowerButtons": false,
            // Fingerprint unlock: auto (not while the lid is closed) | on | off.
            "fingerprint": "auto",
            // Security key unlock (pam_u2f, once scripts/security-key.py set it
            // up): auto (asked first while one is plugged in) | off.
            "securityKey": "auto"
        },
        "terminal": {
            // A new Alacritty window comes from one running Alacritty
            // (`alacritty msg create-window` into an `alacritty --daemon`)
            // rather than from a process of its own each time - faster, one
            // process. scripts/launch-alacritty.sh reads it with jq.
            "alacrittyDaemon": true
        },
        // The colours picked off the screen, newest first. A comma-string,
        // because `sanitizedNode` turns a stored array into {"0": ...} on the
        // next write of any setting - the same reason `autostart.apps` is one.
        "colorPicker": {
            "history": ""
        },
        "clipboard": {
            "history": true,
            // Both off is how the history always behaved: kept across logins,
            // and an entry kept until the newest 200 push it out
            // (ClipboardService.maxItems). maxAgeHours is
            // one of ClipboardLogic.AGE_CHOICES, 0 for no limit.
            "forgetAtLogout": false,
            "maxAgeHours": 0
        },
        "drives": {
            "notify": true,
            "autoOpen": false,
            // Settings > Desktop extras "Warn when the system disk is almost
            // full": the root and /home every 15 minutes (DrivesService), one
            // notice per filesystem while it stays low.
            "lowSpace": true
        },
        // Captive portals (NetworkService, PortalLogic): one notification per
        // network that asks to sign in first. The network popup's button is
        // there either way.
        "network": {
            "portalNotify": true
        },
        // Low batteries of connected Bluetooth devices (BluetoothService,
        // DeviceBatteryLogic): a notice at 15 % and again at 5 %.
        "bluetooth": {
            "batteryWarning": true
        },
        // Short messages on the OSD for state changes (shell/osd/Osd.qml),
        // each off unless turned on in Settings > Desktop.
        "toasts": {
            "output": false,
            "charger": false,
            "vpn": false,
            "capsLock": false
        },
        "weather": {
            "enabled": true,
            // With no place set, ask ipinfo.io once where this connection is
            // (LocationService). A place the user chose is never replaced.
            // Off until the user says so: ipinfo.io sees this computer's
            // address, and the first start used to ask it unasked. The
            // welcome tour offers "Find my place", Settings > Weather the
            // switch. settings.json keeps every key, so a stored value stays.
            "autoLocate": false,
            "locationName": "",
            "lat": 0,
            "lon": 0,
            "unit": "celsius"
        },
        "input": {
            // "" is the system's (InputService.systemKeyboard): a fixed
            // "de" left a fresh US system with a lock screen its password
            // could not be typed into (round 24). A stored one stays.
            "kbLayout": "",
            "kbVariant": "",
            "repeatRate": 25,
            "repeatDelay": 600,
            "sensitivity": 0,
            "accelProfile": "adaptive",
            "mouseNaturalScroll": false,
            "touchpadNaturalScroll": true,
            "touchpadScrollFactor": 1.0,
            "tapToClick": true,
            "disableWhileTyping": true,
            // Every key to a Citrix session in full screen while it has the
            // focus, back when it leaves full screen or another window comes
            // to the front (Settings > Shortcuts > Keyboard passthrough;
            // HyprlandService). Off: Super+Esc hands them over by hand.
            "passthroughCitrix": false
        },
        // Touchpad gestures (GestureService, services/input/GestureLogic.js).
        "gestures": {
            "enabled": true,
            "threeHorizontal": "workspace",
            "threeUp": "overview",
            "threeDown": "closePanel",
            "fourHorizontal": "none",
            "fourUp": "none",
            "fourDown": "none",
            "pinchIn": "launcher",
            "pinchOut": "none",
            "naturalSwipe": true
        },
        "nightLight": {
            "mode": "off",
            "lastMode": "schedule",
            "temperature": 4000,
            "start": "20:00",
            "end": "07:00"
        },
        "power": {
            "lockBeforeSleep": true,
            "lowBatteryWarning": true,
            "lowBatteryLevel": 20,
            // How a quick Stay awake ends (IdleService): the last way chosen
            // from a list, "1h", "unplug" or "manual".
            "stayAwakeLimit": "1h",
            // "Charge to 100% once" is under way: the limit comes back when the
            // battery is full or the charger is unplugged (PowerService).
            "chargeOnce": false,
            // Per power source (services/power/PowerSourceLogic.js); files
            // from before the split are migrated when they load.
            "battery": {
                "screenOffMinutes": 5,
                "lockMinutes": 0,
                // The screen off this many minutes after locking (IdleService); 0 never.
                "lockedScreenOffMinutes": 0,
                "suspendMinutes": 15,
                "dimBeforeScreenOff": true,
                "lidAction": "suspend",
                "profile": "powerSaver"
            },
            "ac": {
                "screenOffMinutes": 10,
                "lockMinutes": 0,
                "lockedScreenOffMinutes": 0,
                "suspendMinutes": 0,
                "dimBeforeScreenOff": true,
                "lidAction": "suspend",
                "profile": "balanced"
            }
        },
        "calendar": {
            "enabled": true,
            // The calendar icon beside the clock this long before an event,
            // while Settings > Desktop extras' hints next to the clock are on.
            "hintMinutes": 15,
            "hiddenCalendars": "",
            // Collection id last used for a new event.
            "newEventCalendar": ""
        },
        "updates": {
            "checkHours": 24,
            "notify": true,
            // The shell's own update, installed by the automatic check when it
            // finds the checkout behind its remote and clean. Off: an update
            // restarts the shell, and that is not a thing to do unasked.
            "shellAuto": false
        }
    })

    property var data: defaults
    property bool loaded: false

    readonly property string theme: value("appearance.theme")
    readonly property string accent: value("appearance.accent")
    readonly property string look: value("appearance.look")
    readonly property string fontFamily: value("appearance.fontFamily")
    readonly property string monoFontFamily: value("appearance.monoFontFamily")
    readonly property string animationMode: value("appearance.animationMode")
    readonly property string animationPreset: value("appearance.animationPreset")
    readonly property string windowAnimation: value("appearance.windowAnimation")
    readonly property string workspaceAnimation: value("appearance.workspaceAnimation")
    // Focus's quieter motion (AdaptiveService, round 21): Full runs as
    // Reduced while Focus is on (services/appearance/FocusMotionLogic.js). A value of
    // the running shell, never written to the file - Focus used to write
    // Reduced into the settings, where a profile switch or a restart during
    // Focus kept it for good.
    property bool focusMotion: false
    // Named here rather than read through `value()` at the point of use,
    // because `AppearanceService` pushes Hyprland's options on the *signals*
    // of these properties: a setting with no property of its own changes
    // nothing until the next shell start, which is exactly how this one
    // reached the compositor only at startup and looked like it did nothing.
    readonly property bool xwaylandSharp: value("display.xwaylandSharp") === true
    // 0 is "follow the largest screen"; anything else is clamped to what a
    // screen can be scaled to, so a stray value cannot make X11 unusable.
    readonly property real x11ScaleSetting: {
        const wanted = Number(value("display.x11Scale")) || 0
        return wanted > 0 ? Math.max(1, Math.min(3, wanted)) : 0
    }
    readonly property string cursorTheme: value("appearance.cursorTheme")
    readonly property int cursorSize: value("appearance.cursorSize")
    readonly property real panelOpacity: Math.max(0.4, Math.min(1, value("appearance.panelOpacity")))
    readonly property real blurStrength: Math.max(0, Math.min(1, value("appearance.blurStrength")))
    readonly property int windowRadius: Math.max(0, Math.min(32, value("appearance.windowRadius")))
    readonly property bool borderEnabled: value("appearance.borderEnabled")
    readonly property int borderSize: Math.max(1, Math.min(8, value("appearance.borderSize")))
    readonly property int gapsIn: Math.max(0, Math.min(30, value("appearance.gapsIn")))
    readonly property int gapsOut: Math.max(0, Math.min(60, value("appearance.gapsOut")))
    readonly property string localeName: value("appearance.locale")
    readonly property var locale: Qt.locale(localeName === "system" ? Qt.locale().name : localeName)
    // Whether a time is shown as "6:52 PM" or "18:52". "locale" asks the
    // language itself: a 12-hour format carries "A"/"AP" for the meridiem, and
    // no 24-hour one does. Everything that draws a time reads this and passes
    // it to `TimeFormat`.
    readonly property bool twelveHourClock: {
        const mode = value("appearance.clockFormat")
        if (mode === "12") return true
        if (mode === "24") return false
        return /a/i.test(locale.timeFormat(Locale.ShortFormat))
    }

    readonly property var allowed: ({
        "appearance.theme": ["dark", "light", "auto"],
        "appearance.clockFormat": ["locale", "24", "12"],
        "appearance.autoTheme": ["clock", "sun"],
        "appearance.animationMode": ["full", "reduced", "off"],
        "appearance.statusColors": ["status", "accent"],
        "wallpaper.order": ["sequential", "random"],
        "wallpaper.pickerStyle": ["strip", "grid"],
        "notch.hoverMode": ["hover", "click", "off"],
        "appearance.look": ["default", "nothing"],
        "appearance.animationPreset": ["balanced", "snappy", "bouncy", "smooth"],
        "appearance.windowAnimation": ["popin", "slide", "gnomed", "bouncy"],
        "appearance.workspaceAnimation": ["slide", "slidefade", "fade", "bouncy"],
        "notch.visibility": ["always", "autohide"],
        "dock.visibility": ["always", "intellihide", "hidden"],
        "dock.position": ["bottom", "left", "right"],
        "dock.span": ["fit", "full"],
        "dock.shape": ["floating", "attached"],
        "dock.iconSize": [40, 48, 56, 64],
        "dock.margin": [0, 4, 8, 16],
        "dock.startOpens": ["startMenu", "launcher"],
        "dock.runningOn": ["all", "screen"],
        "dock.activeClick": ["cycle", "minimize"],
        "clipboard.maxAgeHours": [0, 1, 8, 24, 168],
        "notch.shape": ["notch", "pill"],
        "notch.size": ["small", "default", "large", "xlarge"],
        "desktop.launcherStyle": ["simple", "grid"],
        "appearance.digits": ["text", "dots"],
        "appearance.labelFont": ["interface", "mono"],
        "notch.panelOrigin": ["below", "notch"],
        "notch.accentGlyphs": ["off", "overview", "all"],
        "notch.middleAction": ["none", "dashboard", "controlCenter", "notifications", "launcher",
                               "clipboard", "mediaPopup", "playPause", "overview"],
        "notch.rightAction": ["none", "dashboard", "controlCenter", "notifications", "launcher",
                              "clipboard", "mediaPopup", "playPause", "overview"],
        "wallpaper.slideshowSource": ["all", "favourites", "chosen", "folder"],
        "workspaces.mode": ["open", "gapless", "fixed"],
        "workspaces.style": ["numbers", "dots", "pills", "activeDot", "bars"],
        "notch.fullscreen": ["hide", "show"],
        "notch.dockDuplicates": ["keep", "hide"],
        "notch.overviewStyle": ["custom", "simple"],
        "workspaces.count": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
        "weather.unit": ["celsius", "fahrenheit"],
        "lock.fingerprint": ["auto", "on", "off"],
        "lock.securityKey": ["auto", "off"],
        "power.battery.lidAction": ["suspend", "lock", "screenOff", "nothing"],
        "power.ac.lidAction": ["suspend", "lock", "screenOff", "nothing"],
        "power.battery.profile": ["keep", "powerSaver", "balanced", "performance"],
        "power.ac.profile": ["keep", "powerSaver", "balanced", "performance"],
        "power.stayAwakeLimit": ["1h", "unplug", "manual"],
        "power.lowBatteryLevel": [10, 15, 20, 25],
        "updates.checkHours": [0, 6, 12, 24],
        "input.accelProfile": ["adaptive", "flat"],
        "gestures.threeHorizontal": ["workspace", "none"],
        "gestures.fourHorizontal": ["workspace", "none"],
        "gestures.threeUp": ["none", "overview", "launcher", "dashboard", "controlCenter", "notifications", "clipboard", "closePanel", "fullscreen", "float", "close"],
        "gestures.threeDown": ["none", "overview", "launcher", "dashboard", "controlCenter", "notifications", "clipboard", "closePanel", "fullscreen", "float", "close"],
        "gestures.fourUp": ["none", "overview", "launcher", "dashboard", "controlCenter", "notifications", "clipboard", "closePanel", "fullscreen", "float", "close"],
        "gestures.fourDown": ["none", "overview", "launcher", "dashboard", "controlCenter", "notifications", "clipboard", "closePanel", "fullscreen", "float", "close"],
        "gestures.pinchIn": ["none", "overview", "launcher", "dashboard", "controlCenter", "notifications", "clipboard", "closePanel", "fullscreen", "float", "close"],
        "gestures.pinchOut": ["none", "overview", "launcher", "dashboard", "controlCenter", "notifications", "clipboard", "closePanel", "fullscreen", "float", "close"],
        "appearance.fontScale": [0.9, 1, 1.1, 1.25],
        "launcher.searchEngine": ["duckduckgo", "google", "startpage", "wikipedia", "custom"],
        "nightLight.mode": ["off", "manual", "schedule", "sun"],
        "nightLight.lastMode": ["manual", "schedule", "sun"],
        "display.colorFilter": ["grayscale", "deuteranopia", "protanopia", "tritanopia", "invert"]
    })

    function expandHome(path) {
        return path.startsWith("~/") ? Quickshell.env("HOME") + path.slice(1) : path
    }

    // An index loop rather than for…of, like put() below: value() runs in
    // every binding that reads a setting and once per leaf in sanitized(),
    // and the iterator protocol was about half of what a call cost.
    function lookup(source, path) {
        const parts = path.split(".")
        let node = source
        for (let i = 0; i < parts.length; ++i) {
            if (node === null || node === undefined || typeof node !== "object") return undefined
            node = node[parts[i]]
        }
        return node
    }

    function value(path) {
        const stored = lookup(data, path)
        const fallback = lookup(defaults, path)
        if (stored === undefined || stored === null || typeof stored !== typeof fallback) return fallback
        const choices = allowed[path]
        if (choices && choices.indexOf(stored) < 0) return fallback
        return stored
    }

    // A setting was written, per key, after the write, for `setAll` too.
    signal settingChanged(string path, var value)

    // The value a setting starts at: the factory state of a setting is its
    // default.
    function defaultOf(path) {
        return lookup(defaults, path)
    }

    function set(path, newValue) {
        const fallback = lookup(defaults, path)
        if (fallback === undefined || typeof newValue !== typeof fallback) {
            console.warn("buchhwin-shell: rejected setting", path)
            return false
        }
        const choices = allowed[path]
        if (choices && choices.indexOf(newValue) < 0) return false
        if (unchanged(path, newValue)) return true
        const next = nextDocument([path])
        put(next, path, newValue)
        data = next
        if (loaded) scheduleWrite(next)
        else keepEarly(path, newValue)
        settingChanged(path, newValue)
        return true
    }

    // A value that is set already is no change: no new `data` (which would
    // run every value() binding in the shell again), no write and no
    // settingChanged. Undo hands all its keys back at once, a profile switch
    // writes what it holds, and most of that is what is set. Before the file
    // is in it still counts as a change: an early value is laid over the file
    // once it is read, and the file may hold another.
    function unchanged(path, newValue) {
        return loaded && value(path) === newValue
    }

    function put(doc, path, newValue) {
        const parts = path.split(".")
        let node = doc
        for (let i = 0; i < parts.length - 1; ++i) node = node[parts[i]]
        node[parts[parts.length - 1]] = newValue
    }

    // Changes asked for before settings.json has been read - an IPC call or
    // a key at login - are live at once and kept here,
    // then put on top of the file once it is in. Written straight away they
    // were the defaults plus that one change, over the user's whole file.
    property var earlyValues: ({})
    function keepEarly(path, newValue) {
        const next = Object.assign({}, earlyValues)
        next[path] = newValue
        earlyValues = next
    }
    // From the load, so the write goes through the timer (pitfall 3).
    function applyEarly() {
        const paths = Object.keys(earlyValues)
        if (!paths.length) return
        const next = sanitized()
        for (const path of paths) put(next, path, earlyValues[path])
        earlyValues = ({})
        data = next
        dataSanitized = true
        scheduleWrite(next)
    }

    // One write per turn of the event loop, and never from inside the load
    // that is finishing. Two `set` calls in the same turn used to each replace
    // the file, and the first write was dropped in flight; and a `set` from a
    // handler of `loaded` dropped the very read that was being finished -
    // Quickshell logs both as "got operation finished from dropped operation"
    // and the smoke test fails on it. The text is taken when the write is
    // asked for, not when it runs, so a reload that lands in between cannot
    // put older settings back on disk.
    property string pendingText: ""
    function scheduleWrite(next) {
        if (readOnly) return
        pendingText = JSON.stringify(next, null, 2) + "\n"
        writeTimer.restart()
    }

    // settings.json is there but could not be read: a mode the user cannot
    // read, a file root owns after a `sudo nano`, a directory in its place.
    // That used to count as a first start - the shell came up with the
    // defaults, wrote them over the next change, or failed at that without a
    // word, and every change was gone at the next start. The defaults are
    // still all there is to run on, but nothing is written over a file that
    // was not read, and the log says why once. A read that works later (the
    // mode put right, the watch reading it) ends it.
    property bool readOnly: false
    property string readOnlyReason: ""
    // The file did not parse at the first read, so what is set is the
    // defaults, not the user's (until a read of the file that parses).
    property bool defaultsOnly: false
    // What is set is the user's and may be stored elsewhere: LayoutService
    // takes a profile's state from it only then - a state taken from the
    // defaults was stored over the profile being left.
    readonly property bool trusted: loaded && !readOnly && !defaultsOnly
    function refuseWrites(reason) {
        if (!readOnly)
            console.warn("buchhwin-shell: settings.json is not readable (" + reason
                         + "): running on what is set, and changes are not saved until it is")
        readOnly = true
        readOnlyReason = reason
        // A write asked for before the read failed goes with the rest.
        writeTimer.stop()
        pendingText = ""
    }
    // A write that fails (a file the user can read but not replace) says so
    // once per start; the change is live until the shell restarts.
    property bool saveFailedWarned: false
    function noteSaveFailed(reason) {
        if (saveFailedWarned) return
        saveFailedWarned = true
        console.warn("buchhwin-shell: settings.json could not be written (" + reason
                     + "): changes are lost when the shell restarts")
    }
    // The file as last read or written, for the backup LayoutService keeps
    // before the first profile switch of a day: the file itself, keys this
    // version would drop included; "" while there is none. Kept here rather
    // than asked of the FileView, whose text() stays empty for a file that
    // did not exist when it was first read.
    property string fileText: ""
    // The writes of ours the watch has not read back yet, the last few: a read
    // of an older one (A, then B written, the watch still reading A) put A
    // back over B, and a change made then built on A - B's key was lost.
    property var ownWrites: []
    Timer {
        id: writeTimer
        interval: 0
        onTriggered: {
            if (unreadableBackup.running || root.readOnly) return
            settingsFile.setText(root.pendingText)
            root.fileText = root.pendingText
            root.ownWrites = root.ownWrites.concat([root.pendingText]).slice(-4)
        }
    }
    // The copy is as private as the file (see keepPrivate).
    Process {
        id: unreadableBackup
        command: ["sh", "-c", "cp -f -- \"$1\" \"$2\" && chmod 600 -- \"$2\"", "sh",
                  settingsFile.path, settingsFile.path + ".bad"]
        stderr: ErrorLog { label: "SettingsService.unreadableBackup" }
        onExited: if (root.pendingText.length) writeTimer.restart()
    }

    // Several keys in one write - they used to be one write each, which is
    // the race above; now it is one `settingChanged` per key and one write.
    // Migrations that run together use this. True when any key was taken,
    // even if every one of them was set already (see unchanged).
    function setAll(values) {
        const written = []
        let taken = false
        for (const path of Object.keys(values || {})) {
            const newValue = values[path]
            const fallback = lookup(defaults, path)
            if (fallback === undefined || typeof newValue !== typeof fallback) {
                console.warn("buchhwin-shell: rejected setting", path)
                continue
            }
            const choices = allowed[path]
            if (choices && choices.indexOf(newValue) < 0) continue
            taken = true
            if (!unchanged(path, newValue)) written.push(path)
        }
        if (!written.length) return taken
        const next = nextDocument(written)
        for (const path of written) put(next, path, values[path])
        data = next
        if (loaded) scheduleWrite(next)
        else written.forEach(path => keepEarly(path, lookup(next, path)))
        for (const path of written) settingChanged(path, lookup(next, path))
        return true
    }

    // The document a write starts from. The first write after a load
    // rebuilds it from the defaults (sanitized: what the file held that this
    // version does not know goes); every later one copies only the groups on
    // the way to the keys it changes and shares the rest (round 22): the full
    // rebuild ran value() on all ~240 settings for each toggle. `data` is
    // never changed in place either way - a binding holding a group of the
    // old document keeps it as it was.
    property bool dataSanitized: false
    function nextDocument(paths) {
        if (!dataSanitized) {
            dataSanitized = true
            return sanitized()
        }
        const next = Object.assign({}, data)
        for (const path of paths) {
            const parts = path.split(".")
            let node = next
            let old = data
            for (let i = 0; i < parts.length - 1; ++i) {
                old = old ? old[parts[i]] : undefined
                // A group copied once per write, even for two keys in it.
                if (node[parts[i]] === old) node[parts[i]] = Object.assign({}, old)
                node = node[parts[i]]
            }
        }
        return next
    }

    // Rebuild the document from defaults so unknown or malformed keys are dropped.
    function sanitized() {
        const result = {}
        for (const section of Object.keys(defaults)) {
            result[section] = typeof defaults[section] === "object"
                ? sanitizedNode(defaults[section], section) : defaults[section]
        }
        return result
    }

    // Nested groups (such as power.battery) are rebuilt the same way.
    function sanitizedNode(node, prefix) {
        const result = {}
        for (const key of Object.keys(node)) {
            const path = prefix + "." + key
            result[key] = node[key] !== null && typeof node[key] === "object" ? sanitizedNode(node[key], path) : value(path)
        }
        return result
    }

    // A reload can catch the file while it is being replaced (empty, missing or
    // half written). Once loaded, such reads keep the current settings instead
    // of falling back to defaults, which the next change would write to disk.
    function load() {
        const text = settingsFile.text()
        if (loaded && !text.trim().length) return
        // A read that works ends a refusal (refuseWrites), also when the text
        // is the one held already: the mode put right, the file unchanged.
        readOnly = false
        readOnlyReason = ""
        // The watch reads back every write of our own. That text is what
        // `data` already holds (the write timer keeps it as fileText, and the
        // migrations pass a written document through unchanged), and a fresh
        // `data` would re-run every value() binding in the shell for nothing.
        // Nothing is pending from before the load either: earlyValues only
        // fill while `loaded` is still false.
        if (loaded && text === fileText) { ownWrites = []; return }
        if (loaded && ownWrites.indexOf(text) >= 0) return
        fileText = text
        ownWrites = []
        try {
            // The same chain runs on a profile's stored settings and on a
            // shipped profile's when one is entered.
            data = text.trim().length ? LayoutLogic.migrateSettings(JSON.parse(text)) : defaults
            dataSanitized = false
            defaultsOnly = false
        } catch (error) {
            if (loaded) {
                console.warn("buchhwin-shell: settings file unreadable, keeping current settings:", error)
                return
            }
            // A file that never parsed (a typo from a hand edit) is the
            // user's settings all the same: copied aside first, so the next
            // change - which writes the defaults plus that change - does not
            // overwrite the only copy.
            console.warn("buchhwin-shell: settings unreadable, using defaults (kept as settings.json.bad):", error)
            unreadableBackup.running = true
            data = defaults
            dataSanitized = false
            defaultsOnly = true
        }
        applyEarly()
        loaded = true
    }

    // settings.json is the user's alone (0600), like the clipboard's
    // database: it holds where they live (the weather place and its
    // coordinates), and a home that is not 0700 - an older default, a shared
    // or an NFS home - shows every file in it. The atomic write keeps a file's
    // mode through the replace, so this is once at the first read and once
    // after the first write of a start (a file this start created, or a write
    // that crossed the read's chmod). Not from the lock process, which only
    // reads the file and runs no command.
    property bool privateRead: false
    property bool privateWritten: false
    function keepPrivate(written) {
        if (LockLogic.lockProcess(Quickshell) || (written ? privateWritten : privateRead)) return
        if (written) privateWritten = true
        else privateRead = true
        Quickshell.execDetached(["chmod", "600", "--", settingsFile.path])
    }

    // The shell's three directories are the user's alone too, once a start.
    // Only some files in them are made private one by one (this one,
    // layout.json, the clipboard's database, the weather's cache); the rest -
    // state.json with the apps whose notifications are muted, launcher.json
    // with what was started when, the covers of what was played,
    // shortcuts.json with commands that may hold a token - was there for
    // every account to read in a home that is not 0700. `install -d` makes a
    // missing one at 0700 and sets an existing one to it. Nobody else needs
    // them: the lock runs as the user, and the login theme's installer runs
    // as root and copies what it shows. Not from the lock process, as above.
    Component.onCompleted: {
        if (LockLogic.lockProcess(Quickshell)) return
        Quickshell.execDetached(["install", "-d", "-m", "700", "--", Paths.configDir, Paths.stateDir, Paths.cacheDir])
    }

    FileView {
        id: settingsFile
        path: Paths.configDir + "/settings.json"
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onLoaded: { root.load(); root.keepPrivate(false) }
        // Only a file that is not there is a first start; any other failure
        // is a file that is there and must not be replaced (refuseWrites).
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) root.refuseWrites(FileViewError.toString(error))
            root.applyEarly()
            root.loaded = true
        }
        onFileChanged: reload()
        onSaved: root.keepPrivate(true)
        onSaveFailed: error => root.noteSaveFailed(FileViewError.toString(error))
    }
}
