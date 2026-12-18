pragma Singleton
import Quickshell
import QtQuick
import qs.theme

// Widget catalogue: the widget files in shell/widgets that the notch's strip, its band, the
// dock and the panels' widget tiles load by type. An entry is its file, label and glyph,
// `options` the file is told apart by (three types share SystemStatWidget) and `action`, the
// panel a click opens; an empty `action` is a widget that takes its own clicks (the tray).
Singleton {
    readonly property var types: ({
        // The dock's own (shell/dock/Dock.qml): the pinned and running apps, which need the
        // dock's surface around them.
        "apps": { label: "Apps", icon: Icons.window, file: "AppsWidget.qml", action: "" },
        "clock": { label: "Clock", icon: "󰥔", file: "ClockWidget.qml", action: "dashboard" },
        // The battery lying down, as the drawn capsule is everywhere else.
        "battery": { label: "Battery", icon: Icons.battery, file: "BatteryWidget.qml", action: "batteryPopup" },
        "network": { label: "Network", icon: "󰤨", file: "NetworkWidget.qml", action: "networkPopup" },
        "bluetooth": { label: "Bluetooth", icon: "󰂯", file: "BluetoothWidget.qml", action: "bluetoothPopup" },
        "volume": { label: "Volume", icon: "󰕾", file: "VolumeWidget.qml", action: "volumePopup" },
        "vpn": { label: "VPN", icon: "󰖂", file: "VpnWidget.qml", action: "vpnPopup" },
        // A row of dots, as the workspaces are drawn on the island (Icons.arrange would read
        // as one with the control center's four squares).
        "workspace": { label: "Workspace", icon: "\u{f01d8}", file: "WorkspaceWidget.qml", action: "" },
        "notificationIndicator": { label: "Notifications", icon: "󰂚", file: "NotificationIndicatorWidget.qml", action: "notifications" },
        "privacy": { label: "Privacy", icon: "󰍬", file: "PrivacyWidget.qml", action: "privacyPopup" },
        // The running countdown and the time left; hidden while none runs, a click stops it
        // (TimerService). The notch's strip draws its own chip for this type.
        "timer": { label: "Timer", icon: "󰔛", file: "TimerWidget.qml", action: "" },
        "nowPlaying": { label: "Playback", icon: "󰎆", file: "NowPlayingWidget.qml", action: "mediaPopup" },
        "weather": { label: "Weather", icon: "󰖐", file: "WeatherWidget.qml", action: "weatherPopup" },
        "calendarSummary": { label: "Events", icon: "󰸗", file: "CalendarWidget.qml", action: "eventsPopup" },
        "cpu": { label: "CPU", icon: "󰻠", file: "SystemStatWidget.qml",
                 action: "systemPopup", options: { metric: "cpu" } },
        "ram": { label: "RAM", icon: "󰍛", file: "SystemStatWidget.qml",
                 action: "systemPopup", options: { metric: "ram" } },
        "disk": { label: "Disk", icon: "󰋊", file: "SystemStatWidget.qml",
                  action: "systemPopup", options: { metric: "disk" } },
        // The background apps' icons, a dot on the ones asking for attention; each icon takes
        // its own clicks, its menu opening out of it (TrayService).
        "tray": { label: "Background apps", icon: "󰍜", file: "TrayWidget.qml", action: "" },
        // How hot the CPU is, with the GPU and the fan at large; a click opens the system
        // popup with every sensor (SystemStatsService).
        "temperature": { label: "Temperature", icon: "\u{f050f}", file: "TemperatureWidget.qml",
                         action: "systemPopup" }
    })

    function type(name) {
        return types[name] || null
    }

    // The panel a click on a widget of this type opens.
    function actionOf(name) {
        const entry = types[name]
        return entry ? entry.action : ""
    }

    function isAvailable(name) {
        const entry = types[name]
        return entry !== undefined && entry.file.length > 0
    }

    function source(name) {
        const entry = types[name]
        return entry && entry.file.length ? Qt.resolvedUrl("../shell/widgets/" + entry.file) : ""
    }
}
