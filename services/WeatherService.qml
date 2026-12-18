pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "weather/WeatherLogic.js" as Logic
import "appearance/TimeFormat.js" as TimeFormat
import "lock/LockLogic.js" as LockLogic

// Weather from Open-Meteo for the chosen city. Requests run only while some UI tracks the
// weather; the last forecast is cached so the dashboard has data offline. Coordinates and
// URLs never go to the log.
Singleton {
    id: root

    readonly property bool enabled: SettingsService.value("weather.enabled")
    readonly property string locationName: SettingsService.value("weather.locationName")
    readonly property real lat: SettingsService.value("weather.lat")
    readonly property real lon: SettingsService.value("weather.lon")
    readonly property string unit: SettingsService.value("weather.unit")
    // Every half hour.
    readonly property int refreshMinutes: 30
    readonly property bool hasLocation: locationName.length > 0 && Logic.validCoordinates(lat, lon)
    readonly property string locationKey: hasLocation ? Logic.roundCoordinate(lat) + "/" + Logic.roundCoordinate(lon) + "/" + unit : ""

    // The lock process only shows what the shell fetched: it reads the shell's cache and
    // follows it while locked, and never fetches or writes itself.
    readonly property bool lockProcess: LockLogic.lockProcess(Quickshell)

    property int trackers: 0
    property var model: null
    property var updated: null
    property string cacheKey: ""
    property bool loading: false
    property bool failed: false
    // noLocation | disabled | loading | ok | stale (offline, showing cache) | error
    readonly property string status: !enabled ? "disabled"
        : !hasLocation ? "noLocation"
        : model && cacheKey === locationKey ? (failed ? "stale" : "ok")
        : loading ? "loading" : failed ? "error" : "loading"
    readonly property bool hasData: enabled && hasLocation && model !== null && cacheKey === locationKey

    readonly property var current: hasData ? model.current : null
    readonly property var daily: hasData ? model.daily : []
    readonly property var hourly: hasData ? Logic.upcomingHours(model.hourly, clock.date, model.utcOffset) : []
    readonly property string updatedText: updated
        ? TimeFormat.time(updated, SettingsService.twelveHourClock, ":") : ""

    function formatTemperature(value) { return Logic.formatTemperature(value) }
    function sampleHours(step, count) { return Logic.sampleHours(hourly, step, count) }

    function track() {
        trackers += 1
        refreshIfStale()
    }
    function untrack() { trackers = Math.max(0, trackers - 1) }

    function refreshIfStale() {
        if (!updated || cacheKey !== locationKey || Date.now() - updated.getTime() > 10 * 60000) refresh()
    }

    function refresh() {
        if (lockProcess || !enabled || !hasLocation) return
        if (fetchProc.running) {
            if (fetchProc.requestKey === locationKey) return
            // A request for another place is stopped, and this one starts once it has exited
            // (stopped and started in one turn, the new run could be lost).
            fetchProc.stale = true
            fetchProc.running = false
            return
        }
        loading = true
        fetchProc.stale = false
        fetchProc.requestKey = locationKey
        fetchProc.command = ["curl", "-fsS", "--max-time", "15", Logic.forecastUrl(lat, lon, unit)]
        fetchProc.running = true
    }

    function setLocation(name, latitude, longitude) {
        if (!String(name).trim().length || !Logic.validCoordinates(latitude, longitude)) return false
        SettingsService.setAll({ "weather.lat": Logic.roundCoordinate(latitude),
                                 "weather.lon": Logic.roundCoordinate(longitude),
                                 "weather.locationName": String(name).trim() })
        return true
    }

    function clearLocation() {
        SettingsService.setAll({ "weather.locationName": "", "weather.lat": 0, "weather.lon": 0 })
        model = null
        cacheKey = ""
        updated = null
        cacheFile.setText("")
    }

    // Location, latitude and longitude are written one after another; wait for the last of
    // them before fetching.
    onLocationKeyChanged: {
        failed = false
        locationSettle.restart()
    }
    Timer {
        id: locationSettle
        interval: 200
        onTriggered: if (root.locationKey.length && root.trackers > 0) root.refresh()
    }

    SystemClock { id: clock; precision: SystemClock.Hours; enabled: WallClock.ticking }

    // A resume and a network that comes back are reasons to fetch again
    // (WeatherLogic.refreshWanted), but only for something that shows it.
    function refreshFor(reason) {
        if (trackers > 0 && Logic.refreshWanted(reason, failed, updated ? updated.getTime() : 0, Date.now())) refresh()
    }
    Connections {
        target: WallClock
        function onJumped() { root.refreshFor("jump") }
    }
    // The lock process shows the weather too, and must not start the network service there
    // (with its own nmcli monitor).
    Connections {
        target: root.lockProcess ? null : NetworkService
        function onConnectedChanged() { if (NetworkService.connected) root.refreshFor("online") }
    }

    Process {
        id: fetchProc
        stderr: ErrorLog { label: "WeatherService.fetchProc" }
        // The place this run was started for.
        property string requestKey: ""
        // Stopped for another place, which is fetched once this run is gone.
        property bool stale: false
        stdout: StdioCollector {
            onStreamFinished: {
                // Failed requests (offline) produce no output; onExited flags them. A stopped
                // request's output may be cut off.
                if (fetchProc.stale || fetchProc.requestKey !== root.locationKey || !text.trim().length) return
                try {
                    const parsed = Logic.parseForecast(text)
                    const now = new Date()
                    root.model = parsed
                    root.cacheKey = fetchProc.requestKey
                    root.updated = now
                    root.failed = false
                    cacheFile.setText(Logic.toCache(parsed, now, fetchProc.requestKey) + "\n")
                } catch (error) {
                    root.failed = true
                    console.warn("buchhwin-shell: weather response unusable")
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.loading = false
            if (fetchProc.stale) {
                Qt.callLater(root.refresh)
                return
            }
            if (exitCode !== 0) root.failed = true
        }
        // A curl that cannot start ends with neither output nor `exited`: "loading" must not
        // outlive it. Judged a turn later, once an `exited` that came with it has run.
        onRunningChanged: if (!running) Qt.callLater(root.fetchGone)
    }
    function fetchGone() {
        if (fetchProc.running || !loading) return
        loading = false
        if (fetchProc.stale) refresh()
        else failed = true
    }

    Timer {
        interval: root.refreshMinutes * 60000
        repeat: true
        // Not with the screens off, where nobody sees it (the lock with the screens on shows
        // the weather, so it goes on there); they come back to a forecast asked for again
        // when it is old.
        running: !root.lockProcess && root.trackers > 0 && root.hasLocation && root.enabled
            && !LockStateService.screensOff
        onTriggered: root.refresh()
    }
    Connections {
        target: root.lockProcess ? null : LockStateService
        function onScreensOffChanged() { if (!LockStateService.screensOff) root.refreshFor("jump") }
    }

    // The cache holds the place's coordinates and is the user's alone
    // (WeatherLogic.privateFileCommand): set at the first read and after every write - an
    // atomic write keeps the mode of the file it replaces, but makes a new one at 0644.
    property bool cacheChecked: false
    function keepCachePrivate() {
        if (lockProcess) return
        Quickshell.execDetached(Logic.privateFileCommand(cacheFile.path))
    }

    FileView {
        id: cacheFile
        path: Paths.cacheDir + "/weather.json"
        atomicWrites: true
        printErrors: false
        // The lock's process follows the shell's writes to it.
        watchChanges: root.lockProcess
        onFileChanged: reload()
        onSaved: root.keepCachePrivate()
        onLoaded: {
            if (!root.cacheChecked) {
                root.cacheChecked = true
                root.keepCachePrivate()
            }
            // The shell keeps the forecast it fetched; the lock process takes each new cache
            // the shell writes.
            if ((root.model !== null && !root.lockProcess) || !text().trim().length) return
            try {
                const cached = Logic.fromCache(text())
                root.model = cached.model
                root.updated = cached.updated
                root.cacheKey = cached.key
            } catch (error) {
                // A missing or outdated cache simply means no offline data.
            }
        }
    }
}
