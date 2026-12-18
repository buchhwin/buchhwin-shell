pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "weather/WeatherLogic.js" as Logic

// City search for the weather location (Open-Meteo geocoding) and the approximate place by IP
// address (ipinfo.io). The chosen place is stored only in settings.json, rounded to ~1 km.
Singleton {
    id: root
    property string query: ""
    property var results: []
    // The query `results` answer, which lags `query` by the debounce and the request.
    property string resultsQuery: ""
    // Enter pressed before the current query's results were in: the first of them is taken
    // when they come (acceptFirst).
    property string acceptPending: ""
    // A place was chosen from the search (the field clears itself on it).
    signal placeChosen()
    property bool busy: false
    property string error: ""
    // The request tool, a property so a test can put a stand-in in its place
    // (LocationServiceTest).
    property string curl: "curl"

    // By IP: on request ("Find my place"), and by itself while no place is set - never over
    // one the user chose, never in a nested test session. ipinfo.io sees the address it is
    // asked from. Only once the network is up: the session starts before the Wi-Fi connects.
    // A failed automatic try is repeated when the network comes back, a few times at most.
    readonly property bool nested: Quickshell.env("BUCHHWIN_NESTED") === "1"
    readonly property bool wantsAutoLocate: SettingsService.loaded && !nested
        && WeatherService.enabled && !WeatherService.hasLocation && NetworkService.connected
    readonly property int autoLocateLimit: 3
    property int autoLocateTries: 0
    property bool autoLocateDone: false
    property bool detecting: false
    property bool detectingAutomatically: false
    property string detectError: ""
    onWantsAutoLocateChanged: tryAutoLocate()
    Component.onCompleted: tryAutoLocate()

    function tryAutoLocate() {
        if (!wantsAutoLocate || autoLocateDone || autoLocateTries >= autoLocateLimit || ipProc.running) return
        autoLocateTries += 1
        start(true)
    }

    function detectByIp() { start(false) }

    function start(automatic) {
        if (ipProc.running) return
        detectError = ""
        detecting = true
        detectingAutomatically = automatic
        ipProc.exitCode = -1
        ipProc.running = true
    }

    // The answer, judged in one place once curl's output and exit are both in.
    function finish(exitCode, text) {
        detecting = false
        if (exitCode !== 0) { detectError = "Location by IP unavailable"; return }
        const place = Logic.parseIpLocation(text)
        if (!place) { detectError = "Could not tell where this connection is"; return }
        // A place picked while the request was out wins over an automatic one.
        if (detectingAutomatically && WeatherService.hasLocation) { autoLocateDone = true; return }
        if (!WeatherService.setLocation(place.name, place.lat, place.lon)) { detectError = "Unusable location"; return }
        if (detectingAutomatically) autoLocateDone = true
    }

    function search(text) {
        query = String(text || "").trim()
        error = ""
        if (acceptPending !== query) acceptPending = ""
        if (query.length < 2) {
            results = []
            resultsQuery = ""
            debounce.stop()
            return
        }
        debounce.restart()
    }

    function select(result) {
        if (!result) return false
        const ok = WeatherService.setLocation(result.name, result.lat, result.lon)
        if (ok) {
            results = []
            resultsQuery = ""
            query = ""
            acceptPending = ""
            placeChosen()
        }
        return ok
    }

    // Enter in the search field: the first place found for what it says now. A search still
    // waiting or out runs at once and the place is taken when it lands.
    function acceptFirst() {
        const first = Logic.firstResultFor(query, resultsQuery, results)
        if (first) return select(first)
        if (query.length < 2) return false
        acceptPending = query
        if (debounce.running) { debounce.stop(); runSearch() }
        return false
    }

    Timer {
        id: debounce
        interval: 350
        onTriggered: root.runSearch()
    }

    // A search still out is stopped, and the next one starts once it has exited (stopped and
    // started in one turn, the new run could be lost).
    function runSearch() {
        if (searchProc.running) {
            searchProc.stale = true
            searchProc.running = false
            return
        }
        if (query.length < 2) { busy = false; return }
        searchProc.stale = false
        searchProc.requestQuery = query
        searchProc.command = [root.curl, "-fsS", "--max-time", "10", Logic.geocodeUrl(query)]
        busy = true
        searchProc.exitCode = -1
        searchProc.running = true
    }

    Process {
        id: ipProc
        stderr: ErrorLog { label: "LocationService.ipProc" }
        command: [root.curl, "-fsS", "--max-time", "8", Logic.IP_LOCATION_URL]
        // The output may arrive before or after the exit; judge once both are in.
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        function done() {
            if (outputDone && exitCode >= 0) root.finish(exitCode, output)
        }
        stdout: StdioCollector { onStreamFinished: { ipProc.output = text; ipProc.outputDone = true; ipProc.done() } }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        onExited: code => { exitCode = code; done() }
        // A curl that cannot start ends with neither output nor `exited`: "detecting" must
        // not outlive it. Judged a turn later, once an `exited` that came with it has run.
        onRunningChanged: if (!running) Qt.callLater(() => {
            if (!ipProc.running && ipProc.exitCode < 0 && root.detecting) root.finish(1, "")
        })
    }

    Process {
        id: searchProc
        stderr: ErrorLog { label: "LocationService.searchProc" }
        // The query this run was started for.
        property string requestQuery: ""
        // Stopped for a newer query, which starts once this run is gone.
        property bool stale: false
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        function done() {
            if (stale || !outputDone || exitCode < 0) return
            root.busy = false
            if (requestQuery !== root.query) return
            if (exitCode !== 0) {
                root.results = []
                root.resultsQuery = requestQuery
                root.acceptPending = ""
                root.error = "Location search unavailable"
                return
            }
            try {
                root.results = Logic.parseGeocode(output)
                root.resultsQuery = requestQuery
                root.error = root.results.length ? "" : "No location found"
            } catch (parseError) {
                root.results = []
                root.resultsQuery = requestQuery
                root.error = "Unreadable response"
            }
            if (root.acceptPending === requestQuery) {
                root.acceptPending = ""
                const first = Logic.firstResultFor(root.query, root.resultsQuery, root.results)
                if (first) root.select(first)
            }
        }
        stdout: StdioCollector { onStreamFinished: { searchProc.output = text; searchProc.outputDone = true; searchProc.done() } }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        onExited: code => {
            exitCode = code
            if (stale) Qt.callLater(root.runSearch)
            else done()
        }
        // One that cannot start ends with neither output nor `exited`: the search is answered
        // as a failed one, or the next one started, so "busy" does not outlive it.
        onRunningChanged: if (!running) Qt.callLater(() => {
            if (searchProc.running || searchProc.exitCode >= 0) return
            if (searchProc.stale) { root.runSearch(); return }
            searchProc.exitCode = 1
            searchProc.outputDone = true
            searchProc.done()
        })
    }
}
