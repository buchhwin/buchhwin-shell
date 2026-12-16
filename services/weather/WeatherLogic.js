.pragma library

// Pure helpers for Open-Meteo (https://open-meteo.com, no API key). The
// service owns processes and state; everything here is unit tested.

var forecastEndpoint = "https://api.open-meteo.com/v1/forecast"
var geocodeEndpoint = "https://geocoding-api.open-meteo.com/v1/search"

// Two decimals (~1 km) are plenty for a forecast and keep requests coarse.
function roundCoordinate(value) {
    return Math.round(Number(value) * 100) / 100
}

function validCoordinates(lat, lon) {
    return typeof lat === "number" && typeof lon === "number" && isFinite(lat) && isFinite(lon)
        && Math.abs(lat) <= 90 && Math.abs(lon) <= 180 && !(lat === 0 && lon === 0)
}

function forecastUrl(lat, lon, unit) {
    const params = [
        "latitude=" + roundCoordinate(lat),
        "longitude=" + roundCoordinate(lon),
        "current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day",
        "hourly=temperature_2m,precipitation_probability,weather_code,is_day",
        "daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max,uv_index_max",
        "timezone=auto",
        "forecast_days=7",
        "wind_speed_unit=" + (unit === "fahrenheit" ? "mph" : "kmh"),
        "temperature_unit=" + (unit === "fahrenheit" ? "fahrenheit" : "celsius")
    ]
    return forecastEndpoint + "?" + params.join("&")
}

function geocodeUrl(name) {
    return geocodeEndpoint + "?name=" + encodeURIComponent(String(name).trim()) + "&count=8&language=en&format=json"
}

// Open-Meteo returns local wall-clock times ("2026-09-16T20:45") for the
// requested timezone. Parse the parts explicitly instead of relying on engine
// specific Date string parsing.
function parseLocalTime(text) {
    const match = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/.exec(String(text || ""))
    if (!match) return null
    return new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]),
                    Number(match[4] || 0), Number(match[5] || 0))
}

// The instant (ms) a place's wall-clock text names, from the response's
// utc_offset_seconds (round 22): timezone=auto gives the place's clock, and
// a place in another zone than the machine's (a city set for a trip) had
// its hourly strip start at the machine's hour. Null without an offset. The
// offset is the place's now; an hour past a DST switch in the forecast is
// one off, which only a cache kept across that night would show.
function instantOf(text, offsetSeconds) {
    const match = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/.exec(String(text || ""))
    if (!match || typeof offsetSeconds !== "number" || !isFinite(offsetSeconds)) return null
    return Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]), Number(match[4] || 0), Number(match[5] || 0))
        - offsetSeconds * 1000
}

// The start of the place's hour that holds `nowMs`, as an instant; with no
// offset known the machine's hour, as before.
function hourStartAt(nowMs, offsetSeconds) {
    if (typeof offsetSeconds !== "number" || !isFinite(offsetSeconds)) {
        const now = new Date(nowMs)
        return new Date(now.getFullYear(), now.getMonth(), now.getDate(), now.getHours()).getTime()
    }
    const shift = offsetSeconds * 1000
    return Math.floor((nowMs + shift) / 3600000) * 3600000 - shift
}

// WMO weather interpretation codes -> English label and Nerd Font icon.
var conditions = {
    0: { label: "Clear sky", day: "󰖙", night: "󰖔" },
    1: { label: "Mainly clear", day: "󰖕", night: "󰼱" },
    2: { label: "Partly cloudy", day: "󰖕", night: "󰼱" },
    3: { label: "Overcast", day: "󰖐", night: "󰖐" },
    45: { label: "Fog", day: "󰖑", night: "󰖑" },
    48: { label: "Freezing fog", day: "󰖑", night: "󰖑" },
    51: { label: "Light drizzle", day: "󰖗", night: "󰖗" },
    53: { label: "Drizzle", day: "󰖗", night: "󰖗" },
    55: { label: "Heavy drizzle", day: "󰖗", night: "󰖗" },
    56: { label: "Freezing drizzle", day: "󰙿", night: "󰙿" },
    57: { label: "Freezing drizzle", day: "󰙿", night: "󰙿" },
    61: { label: "Light rain", day: "󰖗", night: "󰖗" },
    63: { label: "Rain", day: "󰖖", night: "󰖖" },
    65: { label: "Heavy rain", day: "󰖖", night: "󰖖" },
    66: { label: "Freezing rain", day: "󰙿", night: "󰙿" },
    67: { label: "Freezing rain", day: "󰙿", night: "󰙿" },
    71: { label: "Light snow", day: "󰖘", night: "󰖘" },
    73: { label: "Snow", day: "󰼶", night: "󰼶" },
    75: { label: "Heavy snow", day: "󰼶", night: "󰼶" },
    77: { label: "Snow grains", day: "󰖘", night: "󰖘" },
    80: { label: "Light rain showers", day: "󰼳", night: "󰖗" },
    81: { label: "Rain showers", day: "󰖖", night: "󰖖" },
    82: { label: "Violent rain showers", day: "󰖖", night: "󰖖" },
    85: { label: "Snow showers", day: "󰼴", night: "󰖘" },
    86: { label: "Heavy snow showers", day: "󰼶", night: "󰼶" },
    95: { label: "Thunderstorm", day: "󰖓", night: "󰖓" },
    96: { label: "Thunderstorm with hail", day: "󰙾", night: "󰙾" },
    99: { label: "Thunderstorm with hail", day: "󰙾", night: "󰙾" }
}

function condition(code, isDay) {
    const entry = conditions[code]
    if (!entry) return { label: "Unknown", icon: "󰖐" }
    return { label: entry.label, icon: isDay === false ? entry.night : entry.day }
}

// What the sky does, for a glyph's colour (the open notch's weather page,
// Colors.weather*): "sun", "rain", "snow", "storm", or "plain" for clouds,
// fog, a clear night and what is not known. `icon` is the glyph the forecast
// carries: a clear or mainly clear hour after dark wears the moon, no sun.
function conditionKind(code, icon) {
    const entry = conditions[code]
    if (!entry) return "plain"
    if (code >= 95) return "storm"
    if ((code >= 71 && code <= 77) || code === 85 || code === 86) return "snow"
    if (code >= 51) return "rain"
    if (code <= 2) return icon !== undefined && icon === entry.night && entry.night !== entry.day ? "plain" : "sun"
    return "plain"
}

function numberAt(list, index) {
    const value = list ? list[index] : undefined
    return typeof value === "number" && isFinite(value) ? value : null
}

// Normalised model used by the UI. Throws on anything that is not a usable
// forecast so the service can keep its previous data.
function parseForecast(json, now) {
    const data = typeof json === "string" ? JSON.parse(json) : json
    if (!data || typeof data !== "object") throw new Error("empty forecast")
    if (data.error) throw new Error("provider error")
    const current = data.current
    const hourly = data.hourly
    const daily = data.daily
    if (!current || typeof current.temperature_2m !== "number" || !hourly || !Array.isArray(hourly.time)
            || !daily || !Array.isArray(daily.time))
        throw new Error("incomplete forecast")

    const currentIsDay = current.is_day !== 0
    const currentCondition = condition(current.weather_code, currentIsDay)
    // `time` stays the place's wall clock for the labels; `at` is the real
    // instant the strip is cut by (instantOf).
    const offset = typeof data.utc_offset_seconds === "number" && isFinite(data.utc_offset_seconds) ? data.utc_offset_seconds : null
    const nowMs = now instanceof Date ? now.getTime()
        : offset !== null && instantOf(current.time, offset) !== null ? instantOf(current.time, offset)
        : (parseLocalTime(current.time) || new Date()).getTime()
    const startAt = hourStartAt(nowMs, offset)

    const hours = []
    for (let i = 0; i < hourly.time.length; ++i) {
        const time = parseLocalTime(hourly.time[i])
        if (!time) continue
        const at = offset !== null ? instantOf(hourly.time[i], offset) : time.getTime()
        if (at < startAt) continue
        const code = numberAt(hourly.weather_code, i)
        const cond = condition(code, numberAt(hourly.is_day, i) !== 0)
        hours.push({
            time: time,
            at: at,
            temperature: numberAt(hourly.temperature_2m, i),
            precipitation: numberAt(hourly.precipitation_probability, i),
            code: code,
            label: cond.label,
            icon: cond.icon
        })
        if (hours.length >= 48) break
    }

    const days = []
    for (let i = 0; i < daily.time.length; ++i) {
        const date = parseLocalTime(daily.time[i])
        if (!date) continue
        const code = numberAt(daily.weather_code, i)
        const cond = condition(code, true)
        days.push({
            date: date,
            max: numberAt(daily.temperature_2m_max, i),
            min: numberAt(daily.temperature_2m_min, i),
            precipitation: numberAt(daily.precipitation_probability_max, i),
            uv: numberAt(daily.uv_index_max, i),
            sunrise: parseLocalTime(daily.sunrise ? daily.sunrise[i] : null),
            sunset: parseLocalTime(daily.sunset ? daily.sunset[i] : null),
            code: code,
            label: cond.label,
            icon: cond.icon
        })
    }

    const today = days.length ? days[0] : null
    return {
        current: {
            temperature: current.temperature_2m,
            feelsLike: typeof current.apparent_temperature === "number" ? current.apparent_temperature : null,
            humidity: typeof current.relative_humidity_2m === "number" ? current.relative_humidity_2m : null,
            wind: typeof current.wind_speed_10m === "number" ? current.wind_speed_10m : null,
            code: current.weather_code,
            isDay: currentIsDay,
            label: currentCondition.label,
            icon: currentCondition.icon,
            precipitation: hours.length ? hours[0].precipitation : null,
            uv: today ? today.uv : null,
            max: today ? today.max : null,
            min: today ? today.min : null
        },
        hourly: hours,
        daily: days,
        utcOffset: offset
    }
}

// Every n-th hour for compact strips.
function sampleHours(hours, step, count) {
    const result = []
    for (let i = 0; i < hours.length && result.length < count; i += step) result.push(hours[i])
    return result
}

function parseGeocode(json) {
    const data = typeof json === "string" ? JSON.parse(json) : json
    const results = data && Array.isArray(data.results) ? data.results : []
    return results
        .filter(item => item && typeof item.name === "string" && validCoordinates(item.latitude, item.longitude))
        .map(item => ({
            name: item.name,
            region: [item.admin1, item.country].filter(part => typeof part === "string" && part.length).join(", "),
            lat: roundCoordinate(item.latitude),
            lon: roundCoordinate(item.longitude)
        }))
}

// The place Enter in the city search takes: the first result of the search
// for what the field says now, or null while that search is still out. Enter
// used to take the first result of whatever had come back last - "Ber"
// arrives, "n" is typed, Enter within the debounce, and it was Berlin, not
// Bern.
function firstResultFor(query, resultsQuery, results) {
    const wanted = String(query || "").trim()
    if (wanted.length < 2 || String(resultsQuery || "") !== wanted) return null
    return results && results.length ? results[0] : null
}

// The approximate place for an IP address (ipinfo.io, no account): city and
// coordinates, rounded like a searched place before anything stores them.
var IP_LOCATION_URL = "https://ipinfo.io/json"

// {"city":"…","region":"…","country":"DE","loc":"lat,lon"} → { name, region,
// lat, lon }, or null when it does not say where.
function parseIpLocation(json) {
    let data = json
    if (typeof json === "string") {
        try { data = JSON.parse(json) } catch (error) { return null }
    }
    if (!data || typeof data !== "object" || typeof data.loc !== "string") return null
    const parts = data.loc.split(",").map(Number)
    if (parts.length !== 2 || !validCoordinates(parts[0], parts[1])) return null
    const text = value => typeof value === "string" ? value.trim() : ""
    const name = text(data.city) || text(data.region)
    if (!name.length) return null
    return {
        name: name,
        region: [text(data.region), text(data.country)].filter(part => part.length && part !== name).join(", "),
        lat: roundCoordinate(parts[0]),
        lon: roundCoordinate(parts[1])
    }
}

function formatTemperature(value) {
    if (typeof value !== "number" || !isFinite(value)) return "–"
    const rounded = Math.round(value)
    return (rounded === 0 ? 0 : rounded) + "°"
}

// Hours from the start of the place's current hour on (cached data ages).
// `offsetSeconds`: the model's utcOffset; hours without `at` (a cache from
// before round 22) go by the machine's clock, as they did.
function upcomingHours(hours, now, offsetSeconds) {
    const start = hourStartAt(now.getTime(), offsetSeconds)
    const machineStart = hourStartAt(now.getTime(), null)
    return (hours || []).filter(hour => hour.time && (typeof hour.at === "number" ? hour.at >= start : hour.time.getTime() >= machineStart))
}

// The wall clock a Date holds, as the provider's text ("2026-03-10T14:00").
function wallText(date) {
    const pad = value => (value < 10 ? "0" : "") + value
    return date.getFullYear() + "-" + pad(date.getMonth() + 1) + "-" + pad(date.getDate())
        + "T" + pad(date.getHours()) + ":" + pad(date.getMinutes())
}

// Serialisable cache. `key` identifies the location and unit the forecast
// belongs to. The dates are the place's wall clock and are kept as such
// (round 22): as ISO instants a system time zone changed between writing
// and reading moved every one of them.
function toCache(model, updated, key) {
    return JSON.stringify({ version: 1, key: key, updated: updated.getTime(), model: model }, function (name, value) {
        const raw = this[name]
        return raw instanceof Date ? wallText(raw) : value
    })
}

function fromCache(text) {
    const data = JSON.parse(text)
    if (!data || data.version !== 1 || !data.model || typeof data.key !== "string") throw new Error("unknown cache")
    // An ISO instant from a cache written before round 22, or a wall clock.
    const revive = value => !value ? null : /Z$/.test(String(value)) ? new Date(value) : parseLocalTime(value)
    const model = data.model
    for (const hour of model.hourly || []) hour.time = revive(hour.time)
    for (const day of model.daily || []) {
        day.date = revive(day.date)
        day.sunrise = revive(day.sunrise)
        day.sunset = revive(day.sunset)
    }
    return { key: data.key, updated: new Date(data.updated), model: model }
}

// The cache's `key` is the place's coordinates (rounded to ~1 km, and still
// where the user lives), so the file is the user's alone (0600), like the
// clipboard history: a home directory that is not private - older
// defaults, a shared or NFS home - would show it to every local account.
// The command that makes it so; a file that is not there is left so, quietly.
function privateFileCommand(path) {
    return ["sh", "-c", "[ ! -f \"$1\" ] || chmod 600 -- \"$1\"", "sh", String(path)]
}

// When the forecast shown is worth fetching again, by the reason the shell
// has to ask: "jump" after the wall clock jumped (a resume: the 30-minute
// timer slept as well, and the evening's forecast was still shown in the
// morning), "online" when the network comes back. Only while something shows
// the weather, which the caller checks. A fetch that failed is tried again
// when the network is back (it waited for the next 30-minute tick before); a
// forecast older than ten minutes, as a view that opens asks for too; and
// after a jump the forecast of another hour - the hourly strip starts at the
// hour it was fetched in.
function refreshWanted(reason, failed, updatedMs, nowMs) {
    if (!updatedMs) return true
    if (reason === "online" && failed) return true
    if (nowMs - updatedMs > 10 * 60000) return true
    return reason === "jump" && Math.floor(nowMs / 3600000) !== Math.floor(updatedMs / 3600000)
}

// The coldest and the warmest of a few days (the notch's weather page, round
// 26: each day's range drawn on one common scale, as a phone's forecast
// does), or null without a figure.
function tempSpan(days) {
    const values = []
    for (const day of Array.isArray(days) ? days : []) {
        if (day && typeof day.min === "number" && isFinite(day.min)) values.push(day.min)
        if (day && typeof day.max === "number" && isFinite(day.max)) values.push(day.max)
    }
    if (!values.length) return null
    return { min: Math.min.apply(null, values), max: Math.max.apply(null, values) }
}

// Where `value` stands on `span`, 0 at the coldest and 1 at the warmest;
// the middle for a span of one figure, 0 for no span or no figure.
function spanPart(value, span) {
    if (!span || typeof value !== "number" || !isFinite(value)) return 0
    if (span.max <= span.min) return 0.5
    return Math.max(0, Math.min(1, (value - span.min) / (span.max - span.min)))
}
