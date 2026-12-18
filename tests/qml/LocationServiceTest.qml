import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T

// The weather's place search and the place by IP (LocationService) run against a stand-in
// curl in the runner's sandboxed cache: no network is used, and every place is invented.
// Enter before the results are in takes the first of them; a search still out when the
// query changes is stopped and the new one started; an automatic place never overrides
// one picked meanwhile; and a curl that cannot start leaves nothing busy.
ShellRoot {
    id: root
    readonly property string base: (Quickshell.env("XDG_CACHE_HOME") || "") + "/location-test"
    readonly property string stubs: base + "/bin"
    property int step: 0
    property int waited: 0
    property int chosen: 0

    Connections {
        target: LocationService
        function onPlaceChosen() { root.chosen += 1 }
    }

    // The stand-in: ipinfo.io's answer for the IP, and for a search a place named after
    // the query, a little late (so a search can be caught while it is out).
    Process {
        id: setup
        command: ["sh", "-c", "mkdir -p \"$1\" && cat > \"$1/curl\" <<'STUB'\n"
            + "#!/bin/sh\n"
            + "for a; do url=$a; done\n"
            + "case $url in\n"
            + "  *ipinfo*) printf '{\"city\":\"Sampletown\",\"region\":\"Sample Region\",\"country\":\"DE\",\"loc\":\"50.1,8.6\"}\\n' ;;\n" // private-data: invented
            + "  *name=*) q=${url#*name=}; q=${q%%&*}; sleep 0.4\n"
            + "    printf '{\"results\":[{\"name\":\"%s Town\",\"latitude\":51.5,\"longitude\":7.5}]}\\n' \"$q\" ;;\n" // private-data: invented
            + "  *) exit 22 ;;\n"
            + "esac\n"
            + "STUB\n"
            + "chmod +x \"$1/curl\"", "sh", root.stubs]
        onExited: code => { T.eq(code, 0, "the stand-in curl is written"); tick.start() }
    }

    Component.onCompleted: {
        // Before anything could ask: never the real curl.
        LocationService.curl = stubs + "/curl"
        setup.running = true
    }

    Timer { id: tick; interval: 50; repeat: true; onTriggered: root.advance() }
    // Waits for `ready`, at most about 4 s.
    function waitFor(ready, what) {
        if (ready) { waited = 0; return true }
        waited += 1
        if (waited > 80) { T.ok(false, "timed out waiting for " + what); tick.stop(); T.finish("LocationServiceTest") }
        return false
    }

    function advance() {
        if (step === 0) {
            if (!waitFor(SettingsService.loaded, "the settings")) return
            T.ok(WeatherService.setLocation("Picked Town", 10, 20), "a place the user picked") // private-data: invented
            T.ok(WeatherService.hasLocation, "is set")
            // An automatic try that answers after the pick: the pick stays.
            LocationService.start(true)
            T.ok(LocationService.detecting, "asking by IP")
            step = 1
        } else if (step === 1) {
            if (!waitFor(!LocationService.detecting, "the automatic answer")) return
            T.eq([WeatherService.locationName, LocationService.autoLocateDone, LocationService.detectError],
                 ["Picked Town", true, ""], "an automatic place never overrides one picked meanwhile")
            LocationService.detectByIp()
            step = 2
        } else if (step === 2) {
            if (!waitFor(!LocationService.detecting, "the asked-for answer")) return
            T.eq([WeatherService.locationName, LocationService.detectError], ["Sampletown", ""], "\"Find my place\" sets it")
            // Enter before the results are in: the search runs at once and its first
            // result is taken when it lands.
            LocationService.search("Berlin")
            T.eq(LocationService.acceptFirst(), false, "nothing to take yet")
            T.eq([LocationService.acceptPending, LocationService.busy], ["Berlin", true], "taken when the results come")
            step = 3
        } else if (step === 3) {
            if (!waitFor(!LocationService.busy, "the search")) return
            T.eq([WeatherService.locationName, LocationService.acceptPending, root.chosen], ["Berlin Town", "", 1],
                 "the first result of that search is the place")
            // A search still out when the query changes: stopped, and the new one runs.
            LocationService.search("Ham")
            LocationService.runSearch()
            T.ok(LocationService.busy, "the first search is out")
            LocationService.search("Hamburg")
            LocationService.acceptFirst()
            step = 4
        } else if (step === 4) {
            if (!waitFor(!LocationService.busy, "the second search")) return
            T.eq([WeatherService.locationName, root.chosen], ["Hamburg Town", 2], "the newer query's place, not the stopped one's")
            // A curl that cannot start: neither "detecting" nor "busy" outlives it.
            LocationService.curl = stubs + "/no-such-curl"
            LocationService.detectByIp()
            LocationService.search("Paris")
            LocationService.acceptFirst()
            step = 5
        } else if (step === 5) {
            if (!waitFor(!LocationService.detecting && !LocationService.busy, "the failed starts")) return
            T.eq([LocationService.detectError, LocationService.error], ["Location by IP unavailable", "Location search unavailable"],
                 "each says it failed")
            T.eq(WeatherService.locationName, "Hamburg Town", "and the place is left alone")
            tick.stop()
            T.finish("LocationServiceTest")
        }
    }
}
