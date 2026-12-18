import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/weather/WeatherLogic.js" as W

ShellRoot {
    id: root
    FileView { id: forecast; path: Qt.resolvedUrl("../fixtures/openmeteo-forecast.json").toString().replace("file://", ""); blockLoading: true }

    // ---- the cache is the user's alone --------------------------------------
    // Its key is the place's coordinates. Run on a file in the runner's
    // sandboxed cache, never the real one, and without the service: the
    // command it runs, then an atomic write over the file the way the service
    // writes it (QSaveFile keeps the mode of the file it replaces).
    readonly property string cache: Quickshell.env("XDG_CACHE_HOME") || ""
    readonly property string dir: cache + "/weather-privacy"
    readonly property string file: dir + "/weather.json"
    property int step: 0
    Process {
        id: shell
        property string output: ""
        stdout: StdioCollector { onStreamFinished: shell.output = text }
        onExited: next.start()
    }
    Timer { id: next; interval: 20; onTriggered: root.advance() }
    FileView { id: written; atomicWrites: true; printErrors: false; onSaved: next.start() }
    function run(command) {
        shell.output = ""
        shell.command = command
        shell.running = true
    }
    function advance() {
        step += 1
        if (step === 1) {
            run(["sh", "-c", "mkdir -p \"$1\" && printf '{}\\n' > \"$2\" && chmod 644 \"$2\"", "sh", dir, file])
        } else if (step === 2) {
            run(W.privateFileCommand(file))
        } else if (step === 3) {
            run(["stat", "-c", "%a", file])
        } else if (step === 4) {
            T.eq(shell.output.trim(), "600", "a cache from before is made the user's alone")
            written.path = file
            written.setText("{\"version\": 1}\n")
        } else if (step === 5) {
            run(["stat", "-c", "%a", file])
        } else if (step === 6) {
            T.eq(shell.output.trim(), "600", "and stays so through an atomic write")
            run(W.privateFileCommand(dir + "/missing.json"))
        } else if (step === 7) {
            run(["sh", "-c", "[ -e \"$1\" ] && echo made || echo absent", "sh", dir + "/missing.json"])
        } else if (step === 8) {
            T.eq(shell.output.trim(), "absent", "a cache that is not there is not made")
            run(["sh", "-c", "rm -rf -- \"$1\"", "sh", dir])
        } else {
            T.finish("WeatherTest")
        }
    }

    Component.onCompleted: {
        // Requests
        T.eq(W.roundCoordinate(52.51998), 52.52, "coordinates round to two decimals")
        T.eq(W.roundCoordinate(-0.004), -0, "tiny negative rounds to zero")
        const url = W.forecastUrl(52.519, 13.404, "celsius")
        T.ok(url.indexOf("latitude=52.52&longitude=13.4&") > 0, "forecast url uses rounded coordinates")
        T.ok(url.indexOf("temperature_unit=celsius") > 0, "celsius unit")
        T.ok(W.forecastUrl(1, 2, "fahrenheit").indexOf("temperature_unit=fahrenheit") > 0, "fahrenheit unit")
        T.ok(W.forecastUrl(1, 2, "fahrenheit").indexOf("wind_speed_unit=mph") > 0, "miles per hour with fahrenheit")
        T.ok(W.forecastUrl(1, 2, "celsius").indexOf("wind_speed_unit=kmh") > 0, "kilometres per hour with celsius")
        T.ok(W.forecastUrl(1, 2, "kelvin").indexOf("temperature_unit=celsius") > 0, "unknown unit falls back to celsius")
        T.ok(W.geocodeUrl(" Frankfurt am Main&x=1 ").indexOf("name=Frankfurt%20am%20Main%26x%3D1&") > 0, "geocode query is encoded and trimmed")
        T.ok(W.validCoordinates(52.52, 13.4), "valid coordinates")
        T.ok(!W.validCoordinates(0, 0), "null island means unset")
        T.ok(!W.validCoordinates(91, 0), "latitude range")
        T.ok(!W.validCoordinates("52", 13), "strings are not coordinates")

        // Conditions: every WMO code has an English label and day/night icon.
        const codes = [0, 1, 2, 3, 45, 48, 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 71, 73, 75, 77, 80, 81, 82, 85, 86, 95, 96, 99]
        T.ok(codes.every(code => W.condition(code, true).label !== "Unknown" && W.condition(code, false).icon.length > 0), "all WMO codes mapped")
        T.eq(W.condition(0, true).label, "Clear sky", "clear label")
        T.ok(W.condition(0, true).icon !== W.condition(0, false).icon, "clear sky has a night icon")
        T.eq(W.condition(12345, true).label, "Unknown", "unknown code")

        // Parsing
        // 14:45 at the place (the fixture's utc_offset_seconds, +1 h), as an
        // instant: the machine's own zone does not matter.
        const now = new Date(Date.UTC(2026, 2, 10, 13, 45))
        const model = W.parseForecast(forecast.text(), now)
        T.eq(model.current.temperature, 8.4, "current temperature")
        T.eq(model.current.feelsLike, 5.9, "feels like")
        T.eq(model.current.label, "Overcast", "current condition")
        T.eq(model.current.humidity, 71, "humidity")
        T.eq(model.current.max, 10.2, "today's max from daily")
        T.eq(model.current.uv, 2.4, "today's uv")
        T.eq(model.hourly[0].time.getHours(), 14, "hourly starts at the current hour")
        T.eq(model.current.precipitation, model.hourly[0].precipitation, "current rain chance from current hour")
        T.eq(model.hourly.length, 34, "remaining fixture hours are kept")
        // The real reply has seven days of hours (forecast_days=7): the strip keeps 48.
        const week = JSON.parse(forecast.text())
        const firstHour = Date.UTC(2026, 2, 10, 0, 0)
        for (const key of Object.keys(week.hourly)) {
            const values = week.hourly[key]
            if (Array.isArray(values)) week.hourly[key] = Array.from({ length: 7 * 24 }, (_, i) => values[i % values.length])
        }
        week.hourly.time = week.hourly.time.map((_, i) => new Date(firstHour + i * 3600000).toISOString().slice(0, 16))
        const weekHours = W.parseForecast(week, now).hourly
        T.eq([weekHours.length, weekHours[0].time.getHours(), (weekHours[47].at - weekHours[0].at) / 3600000], [48, 14, 47],
             "of a week's hours, the 48 from the current one are kept")
        T.eq(model.daily.length, 7, "seven days")
        T.eq(model.daily[1].date.getDate(), 11, "daily dates are local days")
        T.eq(model.daily[0].sunrise.getHours(), 6, "sunrise parsed")
        T.eq(model.daily[6].max, null, "missing values become null")
        T.eq(model.daily[6].label, "Unknown", "unknown daily code")
        T.eq(W.sampleHours(model.hourly, 3, 8).map(hour => hour.time.getHours()), [14, 17, 20, 23, 2, 5, 8, 11], "three-hour samples")
        T.eq(W.upcomingHours(model.hourly, new Date(Date.UTC(2026, 2, 10, 19, 10)), model.utcOffset)[0].time.getHours(), 20, "cached hours age out")
        // A place six hours behind UTC+1: its strip starts at its own hour, not the machine's.
        const away = JSON.parse(forecast.text())
        away.utc_offset_seconds = -5 * 3600
        const awayModel = W.parseForecast(away, new Date(Date.UTC(2026, 2, 10, 13, 45)))
        T.eq(awayModel.hourly[0].time.getHours(), 8, "a place in another zone starts at its hour")
        T.eq(awayModel.hourly[0].at, Date.UTC(2026, 2, 10, 13, 0), "and the hour is a real instant")
        T.eq(W.upcomingHours(awayModel.hourly, new Date(Date.UTC(2026, 2, 10, 15, 30)), awayModel.utcOffset)[0].time.getHours(), 10,
             "its cached hours age by its clock")
        T.eq(W.upcomingHours([{ time: new Date(2026, 2, 10, 20, 0) }, { time: new Date(2026, 2, 10, 21, 0) }],
                             new Date(2026, 2, 10, 20, 10), undefined).length, 2, "a cache from before keeps the machine's clock")

        T.throwsError(() => W.parseForecast("{not json"), "broken json")
        T.throwsError(() => W.parseForecast({ error: true, reason: "x" }), "provider error")
        T.throwsError(() => W.parseForecast({ current: {} }), "incomplete forecast")

        // Cache round trip keeps dates and key.
        const cached = W.fromCache(W.toCache(model, now, "52.52/13.4/celsius"))
        T.eq(cached.key, "52.52/13.4/celsius", "cache key")
        T.eq(cached.updated.getTime(), now.getTime(), "cache timestamp")
        T.ok(cached.model.hourly[0].time instanceof Date && cached.model.hourly[0].time.getHours() === 14, "cached hour dates revived")
        T.ok(cached.model.daily[0].sunset instanceof Date, "cached daily dates revived")
        T.eq(JSON.parse(W.toCache(model, now, "k")).model.hourly[0].time, "2026-03-10T14:00", "kept as the place's wall clock")
        T.eq(cached.model.hourly[0].at, model.hourly[0].at, "with its instant")
        T.eq(W.fromCache(JSON.stringify({ version: 1, key: "k", updated: 0, model: { hourly: [{ time: "2026-03-10T13:00:00.000Z" }], daily: [] } }))
             .model.hourly[0].time.getTime(), Date.UTC(2026, 2, 10, 13, 0), "an older cache's instants still read")
        T.throwsError(() => W.fromCache(JSON.stringify({ version: 2 })), "unknown cache version")

        // Geocoding
        const places = W.parseGeocode({ results: [
            { name: "Berlin", admin1: "Land Berlin", country: "Deutschland", latitude: 52.52437, longitude: 13.41053 }, // private-data: public
            { name: "Kaputt", latitude: "x", longitude: 1 },
            { name: "Ohne Region", latitude: 1.5, longitude: 2.5 }
        ] })
        T.eq(places.length, 2, "invalid places dropped")
        T.eq(places[0], { name: "Berlin", region: "Land Berlin, Deutschland", lat: 52.52, lon: 13.41 }, "place normalised and rounded")
        T.eq(places[1].region, "", "missing region")
        T.eq(W.parseGeocode({}).length, 0, "no results")

        T.eq(W.formatTemperature(-0.4), "0°", "no negative zero")
        T.eq(W.formatTemperature(17.6), "18°", "rounded temperature")
        T.eq(W.formatTemperature(null), "–", "missing temperature")
        T.eq([W.rainChanceText(19), W.rainChanceText(20), W.rainChanceText(64), W.rainChanceText(null)],
             ["", "20%", "64%", ""], "a rain chance shows from 20 % on, the hours' and the days' alike")
        // Location by IP (ipinfo.io), with a made-up place: city, region and the
        // coordinates rounded like a searched place.
        T.eq(W.parseIpLocation('{"ip":"192.0.2.1","city":"Sampletown","region":"Exampleland","country":"XX","loc":"12.34,56.78"}'),
             { name: "Sampletown", region: "Exampleland, XX", lat: 12.34, lon: 56.78 }, "ipinfo answer read")
        T.eq(W.parseIpLocation({ region: "Exampleland", country: "XX", loc: "12.34,56.78" }).name, "Exampleland",
             "the region stands in for a missing city")
        T.eq([W.parseIpLocation("{nope"), W.parseIpLocation({ city: "A" }), W.parseIpLocation({ city: "A", loc: "1,2,3" }),
              W.parseIpLocation({ city: "A", loc: "120,10" }), W.parseIpLocation({ loc: "10,10" }), W.parseIpLocation(null)],
             [null, null, null, null, null, null], "no place, broken or impossible answers are no answer")
        T.ok(W.IP_LOCATION_URL.indexOf("https://") === 0, "asked over HTTPS")
        // Enter in the city search: only results of the current query.
        const found = [{ name: "Berlin" }, { name: "Bernau" }]
        T.eq(W.firstResultFor("Ber", "Ber", found), found[0], "the current query's first place")
        T.eq(W.firstResultFor(" Ber ", "Ber", found), found[0], "outer spaces are not a new query")
        T.eq(W.firstResultFor("Bern", "Ber", found), null, "the previous query's places are not taken")
        T.eq([W.firstResultFor("Bern", "Bern", []), W.firstResultFor("B", "B", found), W.firstResultFor("", "", found)],
             [null, null, null], "nothing found, or nothing searched")

        T.eq(W.privateFileCommand("/c/weather.json").slice(-1), ["/c/weather.json"], "the cache's path is the last argument")
        // A glyph's colour on the notch's weather page.
        T.eq([W.conditionKind(0), W.conditionKind(0, W.condition(0, false).icon), W.conditionKind(3), W.conditionKind(45)],
             ["sun", "plain", "plain", "plain"], "the sun by day, the moon and clouds plain")
        T.eq([W.conditionKind(61), W.conditionKind(81), W.conditionKind(56), W.conditionKind(73), W.conditionKind(86),
              W.conditionKind(95), W.conditionKind(1234)], ["rain", "rain", "rain", "snow", "snow", "storm", "plain"],
             "rain, snow, a storm, and plain for a code nobody knows")
        // The days' ranges on one scale (the notch's weather page).
        const span = W.tempSpan([{ min: 2, max: 9 }, { min: -1, max: 6 }, { min: null, max: 11 }])
        T.eq(span, { min: -1, max: 11 }, "the coldest and the warmest of them")
        T.eq([W.tempSpan([]), W.tempSpan(null), W.tempSpan([{ min: null, max: NaN }])], [null, null, null], "no figure, no span")
        T.eq([W.spanPart(-1, span), W.spanPart(11, span), W.spanPart(5, span), W.spanPart(40, span)], [0, 1, 0.5, 1],
             "a figure's place on it, held to its ends")
        T.eq([W.spanPart(3, { min: 3, max: 3 }), W.spanPart(null, span), W.spanPart(3, null)], [0.5, 0, 0],
             "one figure stands in the middle; none at the start")
        // A sandbox cache only: the runner sets one under its own temporary
        // directory, and without it nothing here may run.
        if (cache.indexOf("buchhwin-qmltest") < 0) {
            T.ok(false, "XDG_CACHE_HOME is not the test runner's sandbox (" + cache + ")")
            T.finish("WeatherTest")
            return
        }
        advance()
    }
}
