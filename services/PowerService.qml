pragma Singleton
import Quickshell
import Quickshell.Services.UPower
import QtQuick
import "power/BatteryLogic.js" as BatteryLogic
import "power/PowerSourceLogic.js" as PowerSourceLogic
import "lock/LockLogic.js" as LockLogic

// Battery and power profile state from UPower and power-profiles (tuned-ppd),
// plus low battery warnings and the lighter effects on battery.
Singleton {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property bool hasBattery: device !== null && device.isLaptopBattery
    readonly property int percent: device ? Math.round(device.percentage * 100) : 0
    // UPower's OnBattery alone is not enough: it is false as soon as any power
    // supply reports itself online, and on laptops with UCSI a USB-C port can
    // stay "online, charging" with nothing plugged in - the panel said
    // "Plugged in" and the mains power settings applied while the battery ran
    // down at 13 W. A battery that is discharging is on battery, whatever else
    // is online.
    readonly property bool onBattery: UPower.onBattery || discharging
    // Charging means charging. PendingCharge is a battery held at its charge
    // threshold on the charger (a laptop with charge thresholds set stops at
    // the upper one): nothing flows, there is no time to full, and it used to
    // read "Charging" in green all day on a docked laptop. It gets the level
    // glyph and the plain ink, and says "Not charging".
    readonly property bool charging: device !== null && device.state === UPowerDeviceState.Charging
    readonly property bool pendingCharge: device !== null && device.state === UPowerDeviceState.PendingCharge
    readonly property bool full: device !== null && device.state === UPowerDeviceState.FullyCharged
    readonly property bool discharging: device !== null && device.state === UPowerDeviceState.Discharging
    readonly property real secondsRemaining: device ? (charging ? device.timeToFull : device.timeToEmpty) : 0

    readonly property int profile: PowerProfiles.profile
    readonly property bool hasPerformance: PowerProfiles.hasPerformanceProfile
    // The profile's glyph, the one its choice wears in the pickers (leaf,
    // half and full speedometer): the control center's chip drew the
    // Performance one whatever was set (round 21).
    readonly property string profileIcon: profile === PowerProfile.PowerSaver ? "󰌪"
        : profile === PowerProfile.Performance ? "󰓅" : "󰾅"
    readonly property string profileLabel: profile === PowerProfile.PowerSaver ? "Power saver"
        : profile === PowerProfile.Performance ? "Performance" : "Balanced"

    readonly property string icon: {
        if (!hasBattery) return "󰚥"
        // While charging the glyph still shows the level (the bolt variants of
        // the same ten steps); one bolt for every level hid how full it was.
        const levels = charging
            ? ["󰢟", "󰢜", "󰂆", "󰂇", "󰂈", "󰢝", "󰂉", "󰢞", "󰂊", "󰂋", "󰂅"]
            : ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
        return levels[Math.max(0, Math.min(10, Math.round(percent / 10)))]
    }

    readonly property string stateLabel: BatteryLogic.stateLabel({ hasBattery: hasBattery, full: full, charging: charging,
                                                                   onBattery: onBattery, pendingCharge: pendingCharge })

    function formatDuration(seconds) {
        if (!seconds || seconds <= 0) return ""
        // The whole rounded first (round 22): 7170 s rounded its minutes on
        // their own and said "1 h 60 min".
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

    // Low battery warnings (Settings > Power), sent through notify-send to the
    // shell's own notification server. Only in the real session: nested tests
    // would otherwise notify Plasma about the host battery.
    readonly property bool lowBatteryWarning: SettingsService.value("power.lowBatteryWarning")
    readonly property int lowBatteryLevel: BatteryLogic.lowLevel(SettingsService.value("power.lowBatteryLevel"))
    // The one "low" every surface draws in the danger colour: the bar widget,
    // the battery popup, the control center's tile and Power page, the clock's
    // hint and the notch's status block. They used to keep thresholds of their
    // own (15 % in three places, 20 and 10 at the clock) while the warning came
    // at the level chosen here, so the battery could be red without a warning
    // or warned about while still drawn in the plain ink. The level counts
    // whether or not the warnings are switched on: it is the user's own idea
    // of "low". Only on battery and not charging - 12 % on the charger is not
    // a problem.
    readonly property bool low: hasBattery && onBattery && !charging && percent <= lowBatteryLevel
    property var batteryState: ({ fired: {} })
    readonly property string batteryInput: [device !== null && device.ready, hasBattery, charging, onBattery,
                                            percent, lowBatteryWarning, lowBatteryLevel].join(",")
    onBatteryInputChanged: batteryCheck.restart()
    Component.onCompleted: {
        batteryCheck.restart()
        if (lockProcess || !IdleService.realSession) login = 0
        else loginCheck.check()
        sourceCheck.restart()
    }

    // The lock screen's process (lock.qml) only shows the battery. Warnings and
    // the power profile are the shell's, and asking IdleService from there
    // started a second one in the lock process, lid handling included
    // (LockLogic.lockProcess). `lockProcess` comes first so that IdleService
    // is never even created there.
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

    // An older battery warning is replaced by the next one and closes once
    // the charger is connected.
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

    // `source` is "battery" or "ac": the power profile is chosen per source
    // (Settings > Power).
    readonly property string source: PowerSourceLogic.source(hasBattery, onBattery)
    function profileFor(name) { return SettingsService.value("power." + name + ".profile") }
    function setProfileFor(name, value) { return SettingsService.set("power." + name + ".profile", value) }

    // The idle times, dimming and the lid action are one set, on battery and
    // plugged in alike. Kept where the battery's set was (power.battery), so
    // a stored set reads as it is.
    function idleValue(key) { return SettingsService.value("power.battery." + key) }
    function setIdleValue(key, value) { return SettingsService.set("power.battery." + key, value) }

    // The chosen profile of a source is applied when the source changes and
    // when the choice itself changes (real session only). The second half is
    // why `profileChoice` is in `sourceInput`: without it the timer never ran
    // for a setting the user had just changed, so choosing "Performance" for
    // the charger while on the charger did nothing until the next unplug.
    readonly property string profileChoice: profileFor(source)
    readonly property bool sourceReady: device !== null && device.ready
    property var sourceState: ({ source: "", choice: "" })
    readonly property string sourceInput: [sourceReady, source, profileChoice, login].join(",")
    onSourceInputChanged: sourceCheck.restart()

    // Whether this is the shell's first start in the login (1), a restart (0)
    // or not known yet (-1): the first start applies the source's profile,
    // because power-profiles-daemon comes back with whatever it last had. A
    // restarted shell finds the mark (LoginMark).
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
