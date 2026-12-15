pragma Singleton
import Quickshell
import QtQuick
import qs.theme

// Widget catalogue: the widget files in shell/widgets that the notch's strip,
// its band, the dock's pills and the panels' widget tiles load by type. An
// entry is its file, its label and glyph, `options` the file is told apart
// by (three types share SystemStatWidget) and `action`, the panel a click
// opens: the clock opens the dashboard, most others their own popup
// (shell/popups). An empty `action` is a widget that takes its own clicks:
// the tray's icons (each its own app).
//
// `apps` and `start` are the dock's own pieces (shell/dock/Dock.qml).
//
// Until round 26 the entries also carried what the layout editor offered and
// where a desktop widget went (category, sizes, defaults, the dock-only and
// once flags, and `live`, which gave a desktop widget a window of its own).
Singleton {
    readonly property var types: ({
        // The dock's own (shell/dock/Dock.qml): the pinned and running apps,
        // and a start button with the fastfetch Saturn that opens the start
        // menu (shell/startmenu), or the launcher (`dock.startOpens`, see
        // actionOf). Only the dock carries them - the apps need the dock's
        // surface around them.
        // The apps take their size from Settings > Dock (dock.iconSize).
        "apps": { label: "Apps", icon: Icons.window, file: "AppsWidget.qml", action: "",
                  available: true },
        "start": { label: "Start button", icon: Icons.apps, file: "StartWidget.qml", action: "startMenu", available: true },
        "clock": { label: "Clock", icon: "󰥔", file: "ClockWidget.qml",
                   action: "dashboard", available: true },
        "date": { label: "Date", icon: "󰃭", file: "DateWidget.qml",
                  action: "dashboard", available: true },
        // How far the day has gone: 24 dots, one an hour, and what is left.
        "dayProgress": { label: "Day progress", icon: "󱑎", file: "DayProgressWidget.qml",
                         action: "", available: true },
        // The battery lying down, as the drawn capsule is everywhere else
        // (round 21); the upright one stood out in the editor's chips (round 22).
        "battery": { label: "Battery", icon: Icons.battery, file: "BatteryWidget.qml",
                     action: "batteryPopup", available: true },
        "network": { label: "Network", icon: "󰤨", file: "NetworkWidget.qml",
                     action: "networkPopup", available: true },
        "bluetooth": { label: "Bluetooth", icon: "󰂯", file: "BluetoothWidget.qml",
                       action: "bluetoothPopup", available: true },
        "volume": { label: "Volume", icon: "󰕾", file: "VolumeWidget.qml",
                    action: "volumePopup", available: true },
        // The two levels as standing capsules you can drag (LevelWidget):
        // the volume and the brightness, one file told apart by its target.
        "volumeLevel": { label: "Volume slider", icon: "󰕾", file: "LevelWidget.qml",
                         action: "", available: true, options: { target: "volume" } },
        "brightnessLevel": { label: "Brightness slider", icon: "󰃟", file: "LevelWidget.qml",
                             action: "", available: true, options: { target: "brightness" } },
        "vpn": { label: "VPN", icon: "󰖂", file: "VpnWidget.qml",
                 action: "vpnPopup", available: true },
        // A row of dots, as the workspaces are drawn on the island: the 2x2
        // grid it had is Icons.arrange (the editor's glyph until round 26), and beside
        // the control center's four squares the two read as one.
        "workspace": { label: "Workspace", icon: "\u{f01d8}", file: "WorkspaceWidget.qml",
                       action: "", available: true },
        "activeWindow": { label: "Active window", icon: "󰖯", file: "ActiveWindowWidget.qml",
                          action: "", available: true },
        "notificationIndicator": { label: "Notifications", icon: "󰂚", file: "NotificationIndicatorWidget.qml", action: "notifications", available: true },
        "privacy": { label: "Privacy", icon: "󰍬", file: "PrivacyWidget.qml",
                     action: "privacyPopup", available: true },
        // The running countdown - a timer or a Focus session - and the time
        // left; hidden while none runs, a click stops it (TimerService). The
        // notch's strip draws its own chip for this type, and the pill bar
        // shows it on its own while one runs.
        "timer": { label: "Timer", icon: "󰔛", file: "TimerWidget.qml",
                   action: "", available: true },
        "nowPlaying": { label: "Playback", icon: "󰎆", file: "NowPlayingWidget.qml",
                        action: "mediaPopup", available: true },
        "weather": { label: "Weather", icon: "󰖐", file: "WeatherWidget.qml",
                     action: "weatherPopup", available: true },
        "calendarSummary": { label: "Events", icon: "󰸗", file: "CalendarWidget.qml",
                             action: "eventsPopup", available: true },
        "cpu": { label: "CPU", icon: "󰻠", file: "SystemStatWidget.qml",
                 action: "systemPopup", available: true, options: { metric: "cpu" } },
        "ram": { label: "RAM", icon: "󰍛", file: "SystemStatWidget.qml",
                 action: "systemPopup", available: true, options: { metric: "ram" } },
        "colorPicker": { label: "Color picker", icon: "󰈊", file: "ColorPickerWidget.qml",
                         action: "colorPicker", available: true },
        "disk": { label: "Disk", icon: "󰋊", file: "SystemStatWidget.qml",
                  action: "systemPopup", available: true, options: { metric: "disk" } },
        // A way into the control center that is not a keyboard shortcut, and a
        // readout of what is on while it is closed.
        "quickPanel": { label: "Control center", icon: Icons.controlCenter, file: "QuickPanelWidget.qml", action: "controlCenter", available: true },
        // `actionArgs` opens Settings on the updates page rather than at the
        // top of a list of twenty.
        "updates": { label: "Updates", icon: "󰚰", file: "UpdatesWidget.qml",
                     action: "settings", actionArgs: { page: "updates" },
                     available: true },
        // The background apps' icons (the control center's page of that name),
        // a dot on the ones asking for attention; each icon takes its own
        // clicks, its menu opening out of it (TrayService). One look only:
        // the icons are what it is.
        "tray": { label: "Background apps", icon: "󰍜", file: "TrayWidget.qml", action: "", available: true },
        // How hot the CPU is, with the GPU and the fan at large; a click
        // opens the system popup with every sensor (SystemStatsService).
        "temperature": { label: "Temperature", icon: "\u{f050f}", file: "TemperatureWidget.qml",
                         action: "systemPopup", available: true }
    })

    function type(name) {
        return types[name] || null
    }

    // The panel a click on a widget of this type opens. The table's own
    // `action`, but for the start button, which follows Settings > Dock >
    // Start button: read here rather than written into `types`, which every
    // pill reads its entry from - a change would re-evaluate them all.
    function actionOf(name) {
        const entry = types[name]
        if (!entry) return ""
        if (name === "start") return SettingsService.value("dock.startOpens") === "launcher" ? "launcher" : "startMenu"
        return entry.action
    }

    function isAvailable(name) {
        const entry = types[name]
        return entry !== undefined && entry.available && entry.file.length > 0
    }

    function source(name) {
        const entry = types[name]
        return entry && entry.file.length ? Qt.resolvedUrl("../shell/widgets/" + entry.file) : ""
    }
}
