import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQml
import qs.shell.emoji
import qs.shell.launcher
import qs.shell.controlcenter
import qs.shell.notifications
import qs.shell.powermenu
import qs.shell.desktop
import qs.shell.dashboard
import qs.shell.settings
import qs.shell.notch
import qs.shell.dock
import qs.shell.network
import qs.shell.bluetooth
import qs.shell.osd
import qs.shell.clipboard
import qs.shell.wallpaper
import qs.shell.colorpicker
import qs.shell.overview
import qs.shell.switcher
import qs.shell.shortcuts
import qs.shell.popups
import qs.shell.components
import qs.services
import qs.theme
import "services/notch/NotchLogic.js" as NotchLogic
import "services/appearance/AnimationLogic.js" as AnimationLogic
import "services/shortcuts/ShellShortcuts.js" as ShellShortcuts
import "services/display/DisplayLogic.js" as DisplayLogic
import "services/dock/DockLogic.js" as DockLogic
import "services/ipc/IpcLogic.js" as IpcLogic
import "services/settings/SettingsNavLogic.js" as SettingsNav

ShellRoot {
    id: root
    // No hot reload: a deploy changes many files one after another, and a reload on the
    // half-written tree crashed in QWindow::setScreen. The deploy restarts the shell itself
    // once the tree is complete.
    settings.watchFiles: false

    // The services that run from startup rather than from their first use: a singleton is
    // made when something names it, and this list names them. The notification server; the
    // look sent to Hyprland; idle handling and the saved monitor settings; the battery
    // warnings; input; the clipboard history; the wallpaper's accent; the custom shortcuts;
    // the update check; the weather place by IP; the terminal prompt's copy in the accent.
    // Every other service waits for the panel or the key that asks for it.
    readonly property var eager: [NotificationService, AppearanceService, IdleService, PowerService, DisplayService,
                                  InputService, ClipboardService, AdaptiveService,
                                  ShortcutService, UpdatesService,
                                  LocationService, PromptService]
    WallpaperLayer {}
    ScreenCorners {}
    Notch {}
    // Its band while it stands off the top centre.
    NotchReserve {}
    // Dragging it with SUPER+ALT held: an overlay only while it runs.
    NotchDrag {}
    // The notch grown into a bar (SUPER+R): a surface only while it is out.
    NotchBar {}
    // The dock: no surfaces while it is off (Dock.qml).
    Dock {}

    // The scrim is a Top surface and every panel an Overlay one, so the layers keep it
    // under the panels whatever the order here (ScrimLayer.qml). Inside the Top layer a
    // layer rule (`order`) keeps it under the notch, the bar and the dock: its surface is
    // made on every open, after theirs. Built anew whenever the screens change
    // (PanelService, `scrimBuilt`): a screen going away takes the mapped surface with it.
    LazyLoader { source: "shell/components/ScrimLayer.qml"; active: PanelService.scrimBuilt }

    Launcher {}
    // Rarely opened panels are built on their first open (`PanelService.demanded`) and kept
    // until they have been closed for a few minutes (PanelService.releaseAfterMs): built
    // at the start, ten of them held 13.6 MB nested.
    // PanelService.open asks for one that is not there and opens it once it has reported
    // in; each id is in PanelService.lazyPanels. Each is named by its file, not its type: a
    // type named anywhere in this file is compiled at the start, built or not (some 3.5
    // MB). `active` follows `source`, because a LazyLoader builds nothing from a file it
    // gets after it was told to be active. Built from its file, a panel sees the singletons
    // but not this file's ids.
    LazyLoader { source: PanelService.demanded.emoji === true ? "shell/emoji/EmojiPanel.qml" : ""; active: source.length > 0 }
    ControlCenter {}
    NotificationPopupStack {}
    LazyLoader { source: PanelService.demanded.notifications === true ? "shell/notifications/NotificationCenter.qml" : ""; active: source.length > 0 }
    LazyLoader { source: PanelService.demanded.powerMenu === true ? "shell/powermenu/PowerMenu.qml" : ""; active: source.length > 0 }
    LazyLoader { source: PanelService.demanded.shortcutSheet === true ? "shell/shortcuts/ShortcutSheet.qml" : ""; active: source.length > 0 }

    IpcHandler {
        id: emojiIpc
        target: "emoji"
        function toggle(): void { PanelService.toggle("emoji") }
        function open(): void { PanelService.open("emoji") }
        function close(): void { PanelService.close("emoji") }
    }

    IpcHandler {
        id: launcherIpc
        target: "launcher"
        function toggle(): void { PanelService.toggle("launcher") }
        function open(): void { PanelService.open("launcher") }
        function close(): void { PanelService.close("launcher") }
        // Opened with TEXT typed, as if it had been: a nested session can
        // show a query's rows in a screenshot without a keyboard.
        function search(text: string): void { PanelService.open("launcher", { query: text }) }
        // The rows TEXT gives (kind, key, title, subtitle), without opening
        // anything. Conversions and recent files are read in the background:
        // ask again a moment later for them.
        function results(text: string): string { return LauncherService.describe(text) }
    }

    IpcHandler {
        id: controlCenterIpc
        target: "controlCenter"
        function toggle(): void { PanelService.toggle("controlCenter") }
        // A page that is not one of its six (or "" for the overview) is
        // refused, as `settings open` refuses one of Settings'.
        function openPage(page: string): bool {
            if (!IpcLogic.controlCenterPage(page)) return false
            PanelService.open("controlCenter", { page: page })
            return true
        }
        function open(): void { PanelService.open("controlCenter") }
        function close(): void { PanelService.close("controlCenter") }
    }

    IpcHandler {
        id: notificationsIpc
        target: "notifications"
        function toggle(): void { PanelService.toggle("notifications") }
        function open(): void { PanelService.open("notifications") }
        function close(): void { PanelService.close("notifications") }
        function toggleDnd(): void { NotificationService.toggleDnd() }
        function setDnd(mode: string): void { NotificationService.setDnd(mode) }
        function clear(): void { NotificationService.clearAll() }
        // Counts and flags only: no notification titles, bodies or app names
        // (NotificationService.report: why it is quiet, the popups' screen,
        // notices).
        function get(): string {
            return JSON.stringify(Object.assign({ serverWanted: NotificationService.serverWanted,
                                    server: NotificationService.server !== null,
                                    history: NotificationService.history.length,
                                    popups: NotificationService.popups.length,
                                    unread: NotificationService.unread,
                                    dndMode: NotificationService.dndMode,
                                    dndActive: NotificationService.dndActive,
                                    autoSuppressed: NotificationService.autoSuppressed,
                                    suppressed: NotificationService.suppressed,
                                    fullscreenActive: HyprlandService.fullscreenActive }, NotificationService.report()))
        }
        // A popup of the shell's own (NotificationService.postNotice): no
        // sender, no history. For scripts, and for looking at the popups in a
        // nested session, which runs no notification server. False when Do
        // Not Disturb holds it back.
        function notice(summary: string, body: string): bool {
            return NotificationService.postNotice({ summary: summary, body: body }) !== null
        }
    }

    IpcHandler {
        id: powerMenuIpc
        target: "powerMenu"
        function toggle(): void { PanelService.toggle("powerMenu") }
        function open(): void { PanelService.open("powerMenu") }
        function close(): void { PanelService.close("powerMenu") }
    }

    IpcHandler {
        id: settingsIpc
        target: "settings"
        // The character of the motion: balanced, snappy, bouncy or smooth, for the active mode.
        function setAnimationPreset(name: string): bool {
            return AnimationLogic.PRESET_NAMES.indexOf(name) >= 0 && SettingsService.set("appearance.animationPreset", name)
        }
        function setTheme(theme: string): bool { return SettingsService.set("appearance.theme", theme) }
        function themeState(): string {
            return JSON.stringify({ theme: SettingsService.theme, dark: Colors.dark })
        }
        // Not what says where the user is or what they did (the weather place,
        // the calendars, the colours picked, the folders and files used):
        // for those only whether they are set (IpcLogic.privateSetting).
        function get(path: string): string {
            const value = SettingsService.value(path)
            return JSON.stringify(IpcLogic.privateSetting(path)
                ? IpcLogic.withheldAnswer(value, SettingsService.defaultOf(path)) : value)
        }
        // A page id that is not one of Settings' pages is refused (false), so a typo in a
        // script says so instead of opening the last page. A category's id opens it at its
        // top (SettingsNav.resolve).
        function open(page: string): bool {
            if (page.length && !SettingsNav.resolve(page)) return false
            PanelService.open("settings", page.length ? { page: page } : {})
            return true
        }
        // Open on another workspace, Super+I brings it into view instead of closing a
        // window nobody could see (Hyprland keeps Settings where it was opened).
        function toggle(): void {
            if (PanelService.settingsOpen) {
                const window = Hyprland.toplevels.values.find(toplevel => toplevel.title === "Settings"
                    && (toplevel.wayland ? toplevel.wayland.appId : (toplevel.lastIpcObject || {}).class) === "org.quickshell")
                const here = HyprlandService.focusedWorkspace
                if (window && window.workspace && here && window.workspace.id !== here.id) {
                    HyprCompat.dispatch(HyprCompat.commands.focusWindow("0x" + String(window.address).replace(/^0x/, "")))
                    return
                }
            }
            PanelService.toggle("settings")
        }
        function close(): void { PanelService.close("settings") }
        // Settings is a window of its own, not the active panel, so `popup get` never names
        // it: this says whether it is open.
        function isOpen(): bool { return PanelService.isOpen("settings") }
    }

    IpcHandler {
        id: dashboardIpc
        target: "dashboard"
        function toggle(): void { PanelService.toggle("dashboard") }
        // Which cards it has, and its day pane: closed, "list" or "form", with the day. The
        // pane, once built, stays with the panel, so a closed dashboard says closed itself.
        function get(): string {
            const pane = dashboard.wanted && dashboard.paneOpen && dashboard.pane ? dashboard.pane.mode : "closed"
            return JSON.stringify({ cards: LayoutService.dashboardTypes, pane: pane,
                                    day: pane === "closed" ? "" : dashboard.pane.dayKey() })
        }
        function open(): void { PanelService.open("dashboard") }
        // Opens it with the day pane on DAY (YYYY-MM-DD), as a click on that day does.
        function day(day: string): void { PanelService.open("dashboard", { day: day, pane: "day" }) }
        function close(): void { PanelService.close("dashboard") }
    }

    IpcHandler {
        target: "popup"
        // Pill popups by name, centred at a screen x in logical pixels like a
        // pill click (negative: default place below the clock).
        // A plain function, not a property: an IpcHandler exports its
        // properties, and a list cannot cross IPC.
        function isPopup(name: string): bool {
            return ["network", "vpn", "bluetooth", "media", "volume", "battery",
                    "weather", "events", "privacy", "system"].indexOf(name) >= 0
        }
        // An x that is no place (NaN, an infinity) is the default place too.
        function open(name: string, anchorX: real): bool {
            if (!isPopup(name)) return false
            PanelService.open(name + "Popup", isFinite(anchorX) && anchorX >= 0 ? { anchorX: anchorX } : {})
            return true
        }
        // Like open, but the popup grows out of the given rect the way a pill
        // click makes it grow out of the pill. A rect with a NaN or an
        // infinity in it is refused (IpcLogic.originArgs).
        function openAt(name: string, x: real, y: real, width: real, height: real): bool {
            const args = IpcLogic.originArgs(x, y, width, height)
            if (!isPopup(name) || !args) return false
            PanelService.open(name + "Popup", args)
            return true
        }
        function close(): void { PanelService.close() }
        function get(): string { return PanelService.active }
        // Frames the last open of each panel was drawn in (a 220 ms open at 60 Hz is about
        // thirteen), and where the collapsed notch says it is per screen - the place every
        // panel grows out of. Counts and geometry only.
        function frames(): string {
            return JSON.stringify({ openFrames: PanelService.openFrames,
                                    notchOrigin: Quickshell.screens.map(screen => {
                                        const rect = LayoutService.notchRect(screen.name)
                                        return rect ? { screen: screen.width, x: rect.x, w: rect.width } : null
                                    }) })
        }
    }

    // The newer widgets, for checks: the tray, the command widgets and the
    // sensors. Counts, flags and numbers -
    // never an app's name, a command or what it printed.
    IpcHandler {
        target: "widgets"
        function tray(): string { return JSON.stringify(TrayService.status()) }
        // The menu of the N-th app a tray widget shows, at the default place.
        function trayMenu(index: int): bool {
            const item = TrayService.shownItems[index]
            return item ? TrayService.openMenu(item, {}) : false
        }
        function sensors(): string { return JSON.stringify(SystemStatsService.sensorStatus()) }
    }

    IpcHandler {
        target: "weather"
        function refresh(): void { WeatherService.refresh() }
        function setLocation(name: string, lat: real, lon: real): bool { return WeatherService.setLocation(name, lat, lon) }
        function clearLocation(): void { WeatherService.clearLocation() }
        function detectLocation(): void { LocationService.detectByIp() }
        // Whether a place is set, not which: get() handlers return counts and
        // flags, never names (the place is the user's own business).
        function get(): string {
            const current = WeatherService.current
            return JSON.stringify({ status: WeatherService.status, hasLocation: WeatherService.hasLocation,
                                    temperature: current ? current.temperature : null, condition: current ? current.label : "",
                                    hours: WeatherService.hourly.length, days: WeatherService.daily.length })
        }
    }

    IpcHandler {
        target: "calendar"
        function refresh(): void { CalendarService.refresh() }
        // Status and counts only; event titles stay private.
        function get(): string {
            return JSON.stringify({ status: CalendarService.status, calendars: CalendarService.calendarRows.length,
                                    visibleCalendars: CalendarService.visibleCalendarCount,
                                    today: CalendarService.todayEvents.length,
                                    daysWithEvents: Object.keys(CalendarService.eventDays).length,
                                    writableCalendars: CalendarService.newEventCalendars.length,
                                    writeAllowed: CalendarService.writeAllowed, editor: CalendarService.saveState,
                                    eventCheck: CalendarService.identityState, eventCheckReason: CalendarService.identityReason,
                                    joinPreview: CalendarService.joinPreview })
        }
        // Events on a day (YYYY-MM-DD) that carry a meeting link; no titles.
        function meetings(day: string): int {
            const parts = day.split("-").map(Number)
            return CalendarService.eventsFor(new Date(parts[0], parts[1] - 1, parts[2]))
                .filter(event => CalendarService.meetingFor(event) !== null).length
        }
        // Joins the INDEX-th event of a day as its Join button does: the
        // service ("teams", "meet", "zoom", "webex") or "" without a meeting.
        // A test session opens nothing (get's joinPreview says what it would).
        function join(day: string, index: int): string {
            const parts = day.split("-").map(Number)
            const events = CalendarService.eventsFor(new Date(parts[0], parts[1] - 1, parts[2]))
            if (index < 0 || index >= events.length) return ""
            const found = CalendarService.meetingFor(events[index])
            return found && CalendarService.join(events[index]) ? found.service : ""
        }
        // The dashboard's new-event form for today in dry-run mode: saving
        // shows the request that would be sent instead of sending it.
        function editorPreview(): void {
            CalendarService.editorPreview = true
            CalendarService.openEditor(new Date())
        }
        // Synthetic events around today in eventsFor() (month, event list).
        function preview(): void {
            const choices = Colors.accentChoices
            CalendarService.startPreview([choices[0], choices[6], choices[4], choices[1]])
        }
        function stopPreview(): void { CalendarService.previewEvents = null }
        // Number of events on a day (YYYY-MM-DD); no titles.
        function count(day: string): int {
            const parts = day.split("-").map(Number)
            return CalendarService.eventsFor(new Date(parts[0], parts[1] - 1, parts[2])).length
        }
    }

    IpcHandler {
        target: "network"
        function passwordDialog(ssid: string): void { PanelService.open("wifiPassword", { ssid: ssid, security: "WPA2" }) }
        // Flags and counts; no network names, no paths.
        function get(): string {
            return JSON.stringify({ wifi: NetworkService.wifiEnabled, connected: NetworkService.connected,
                                    busy: NetworkService.helperState })
        }
    }

    IpcHandler {
        target: "bluetooth"
        // Sample dialog for tests and screenshots; answers never reach BlueZ.
        function previewPairing(kind: string): void { BluetoothService.previewPairing(kind) }
        function get(): string {
            return JSON.stringify({ available: BluetoothService.available, enabled: BluetoothService.enabled,
                                    agentAllowed: BluetoothService.agentAllowed, agentReady: BluetoothService.agentReady })
        }
    }

    IpcHandler {
        target: "osd"
        // Flags only: shown and the kind.
        function get(): string { return JSON.stringify(osd.osdState()) }
    }

    IpcHandler {
        target: "fingerprint"
        // Read-only fprintd-list; enrolling and deleting are never reachable over IPC.
        function refresh(): void { FingerprintService.refresh() }
        // Unlock mode auto|on|off (applies at the next lock screen conversation).
        function setMode(mode: string): string {
            return FingerprintService.setMode(mode) ? FingerprintService.mode : "invalid mode: use auto, on or off"
        }
        function get(): string {
            return JSON.stringify({ known: FingerprintService.known, available: FingerprintService.available,
                                    enrolled: FingerprintService.fingers.length, trackers: FingerprintService.trackers,
                                    mode: FingerprintService.mode, lidClosed: FingerprintService.lidClosed,
                                    enabledNow: FingerprintService.enabledNow, polkit: FingerprintService.polkitState })
        }
    }

    IpcHandler {
        target: "updates"
        // Read-only check (nested sessions use the dnf cache and never notify).
        function check(): void { UpdatesService.check(false) }
        function open(): void { PanelService.open("settings", { page: "updates" }) }
        // The shell's own check, offline (local git only, no network).
        function checkShell(): void { UpdatesService.checkShell(true) }
        // Counts only, no package names.
        function get(): string {
            return JSON.stringify({ checking: UpdatesService.checking, packagesKnown: UpdatesService.result.packagesKnown,
                                    packages: UpdatesService.packages.length, flatpaks: UpdatesService.flatpaks.length,
                                    lastCheck: UpdatesService.lastCheck, message: UpdatesService.message,
                                    offline: UpdatesService.result.offline, realSession: UpdatesService.realSession,
                                    notify: UpdatesService.notifyEnabled, upgrading: UpdatesService.upgrading,
                                    shell: { known: UpdatesService.shell.known, repo: UpdatesService.shell.repo,
                                             behind: UpdatesService.shell.behind, ahead: UpdatesService.shell.ahead,
                                             dirty: UpdatesService.shell.dirty, updatable: UpdatesService.shellUpdatable,
                                             checking: UpdatesService.shellChecking } })
        }
    }

    IpcHandler {
        target: "health"
        // session-check.sh and doctor.sh in their --json modes, read-only, as
        // Settings > About runs them, and what the shell knows on top.
        function check(): void { HealthService.check(true) }
        // Levels, sections, texts and actions; whether a command is there, not the command.
        function get(): string {
            return JSON.stringify({ running: HealthService.running, lastRun: HealthService.lastRun, summary: HealthService.summary,
                                    items: HealthService.items.map(item => ({ id: item.id, level: item.level, section: item.section,
                                                                              text: item.text, action: item.action,
                                                                              command: item.command.length > 0 })) })
        }
    }

    IpcHandler {
        id: shortcutsIpc
        target: "shortcuts"
        // Super+F1: the read-only sheet of every combination.
        function toggleSheet(): void { PanelService.toggle("shortcutSheet") }
        function openSheet(): void { PanelService.open("shortcutSheet") }
        function refresh(): void { ShortcutService.refresh() }
        function get(): string {
            return JSON.stringify({ binds: ShortcutService.binds.length, loading: ShortcutService.loading })
        }
    }

    IpcHandler {
        id: overviewIpc
        target: "overview"
        function toggle(): void { PanelService.toggle("overview") }
        function open(): void { PanelService.open("overview") }
        function close(): void { PanelService.close("overview") }
    }

    // The dock (shell/dock/Dock.qml, DockService). `toggle` is Super+Shift+D:
    // an off dock is switched on, one the key showed goes again, any other is
    // shown with the keyboard on it. `get` and `rects` are counts, flags and
    // places - never an app's name or a window's title.
    IpcHandler {
        id: dockIpc
        target: "dock"
        function toggle(): void {
            const result = DockService.toggleFromKey()
            if (result === "on") osd.showMessage("Dock on", Icons.dock)
            // A fullscreen window hides the dock; the key changes nothing then
            // (DockService), and says so instead of seeming to do nothing.
            else if (result === "fullscreen") osd.showMessage("No dock over fullscreen", Icons.dock)
        }
        function reveal(): void { DockService.reveal() }
        function conceal(): void { DockService.conceal() }
        function setEnabled(on: bool): bool { return SettingsService.set("dock.enabled", on) }
        function setOption(key: string, value: string): bool {
            const parsed = DockLogic.optionValue(key, value)
            return parsed !== null && SettingsService.set("dock." + key, parsed)
        }
        // By index, as `rects` lists them.
        function activate(index: int): bool {
            const app = DockService.items[index]
            return app ? DockService.activate(app.key) : false
        }
        function menu(index: int): bool {
            const name = DockLogic.revealTarget(DockService.focusedName(), DockService.screenNames)
            const app = DockService.items[index]
            const list = DockService.rectsOn[name] || []
            return app && list[index] ? DockService.openMenu(app.key, name, list[index]) : false
        }
        // The previews of an app's windows, as the pointer on its icon shows them (for a
        // check that cannot hover the dock); "" ends them.
        function preview(index: int): bool {
            const name = DockLogic.revealTarget(DockService.focusedName(), DockService.screenNames)
            const app = DockService.items[index]
            const list = DockService.rectsOn[name] || []
            if (!app || !list[index]) { DockService.dropPreview(); return false }
            return DockService.showPreview(name, app.key, list[index]) === true
        }
        function rects(): string { return DockService.describeRects() }
        function get(): string { return DockService.describe() }
    }

    // The touchpad's swipes (hypr/hyprland.lua): the overview, the launcher,
    // and the open panel closed.
    IpcHandler {
        id: gesturesIpc
        target: "gestures"
        function overview(): void { PanelService.toggle("overview") }
        function launcher(): void { PanelService.toggle("launcher") }
        function closePanel(): void { PanelService.close() }
    }

    IpcHandler {
        id: colorPickerIpc
        target: "colorPicker"
        // The list, and the pick itself. `pick` opens the overlay; what it
        // lands on is the pointer's business, so there is nothing to pass.
        function toggle(): void { PanelService.toggle("colorPicker") }
        function open(): void { PanelService.open("colorPicker") }
        function close(): void { PanelService.close("colorPicker") }
        function pick(): void { PanelService.close("colorPicker"); ColorPickerService.open() }
        function cancel(): void { ColorPickerService.close() }
        // Counts and state only: a picked colour is the user's, and the list
        // of them says what they have been looking at.
        function get(): string {
            return JSON.stringify({ open: PanelService.isOpen("colorPicker"),
                                    picking: ColorPickerService.active,
                                    ready: ColorPickerService.ready,
                                    screens: ColorPickerService.frames.length,
                                    history: ColorPickerService.history.length })
        }
    }

    IpcHandler {
        id: wallpaperPickerIpc
        target: "wallpaperPicker"
        function toggle(): void { PanelService.toggle("wallpaperPicker") }
        function open(): void { PanelService.open("wallpaperPicker") }
        function close(): void { PanelService.close("wallpaperPicker") }
        // Counts only: no file names or paths.
        function get(): string {
            return JSON.stringify({ open: PanelService.isOpen("wallpaperPicker"),
                                    images: WallpaperService.images.length,
                                    favourites: WallpaperService.favourites.length })
        }
    }

    IpcHandler {
        id: switcherIpc
        target: "switcher"
        function next(): void { SwitcherService.next() }
        function previous(): void { SwitcherService.previous() }
        function confirm(): void { SwitcherService.confirm() }
        function cancel(): void { SwitcherService.cancel() }
        function get(): string { return SwitcherService.describe() }
    }

    IpcHandler {
        id: clipboardIpc
        target: "clipboard"
        function toggle(): void { PanelService.toggle("clipboard") }
        function open(): void { PanelService.open("clipboard") }
        function close(): void { PanelService.close("clipboard") }
        function get(): string {
            return JSON.stringify({ enabled: ClipboardService.enabled, entries: ClipboardService.entries.length })
        }
    }

    IpcHandler {
        id: brightnessIpc
        target: "brightness"
        // The brightness keys: one 5 % step through brightnessctl, then the re-read
        // (BrightnessService.step). hyprland.lua sends them as global shortcuts.
        function up(): void { BrightnessService.step(1) }
        function down(): void { BrightnessService.step(-1) }
        // A change made outside the shell is seen through the udev monitor
        // (BrightnessService), after its debounce; this is the read at once.
        function refresh(): void { BrightnessService.refresh() }
        // Shows a level (0-1) without writing it, so the OSD can be seen in a
        // nested session: the backlight belongs to the host, and a test must
        // never drive it.
        // `refresh` puts the truth back.
        function preview(value: real): void {
            if (!BrightnessService.available || !isFinite(value)) return
            BrightnessService.current = Math.round(Math.max(0, Math.min(1, value)) * BrightnessService.maximum)
        }
        function get(): string {
            return JSON.stringify({ available: BrightnessService.available, value: BrightnessService.value })
        }
    }

    IpcHandler {
        id: workspacesIpc
        target: "workspaces"
        // `Super+N` and `Super+Shift+N` come here rather than dispatching a
        // plain `workspace N`, because only the shell knows which monitor has
        // the focus - and with workspaces per monitor, N means "the Nth of
        // that monitor". The binds keep a `|| hyprctl dispatch` tail, so a
        // session without a running shell still switches the old way.
        function switchTo(local: int): void { HyprlandService.switchLocal(local) }
        function move(local: int): void { HyprlandService.moveLocal(local) }
        // The neighbouring workspace of the monitor under the focus - the pip
        // beside the lit one, one new one past the last (Super+Page Up/Down;
        // HyprlandService.stepWorkspace) - and with the window along
        // (Super+Shift+Page Up/Down). The wheel's binds have a function of
        // their own, "down" or "up": checks.py binds holds an action to one
        // combination.
        function next(): void { HyprlandService.stepWorkspace(1) }
        function previous(): void { HyprlandService.stepWorkspace(-1) }
        function moveNext(): void { HyprlandService.stepWindow(1) }
        function movePrevious(): void { HyprlandService.stepWindow(-1) }
        function scroll(direction: string): void { HyprlandService.stepWorkspace(direction === "up" ? -1 : 1) }
        function get(): string {
            return JSON.stringify({ focusedMonitor: HyprlandService.focusedMonitorName,
                                    order: HyprlandService.monitorList.map(m => m.name),
                                    active: HyprlandService.monitorList.map(m =>
                                        m.name + ":" + HyprlandService.activeWorkspaceOn(m.name)),
                                    offsets: HyprlandService.monitorList.map(m =>
                                        m.name + ":" + HyprlandService.offsetFor(m.name)) })
        }
    }

    // The screen zoom (Super and + / - / 0; ScreenEffectsService): one step
    // in or out along its ladder, back to 100 %, or a factor of 1 to 8 - with
    // the OSD saying when it is off again.
    IpcHandler {
        id: zoomIpc
        target: "zoom"
        function increase(): void { ScreenEffectsService.zoomBy(1); root.zoomOsd() }
        function decrease(): void { ScreenEffectsService.zoomBy(-1); root.zoomOsd() }
        function reset(): void { ScreenEffectsService.resetZoom(); root.zoomOsd() }
        function set(factor: real): void { ScreenEffectsService.setZoom(factor); root.zoomOsd() }
        function get(): string {
            return JSON.stringify({ factor: ScreenEffectsService.zoom, zoomed: ScreenEffectsService.zoomed })
        }
    }
    // Only once the zoom is off: Hyprland zooms around the pointer, and the message would
    // be zoomed off screen by the very zoom it reports. The control center's tile says the
    // factor.
    function zoomOsd() {
        if (!ScreenEffectsService.zoomed) osd.showMessage("Zoom off", "󰍊")
    }

    // Window actions on the active window.
    IpcHandler {
        id: windowIpc
        target: "window"
        // Super+C: floating at a size of its own, centred, or back into the
        // layout (HyprlandService.toggleFloating).
        function toggleFloating(): void { HyprlandService.toggleFloating("") }
    }

    // The keyboard passthrough (Super+Esc in and out; HyprlandService): every
    // key to the window in front until it is left. `leave` is the way out
    // from a script, and works whoever went in.
    IpcHandler {
        target: "passthrough"
        function enter(): void { HyprlandService.setPassthrough(true) }
        function leave(): void { HyprlandService.setPassthrough(false) }
        function toggle(): void { HyprlandService.setPassthrough(!HyprlandService.passthrough) }
        function get(): string {
            return JSON.stringify({ active: HyprlandService.passthrough, auto: HyprlandService.passthroughAuto,
                                    byShell: HyprlandService.passByShell })
        }
    }

    // A Citrix session over the desk's screens side by side (the launcher,
    // Settings > Shortcuts): a floating window as large as the external
    // screens together, and back into the layout. The OSD says what came of it.
    IpcHandler {
        target: "citrix"
        function span(): void { HyprlandService.spanCitrix() }
        function unspan(): void { HyprlandService.unspanCitrix() }
        function get(): string { return JSON.stringify(HyprlandService.spanReport()) }
    }
    Connections {
        target: HyprlandService
        // A refused span says so by its sign before its words.
        function onSpanFinished(message: string, ok: bool) { osd.showMessage(message, ok ? "󰍺" : Icons.warning) }
    }

    IpcHandler {
        target: "power"
        function lidClosed(): void { IdleService.lidClosed() }
        function lidOpened(): void { IdleService.lidOpened() }
        // off, 1h, unplug (only with a charger in) or manual; false when it
        // cannot start now. Not remembered as the quick switches' choice.
        function stayAwake(mode: string): bool { return IdleService.holdAwake(mode) }
        // The battery popup's switch and the control center's tile.
        function toggleStayAwake(): bool { return IdleService.toggleStayAwake() }
        function get(): string {
            const settings = name => ({ screenOff: PowerService.sourceValue(name, "screenOffMinutes"), lock: PowerService.sourceValue(name, "lockMinutes"),
                                        suspend: PowerService.sourceValue(name, "suspendMinutes"), dim: PowerService.sourceValue(name, "dimBeforeScreenOff"),
                                        lid: PowerService.sourceValue(name, "lidAction"), profile: PowerService.sourceValue(name, "profile") })
            return JSON.stringify({ source: PowerService.source, hasBattery: PowerService.hasBattery,
                                    screenOff: IdleService.screenOffMinutes, lock: IdleService.lockMinutes, suspend: IdleService.suspendMinutes,
                                    dim: IdleService.dimBeforeScreenOff, lid: IdleService.lidAction, profileChoice: PowerService.profileChoice,
                                    lockBeforeSleep: IdleService.lockBeforeSleep, lidClosed: DisplayService.lidClosed,
                                    stayAwake: IdleService.stayAwake, stayAwakeMode: IdleService.stayAwakeMode,
                                    stayAwakeLeft: IdleService.stayAwakeSubtitle, stayAwakeLimit: IdleService.stayAwakeLimit,
                                    stateLabel: PowerService.stateLabel,
                                    animationMode: Animations.mode,
                                    realSession: IdleService.realSession,
                                    battery: settings("battery"), ac: settings("ac") })
        }
    }

    IpcHandler {
        id: displaysIpc
        target: "displays"
        function get(): string {
            return JSON.stringify({ dirty: DisplayService.dirty, confirming: DisplayService.confirming, countdown: DisplayService.countdown,
                                    // Which Hyprland dialect the shell settled on. A wrong guess here
                                    // is silent and total - every keyword is rejected for the life of
                                    // the session - so it is worth being able to read it.
                                    dialect: HyprCompat.dialect,
                                    monitors: DisplayService.monitors.map(m => m.name + " " + m.width + "x" + m.height + "@" + Math.round(m.refresh)
                                        + " " + m.x + "," + m.y + " x" + m.scale + " t" + m.transform + (m.disabled ? " off" : "")
                                        + (m.mirror ? " mirror:" + m.mirror : "")),
                                    // The edited copy as well as the live state. Without it the
                                    // only way to see what a drag or an arrow-key nudge did was
                                    // to read a row on the page, which a nested test cannot.
                                    draft: DisplayService.draft.map(m => m.name + " " + m.x + "," + m.y
                                        + " x" + m.scale + " t" + m.transform + (m.disabled ? " off" : "")
                                        + (m.mirror ? " mirror:" + m.mirror : "")),
                                    mirrors: DisplayService.mirrorNames })
        }
        // A scale a saved file may ask for too (DisplayLogic.validScale,
        // 0.5-3): `Number()` alone let NaN or 0 through into the draft, and
        // from there into the monitor rule.
        function setScale(name: string, scale: string): void {
            if (DisplayLogic.validScale(scale)) DisplayService.setScale(name, scale)
        }
        function setPosition(name: string, x: int, y: int): void { DisplayService.setPosition(name, x, y) }
        function setTransform(name: string, transform: int): void { DisplayService.setTransform(name, transform) }
        function apply(): bool { return DisplayService.apply() }
        function keep(): bool { return DisplayService.keep() }
        function revert(): bool { return DisplayService.revert() }
        // Settings > Displays' Mirror into the draft ("" for none); apply and
        // keep as for the rest of the page.
        function setMirror(name: string, source: string): bool { return DisplayService.setMirror(name, source) }
    }

    IpcHandler {
        id: notchIpc
        target: "notch"
        // Nested sessions cannot hover: expand the notch on the focused
        // screen like a hover, collapse it again.
        function expand(): void {
            const screen = PanelService.focusedScreen()
            if (screen) NotchService.expand(screen.name)
        }
        function collapse(): void { NotchService.collapse() }
        // Synthetic now-playing row for screenshots; controls stay disabled.
        function previewMedia(enabled: bool): void { NotchService.mediaPreview = enabled }
        function setOption(key: string, value: string): bool {
            // Checked first as SettingsService.set checks, so that a refused value is no
            // warning in the log.
            const step = (path, next) => {
                const fallback = SettingsService.defaultOf(path)
                const choices = SettingsService.allowed[path]
                if (fallback === undefined || typeof next !== typeof fallback || (choices && choices.indexOf(next) < 0)) return false
                return SettingsService.set(path, next)
            }
            if (key === "panelOrigin") return step("notch.panelOrigin", value)
            if (key === "reserve") return step("notch.reserve", value === "true")
            return false
        }
        // The notch held by SUPER and the left button let go (tests; the
        // drop itself comes from hyprland.lua through
        // NotchService.dragSignalPath): it lands.
        function dragEnd(): void { NotchService.letGo() }
        // Where a screen's notch stands, without a pointer (tests, scripts):
        // along the top, 0-1 of the screen's width, 0.5 home.
        function place(screen: string, edge: string, offset: real): bool {
            if (!Quickshell.screens.some(item => item.name === screen) || NotchLogic.PLACE_EDGES.indexOf(edge) < 0
                    || !(offset >= 0 && offset <= 1)) return false
            NotchService.commitPlace(screen, { edge: edge, offset: offset })
            return true
        }
        function home(screen: string): bool { return place(screen, "top", 0.5) }
        // The notch grown into a band across the top (SUPER+R): on the focused screen, or a
        // named one on or off (tests).
        function bar(): void {
            const screen = PanelService.focusedScreen()
            if (screen) NotchService.toggleBar(screen.name)
        }
        function setBar(screen: string, on: bool): bool {
            if (!Quickshell.screens.some(item => item.name === screen)) return false
            return NotchService.setBar(screen, on)
        }
        // A page of the open notch (start, media, weather, calendar, timer, notes, system),
        // on the focused screen's or else the one open: false while none is open, and for a
        // page it does not page through (switched off, or nothing to show).
        function page(name: string): bool {
            const screen = PanelService.focusedScreen()
            const focused = screen ? screen.name : ""
            const state = NotchService.states[focused] || null
            const open = state && state.expanded ? focused
                : Object.keys(NotchService.states).find(key => NotchService.states[key] && NotchService.states[key].expanded) || ""
            return open.length > 0 && NotchService.showPage(open, name)
        }
        // Mode, settings and per screen what is shown (row ids and sizes, no
        // titles; the open notch's page and the pages it pages through).
        function get(): string { return NotchService.describe() }
    }

    IpcHandler {
        target: "timer"
        // A countdown in the notch: "5m", "90s", "1h30m", "1:30" or minutes.
        function start(duration: string): bool { return TimerService.startText(duration) }
        function stop(): void { TimerService.stopTimer() }
        // Running, the seconds left, what it counts ("timer") and every run
        // with its seconds left. No label, there is none.
        function get(): string {
            return JSON.stringify({ running: TimerService.running, remaining: Math.ceil(TimerService.remaining / 1000),
                                    kind: TimerService.kind, runs: TimerService.describe() })
        }
    }

    IpcHandler {
        id: audioIpc
        target: "audio"
        // The volume keys (global shortcuts from hypr/hyprland.lua): one 5 % step of the
        // default output, up to 100 % as wpctl's -l 1.0 keeps it, and the two mutes.
        // Without a bound default node yet, wpctl does it.
        function up(): void { if (!AudioService.stepVolume(AudioService.sink, 0.05)) Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "5%+"]) }
        function down(): void { if (!AudioService.stepVolume(AudioService.sink, -0.05)) Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%-"]) }
        function mute(): void { if (AudioService.sink && AudioService.sink.audio) AudioService.toggleMute(AudioService.sink); else Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]) }
        // The microphone key: every microphone, and pressed again the ones it muted
        // (AudioService.micKey; with one microphone or the setting off, the default, wpctl
        // without a bound node).
        function micMute(): void { AudioService.micKey() }
        // Stream and sink ids: no app names, and no node names - a Bluetooth
        // sink's carries the headphones' address (IpcLogic.sinkIds).
        function get(): string {
            const sinks = AudioService.sinks
            return JSON.stringify({ ready: AudioService.ready, sinkCount: sinks.length, sinks: IpcLogic.sinkIds(sinks),
                                    streams: AudioService.playbackStreams.map(item => ({ id: item.id })),
                                    micInUse: AudioService.micInUse,
                                    sources: AudioService.sources.length, micMuted: AudioService.micMuted })
        }
    }

    // The media keys (global shortcuts from hypr/hyprland.lua): the player the shell shows and
    // controls (MprisService.active, the one picked with a chip), not playerctl's most recent
    // one; with no player known here, playerctl's.
    IpcHandler {
        id: mediaIpc
        target: "media"
        function toggle(): void { if (MprisService.active) MprisService.togglePlaying(); else Quickshell.execDetached(["playerctl", "play-pause"]) }
        function next(): void { if (MprisService.active) MprisService.next(); else Quickshell.execDetached(["playerctl", "next"]) }
        function previous(): void { if (MprisService.active) MprisService.previous(); else Quickshell.execDetached(["playerctl", "previous"]) }
    }

    DashboardPanel { id: dashboard }
    LazyLoader { source: PanelService.demanded.wifiPassword === true ? "shell/network/WifiDialog.qml" : ""; active: source.length > 0 }
    LazyLoader { source: PanelService.demanded.pairing === true ? "shell/bluetooth/PairingDialog.qml" : ""; active: source.length > 0 }
    Osd { id: osd }
    // While the keys go to a window (the keyboard passthrough): the chip that
    // says so. No surface the rest of the time; its file is read the first
    // time and kept, as the panels' are.
    LazyLoader {
        readonly property bool passing: HyprlandService.passthrough
        property bool seen: false
        onPassingChanged: if (passing) seen = true
        source: seen || passing ? "shell/shortcuts/PassthroughChip.qml" : ""
        active: passing && source.length > 0
    }
    LazyLoader { source: PanelService.demanded.clipboard === true ? "shell/clipboard/ClipboardPanel.qml" : ""; active: source.length > 0 }
    LazyLoader { source: PanelService.demanded.wallpaperPicker === true ? "shell/wallpaper/WallpaperPicker.qml" : ""; active: source.length > 0 }
    Overview {}
    Switcher {}
    // Settings is let go with its page: a FloatingWindow hides without destroying anything,
    // so its window, render thread, GL context and scene graph would stay for the session.
    // The window goes when the page does (SettingsPanel keeps it while it holds a draft),
    // and the next open builds it again (~40 ms).
    LazyLoader {
        id: settingsLoader
        source: PanelService.demanded.settings === true ? "shell/settings/SettingsPanel.qml" : ""
        active: source.length > 0
    }
    Connections {
        target: settingsLoader.item
        ignoreUnknownSignals: true
        function onPageKeptChanged() { if (!settingsLoader.item.pageKept) Qt.callLater(root.releaseSettings) }
    }
    function releaseSettings() {
        const item = settingsLoader.item
        if (!item || item.pageKept || item.shown || PanelService.settingsOpen) return
        PanelService.release("settings")
    }
    NetworkPopup {}
    VpnPopup {}
    BluetoothPopup {}
    MediaPopup {}
    VolumePopup {}
    BatteryPopup {}
    WeatherPopup {}
    EventsPopup {}
    PrivacyPopup {}
    SystemPopup {}
    // A tray widget's menu, out of the icon it was opened from: built the
    // first time a menu opens (a right click on a tray widget's icon).
    LazyLoader { source: PanelService.demanded.trayMenu === true ? "shell/popups/TrayMenuPopup.qml" : ""; active: source.length > 0 }
    // Built on their first open, not at the start: a panel is built whether it opens or not
    // (5-10 MB nested), and these may never open. PanelService asks for them (`demanded`)
    // and opens them once they are there; a feature switched off lets its panel go again.
    // The dock's menu: only with a dock, which a right click needs.
    LazyLoader {
        readonly property bool feature: SettingsService.value("dock.enabled") === true
        onFeatureChanged: if (!feature) PanelService.release("dockMenu")
        source: feature && PanelService.demanded.dockMenu === true ? "shell/dock/DockMenu.qml" : ""
        active: source.length > 0
    }
    ColorPickerPopup {}
    ColorPickerOverlay {}

    // ---- keyboard shortcuts straight from Hyprland --------------------------
    // Each `shell("…")` bind in hypr/hyprland.lua is a Hyprland global shortcut that lands
    // here and runs the IPC function of the same name
    // (services/shortcuts/ShellShortcuts.js), without starting a process per key press. The
    // touchpad's swipes send one too (ShellShortcuts.SWIPES).
    readonly property var shortcutTargets: ({
        shortcuts: shortcutsIpc,
        launcher: launcherIpc, controlCenter: controlCenterIpc, settings: settingsIpc,
        notifications: notificationsIpc, dashboard: dashboardIpc, powerMenu: powerMenuIpc,
        overview: overviewIpc, wallpaperPicker: wallpaperPickerIpc, colorPicker: colorPickerIpc,
        switcher: switcherIpc, clipboard: clipboardIpc, emoji: emojiIpc,
        workspaces: workspacesIpc, brightness: brightnessIpc, audio: audioIpc, media: mediaIpc,
        gestures: gesturesIpc, dock: dockIpc, displays: displaysIpc,
        zoom: zoomIpc, window: windowIpc,
        notch: notchIpc
    })
    function runShortcut(name) {
        const call = ShellShortcuts.parse(name)
        const handler = call ? shortcutTargets[call.target] : null
        if (!handler || typeof handler[call.fn] !== "function") {
            console.warn("buchhwin-shell: unknown shortcut", name)
            return
        }
        handler[call.fn].apply(handler, call.args)
    }
    Variants {
        model: ShellShortcuts.names()
        GlobalShortcut {
            required property string modelData
            appid: ShellShortcuts.APPID
            name: modelData
            description: modelData
            onPressed: if (ShellShortcuts.runsOn(modelData, true)) root.runShortcut(modelData)
            onReleased: if (ShellShortcuts.runsOn(modelData, false)) root.runShortcut(modelData)
        }
    }
}
