.pragma library

// Media helpers: find the PipeWire stream of an MPRIS player (for its volume), step through loop
// modes, tell a real track length from a live stream's, format times, fit the player chips into a row.

function normalize(value) {
    return String(value || "").toLowerCase().replace(/[^a-z0-9]/g, "")
}

// The players worth a row of their own. Two repeat another one: playerctld (a proxy), and a browser's
// own player while Plasma's browser integration shows the same track. The integration's row stays (it
// names the browser's entry and keeps a row per tab). The titles differ (tab title vs. media session),
// so one has to contain the other, letters and digits only, and not by a few letters.
function shownPlayers(players) {
    const bus = player => String(player && player.dbusName || "")
    const integration = player => /\.plasma-browser-integration$/.test(bus(player))
    const list = Array.prototype.slice.call(players || []).filter(player => player && !/\.playerctld$/.test(bus(player)))
    const title = player => normalize(player.trackTitle)
    const mirrored = list.filter(integration).map(title).filter(text => text.length >= 6)
    return list.filter(player => {
        if (integration(player)) return true
        const own = title(player)
        return own.length < 6 || !mirrored.some(text => own.indexOf(text) >= 0 || text.indexOf(own) >= 0)
    })
}

// Names an MPRIS player is known by: identity ("Elisa"), desktop entry and
// its last segment ("org.kde.elisa" → "elisa") and the bus name
// ("org.mpris.MediaPlayer2.chromium.instance42" → "chromium", pid 42).
function playerKeys(player) {
    const keys = []
    const add = value => { const key = normalize(value); if (key.length > 1 && keys.indexOf(key) < 0) keys.push(key) }
    add(player.identity)
    const entry = String(player.desktopEntry || "")
    add(entry)
    const segments = entry.split(".")
    if (segments.length > 1) add(segments[segments.length - 1])
    const bus = String(player.dbusName || "").replace(/^org\.mpris\.MediaPlayer2\./, "")
    add(bus.split(".")[0])
    const instance = bus.match(/\.instance(\d+)$/)
    return { names: keys, pid: instance ? Number(instance[1]) : 0 }
}

// streams: [{ appName, binary, appId, pid }]; returns the index of the
// matching stream or -1. A process id match wins over a name match.
function streamIndex(player, streams) {
    if (!player || !streams || !streams.length) return -1
    const keys = playerKeys(player)
    if (keys.pid > 0) {
        const byPid = streams.findIndex(stream => Number(stream.pid) === keys.pid)
        if (byPid >= 0) return byPid
    }
    return streams.findIndex(stream => [stream.appName, stream.binary, stream.appId]
        .map(normalize).some(name => name.length > 1 && keys.names.indexOf(name) >= 0))
}

// Loop button order: off → whole list → one track → off (MprisLoopState
// None = 0, Track = 1, Playlist = 2).
function nextLoopState(state) {
    return state === 0 ? 2 : state === 2 ? 1 : 0
}

// ---- length and time --------------------------------------------------------
// The longest track taken at its word: about 115 days. A live stream says it has no end in different
// ways (no length, zero, INT64_MAX µs); anything past this is "no length".
var MAX_LENGTH = 1e7

// The length a player reports when it is a real one, else 0. `supported` is
// MPRIS's lengthSupported: without it the number means nothing.
function realLength(supported, length) {
    const value = Number(length)
    return supported === true && isFinite(value) && value > 0 && value < MAX_LENGTH ? value : 0
}

// m:ss, or h:mm:ss once the time or its track (`reference`, its length) reaches an hour, so elapsed
// and remaining time of a long track keep one shape ("0:05:00" beside "−1:25:00").
function formatTime(seconds, reference) {
    const total = Math.max(0, Math.floor(isFinite(Number(seconds)) ? Number(seconds) : 0))
    const hours = Math.floor(total / 3600)
    const minutes = Math.floor((total % 3600) / 60)
    const rest = String(total % 60).padStart(2, "0")
    if (hours > 0 || Number(reference) >= 3600)
        return hours + ":" + String(minutes).padStart(2, "0") + ":" + rest
    return minutes + ":" + rest
}

// ---- the player chips -----------------------------------------------------
// One row of chips, one per player, in a row `room` wide. Returns how many of
// them to show: all when they fit side by side, otherwise as many as fit
// with the "+N" chip (`moreWidth`) after them. Never negative; zero leaves
// only the "+N" chip, which still reaches every player.
function chipsThatFit(widths, room, spacing, moreWidth) {
    const list = widths || []
    const gap = Math.max(0, Number(spacing) || 0)
    let used = 0
    for (let index = 0; index < list.length; ++index)
        used += Math.max(0, Number(list[index]) || 0) + (index > 0 ? gap : 0)
    if (used <= room) return list.length
    let shown = 0
    used = Math.max(0, Number(moreWidth) || 0)
    for (let index = 0; index < list.length; ++index) {
        const next = used + gap + Math.max(0, Number(list[index]) || 0)
        if (next > room) break
        used = next
        shown += 1
    }
    return shown
}

// Which player the "+N" chip selects: the hidden one after the active one if
// the active one is hidden too, else the first hidden one - so pressing it
// again walks through every player the row had no room for. -1 when none is
// hidden.
function nextHiddenIndex(count, shown, active) {
    if (shown >= count) return -1
    if (active >= shown && active < count - 1) return active + 1
    return shown
}

// ---- cover art ---------------------------------------------------------------
// What MprisService does with a player's art url, by its scheme (case-insensitive, RFC 3986): "remote"
// for http(s), which curl fetches into the cache; "file" for a path, checked once; "data" for an inline
// picture, handed straight on; "none" for nothing and every other scheme. A url handed on unchecked
// would be fetched by Qt's own network stack in every Image showing it, which the curl fetch exists to
// avoid (Qt's HTTP/2 client crashed the shell). A web page's media artwork reaches the url as the page
// set it (the browser integration), so an http(s) one on this machine or the local network is no cover
// either (localHost): curl would send the page's GET there from outside the browser's checks.
function artKind(url) {
    const text = String(url || "")
    if (/^https?:\/\//i.test(text)) return localHost(urlHost(text)) ? "none" : "remote"
    if (/^file:\/\//i.test(text)) return "file"
    if (/^data:/i.test(text)) return "data"
    return "none"
}

// The host of an http(s) url, lower case, without user, port or a trailing dot; an IPv6 literal keeps
// its brackets.
function urlHost(url) {
    let rest = String(url || "").replace(/^[a-z][a-z0-9+.-]*:\/\//i, "")
    rest = rest.split(/[/?#\\]/)[0]
    rest = rest.slice(rest.lastIndexOf("@") + 1)
    const host = rest.charAt(0) === "[" ? rest.slice(0, rest.indexOf("]") + 1) : rest.split(":")[0]
    return host.toLowerCase().replace(/\.+$/, "")
}

// Whether a host is this machine or the local network: none at all, localhost, a name without a dot (a
// LAN or search-domain name), an IPv4 literal that is loopback, private, link-local, shared (CGNAT) or
// "this network" - or not plain dotted decimal, which the resolver also reads (0x7f.1) - and any IPv6
// literal outside the global 2000::/3.
function localHost(host) {
    const name = String(host || "")
    if (!name.length || name === "localhost" || /\.localhost$/.test(name)) return true
    if (name.charAt(0) === "[") {
        const first = parseInt(name.slice(1).split(":")[0] || "0", 16)
        return !(first >= 0x2000 && first <= 0x3fff) || name.indexOf(".") >= 0
    }
    if (name.indexOf(".") < 0) return true
    const labels = name.split(".")
    if (!/^[0-9]+$|^0x[0-9a-f]*$/.test(labels[labels.length - 1])) return false
    if (labels.length !== 4 || !labels.every(label => /^(0|[1-9][0-9]{0,2})$/.test(label) && Number(label) <= 255))
        return true
    const [a, b] = labels.map(Number)
    return a === 0 || a === 10 || a === 127 || (a === 100 && b >= 64 && b <= 127) || (a === 169 && b === 254)
        || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168) || a >= 224
}

// The path of a file:// url, decoded; "" for anything else. A bare "%" in a
// file name is a malformed escape and throws; the undecoded path is the
// better guess then.
function artPath(url) {
    if (artKind(url) !== "file") return ""
    const rest = String(url).slice("file://".length)
    try { return decodeURIComponent(rest) } catch (error) { return rest }
}

// The url an art file is handed out as once checked: the player's own, with
// the scheme in the lower case every consumer expects.
function artFileUrl(url) {
    return artKind(url) === "file" ? "file://" + String(url).slice("file://".length) : ""
}

// The covers fetched into the cache stay below both of these: any player can name any url, one per
// track, and the 30-day sweep alone would let one fill the disk.
var COVER_FILES = 200
var COVER_BYTES = 100 * 1024 * 1024

// argv that fetches a remote cover `url` into `file` in `coverDir` - unless the file is there
// already - and fails without leaving a part file. `sweep` (the first fetch of a session) also drops
// covers older than 30 days and makes the directory the user's alone (umask 077 for what is written).
// curl takes http(s) only, three redirects at most, stops past 20 MB or 15 s; then the oldest covers go
// until COVER_FILES and COVER_BYTES hold, counting the newest first so the new cover is kept. Paths and
// url are arguments, never part of the script.
function coverCommand(coverDir, file, url, sweep) {
    const cleanup = sweep ? 'chmod 700 -- "$1" 2>/dev/null; find "$1" -type f -mtime +30 -delete 2>/dev/null; ' : ""
    const cap = '( cd -- "$1" && find . -maxdepth 1 -type f -name "*.img" -printf "%T@ %s %f\\n" | sort -rn'
        + ' | awk -v files=' + COVER_FILES + ' -v bytes=' + COVER_BYTES
        + ' \'{ n++; total += $2; if (n > files || total > bytes) print $3 }\' | xargs -r rm -f -- ); :'
    return ["sh", "-c",
        'umask 077; mkdir -p -- "$1" && ' + cleanup
        + '{ test -s "$2" || { curl -fsSL --http1.1 --proto =http,https --proto-redir =http,https --max-redirs 3'
        + ' --max-filesize 20M --max-time 15 -o "$2.part" -- "$3" && mv -f -- "$2.part" "$2" && { ' + cap + '; }; }'
        + ' || { rm -f -- "$2.part"; exit 1; }; }',
        "sh", coverDir, file, url]
}
