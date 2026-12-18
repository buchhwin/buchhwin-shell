pragma Singleton
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Io
import QtQuick
import "power/BatteryLogic.js" as BatteryLogic
import "power/PowerSourceLogic.js" as PowerSourceLogic
import "lock/LockLogic.js" as LockLogic

// Battery and power profile state from UPower and power-profiles (tuned-ppd), plus low
// battery warnings.
Singleton {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property bool hasBattery: device !== null && device.isLaptopBattery
    readonly property int percent: device ? Math.round(device.percentage * 100) : 0
    // UPower's OnBattery alone is not enough: any online supply clears it, and a UCSI USB-C
    // port can stay "online, charging" with nothing plugged in. A discharging battery is on
    // battery, whatever else is online.
    readonly property bool onBattery: UPower.onBattery || discharging
    // Charging means charging. PendingCharge is a battery held at its charge threshold on the
    // charger: nothing flows and there is no time to full, so it gets the level glyph, the
    // plain ink and "Not charging".
    readonly property bool charging: device !== null && device.state === UPowerDeviceState.Charging
    readonly property bool pendingCharge: device !== null && device.state === UPowerDeviceState.PendingCharge
    readonly property bool full: device !== null && device.state === UPowerDeviceState.FullyCharged
    readonly property bool discharging: device !== null && device.state === UPowerDeviceState.Discharging
    readonly property real secondsRemaining: !device ? 0 : charging
        ? BatteryLogic.secondsToLimit(device.timeToFull, device.percentage * 100, chargeLimit)
        : device.timeToEmpty
    // The kernel's charge stop (a ThinkPad keeps it in its firmware), read when charging starts:
    // the time to full counts to it, not to 100 %. 0 = none known.
    property int chargeLimit: 0
    onChargingChanged: if (charging && hasBattery) limitProc.running = true
    Process {
        id: limitProc
        command: ["sh", "-c", "cat /sys/class/power_supply/BAT*/charge_control_end_threshold 2>/dev/null | head -n 1"]
        stdout: StdioCollector { onStreamFinished: root.chargeLimit = parseInt(text, 10) || 0 }
    }

    readonly property int profile: PowerProfiles.profile
    readonly property bool hasPerformance: PowerProfiles.hasPerformanceProfile

    readonly property string icon: {
        if (!hasBattery) return "󰚥"
        // While charging the glyph still shows the level (the bolt variants of the same ten
        // steps).
        const levels = charging
            ? ["󰢟", "󰢜", "󰂆", "󰂇", "󰂈", "󰢝", "󰂉", "󰢞", "󰂊", "󰂋", "󰂅"]
            : ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
        return levels[Math.max(0, Math.min(10, Math.round(percent / 10)))]
    }

    readonly property string stateLabel: BatteryLogic.stateLabel({ hasBattery: hasBattery, full: full, charging: charging,
                                                                   onBattery: onBattery, pendingCharge: pendingCharge })

    function formatDuration(seconds) {
        if (!seconds || seconds <= 0) return ""
        // The whole rounded first, or 7170 s would read "1 h 60 min".
        const total = Math.round(seconds / 60)
        const hours = Math.floor(total / 60)
        const minutes = total % 60
        return hours > 0 ? hours + " h " + minutes + " min" : minutes + " min"
    }

    readonly property string remainingLabel: {
        const text = formatDuration(secondsRemaining)
        if (!text.length || full || (!charging && !onBattery)) return ""
        return charging ? "full in " + text : text + " left"
    }

    function setProfile(value) {
        if (value === PowerProfile.Performance && !hasPerformance) return
        PowerProfiles.profile = value
    }

    // Low battery warnings, sent through notify-send to the shell's own notification server.
    // Only in the real session: nested tests would notify Plasma about the host battery.
    readonly property bool lowBatteryWarning: SettingsService.value("power.lowBatteryWarning")
    readonly property int lowBatteryLevel: BatteryLogic.lowLevel(SettingsService.value("power.lowBatteryLevel"))
    // The one "low" every surface draws in the danger colour, at the level the warning uses,
    // whether or not warnings are on: it is the user's own idea of "low". Only on battery and
    // not charging.
    readonly property bool low: hasBattery && onBattery && !charging && percent <= lowBatteryLevel
    property var batteryState: ({ fired: {} })
    readonly property string batteryInput: [device !== null && device.ready, hasBattery, charging, onBattery,
                                            percent, lowBatteryWarning, lowBatteryLevel].join(",")
    onBatteryInputChanged: batteryCheck.restart()
    Component.onCompleted: {
        batteryCheck.restart()
        if (charging && hasBattery) limitProc.running = true
        if (lockProcess || !IdleService.realSession) login = 0
        else loginCheck.check()
        sourceCheck.restart()
    }

    // Warnings and the power profile are the shell's. The lock process draws no battery; should
    // it ever pull this service in, these guards keep it inert there, and `lockProcess` comes
    // first so IdleService (lid handling included) is never created there.
    readonly property bool lockProcess: LockLogic.lockProcess(Quickshell)

    function checkBattery() {
        if (lockProcess || !IdleService.realSession || device === null || !device.ready) return
        const discharging = hasBattery && onBattery && !charging && !full
        if (!discharging) dismissBatteryWarnings()
        const result = BatteryLogic.update(batteryState, {
            hasBattery: hasBattery, discharging: discharging, percent: percent,
            enabled: lowBatteryWarning, level: lowBatteryLevel
        })
        batteryState = result.state
        if (!result.warning) return
        dismissBatteryWarnings()
        const text = BatteryLogic.message(result.warning.kind, percent, remainingLabel)
        Quickshell.execDetached(["notify-send", "--app-name=Power", "--icon=" + text.icon,
                                 "--urgency=" + text.urgency, "--", text.title, text.body])
    }

    // An older battery warning is replaced by the next one and closes once the charger is
    // connected.
    function dismissBatteryWarnings() {
        const list = NotificationService.history
        for (let i = list.length - 1; i >= 0; --i) {
            const item = list[i]
            if (item && item.appName === "Power" && BatteryLogic.TITLES.indexOf(item.summary) >= 0) item.dismiss()
        }
    }

    // UPower updates several properties at once; evaluate them together.
    Timer {
        id: batteryCheck
        interval: 500
        onTriggered: root.checkBattery()
    }

    // Separate settings for battery and charger. `source` is "battery" or "ac"; IdleService's
    // idle times, dimming and lid action follow it immediately.
    readonly property string source: PowerSourceLogic.source(hasBattery, onBattery)
    // Source shown in Settings > Power ("" = the active one); IPC can set it.
    property string pageSource: ""

    function sourceValue(name, key) { return SettingsService.value("power." + name + "." + key) }
    function setSourceValue(name, key, value) { return SettingsService.set("power." + name + "." + key, value) }
    function current(key) { return sourceValue(source, key) }

    // The chosen profile of a source is applied when the source changes and when the choice
    // itself changes (real session only), hence `profileChoice` in `sourceInput`.
    readonly property string profileChoice: current("profile")
    readonly property bool sourceReady: device !== null && device.ready
    property var sourceState: ({ source: "", choice: "" })
    readonly property string sourceInput: [sourceReady, source, profileChoice, login].join(",")
    onSourceInputChanged: sourceCheck.restart()

    // Whether this is the shell's first start in the login (1), a restart (0) or not known yet
    // (-1): the first start applies the source's profile, since power-profiles-daemon comes
    // back with whatever it last had. A restarted shell finds the mark (LoginMark).
    property int login: -1
    LoginMark {
        id: loginCheck
        name: "power-profile-login"
        onDecided: first => root.login = first ? 1 : 0
    }

    function checkSource() {
        // The first source waits for the answer.
        if (login < 0 && !sourceState.source.length) return
        const result = PowerSourceLogic.profileChange(sourceState, { ready: sourceReady, source: source, choice: profileChoice,
                                                                     login: login === 1 })
        sourceState = result.state
        if (!result.profile.length || lockProcess || !IdleService.realSession) return
        const profiles = { powerSaver: PowerProfile.PowerSaver, balanced: PowerProfile.Balanced, performance: PowerProfile.Performance }
        setProfile(profiles[result.profile])
    }

    Timer {
        id: sourceCheck
        interval: 500
        onTriggered: root.checkSource()
    }
}
