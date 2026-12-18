pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import QtQuick
import "media/MediaLogic.js" as Logic
import "audio/AudioLabelLogic.js" as AudioLogic

// Media players. The position only refreshes while some UI tracks it.
Singleton {
    id: root
    // Without the ones that repeat another (MediaLogic.shownPlayers).
    readonly property var players: Logic.shownPlayers(Mpris.players.values)
    property string selectedName: ""
    // Who shows the position (the 1 s tick), and who shows the player's volume (its stream).
    property int trackers: 0
    property int volumeTrackers: 0
    readonly property var active: players.find(player => player.dbusName === selectedName)
        || players.find(player => player.isPlaying) || (players.length ? players[0] : null)
    readonly property bool hasPlayer: active !== null
    readonly property string title: active ? (active.trackTitle || active.identity || "") : ""
    readonly property string artist: active ? (active.trackArtist || "") : ""
    readonly property string album: active ? (active.trackAlbum || "") : ""
    // Cover art, checked once per change here rather than by each consumer: a player's art
    // is often a temporary file it deletes on the next track, and a dead path in an `Image`
    // warns each time (which fails the smoke test). A data: url is handed through, http(s) is
    // fetched (below), a path is checked; any other scheme is no cover (MediaLogic.artKind).
    readonly property string rawArtUrl: active ? (active.trackArtUrl || "") : ""
    property string artUrl: ""

    // Remote art is fetched by curl into the cache and consumers load the file: Qt's HTTP/2
    // client fails against Spotify's image CDN; curl is told --http1.1. One fetch per track
    // change. The first fetch of a session sweeps covers older than 30 days, and the cache is
    // kept to 200 covers and 100 MB. curl takes http(s) only, three redirects at most, stops
    // past 20 MB or 15 s, and leaves no part file; the files are the user's alone
    // (MediaLogic.coverCommand).
    readonly property string coverDir: Paths.cacheDir + "/covers"
    property bool coversSwept: false

    function checkArt() {
        // Read here, not through a property bound to the same thing: a change handler is not
        // promised that a derived binding has caught up.
        const url = rawArtUrl
        const kind = Logic.artKind(url)
        const path = Logic.artPath(url)
        if (kind === "data" || kind === "none" || (kind === "file" && !path.length)) {
            artUrl = kind === "data" ? url : ""
            return
        }
        artUrl = ""
        // A check still running belongs to an older track: it is stopped, and this one starts
        // once it has exited (stopping and starting in one turn could lose the new run).
        if (artCheck.running) {
            artCheck.stale = true
            artCheck.running = false
            return
        }
        artCheck.stale = false
        artCheck.pending = url
        if (kind === "remote") {
            const file = coverDir + "/" + Qt.md5(url) + ".img"
            artCheck.command = Logic.coverCommand(coverDir, file, url, !coversSwept)
            coversSwept = true
            artCheck.file = file
        } else {
            artCheck.file = ""
            // A regular file only: a FIFO or a device is readable too, and Qt's one image
            // reader thread would wait on it, every later cover and picture behind it.
            artCheck.command = ["sh", "-c", 'test -f "$1" && test -r "$1"', "sh", path]
        }
        artCheck.running = true
    }
    onRawArtUrlChanged: checkArt()
    Component.onCompleted: checkArt()

    Process {
        id: artCheck
        // Which url this answer belongs to, so a slow answer does not overwrite a newer
        // track's art.
        property string pending: ""
        // The cached file a remote url was fetched to; empty for a local path.
        property string file: ""
        // Stopped for a newer track, which starts once this run is gone.
        property bool stale: false
        onExited: code => {
            if (artCheck.stale) {
                Qt.callLater(root.checkArt)
                return
            }
            if (root.rawArtUrl !== artCheck.pending) return
            if (artCheck.file.length) {
                // Fetched: the file. Not fetched (offline, odd CDN): no cover - the url
                // handed on would put Qt's HTTP/2 client back in the path.
                root.artUrl = code === 0 ? "file://" + artCheck.file : ""
                return
            }
            root.artUrl = code === 0 ? Logic.artFileUrl(artCheck.pending) : ""
        }
    }
    readonly property bool playing: active !== null && active.isPlaying
    readonly property bool canShuffle: active !== null && active.canControl && active.shuffleSupported
    readonly property bool canLoop: active !== null && active.canControl && active.loopSupported
    // The PipeWire stream playing this player's audio (for its volume), else null; players
    // without one may offer MPRIS volume instead. Matched by the streams' properties, which a
    // node has only while AudioService binds it, so it is looked for only while the media
    // popup, the one view with the player's volume, is open: not for a position tick.
    readonly property bool streamWanted: volumeTrackers > 0
    onStreamWantedChanged: {
        if (streamWanted) AudioService.trackNodes()
        else AudioService.untrackNodes()
    }
    readonly property var stream: {
        if (!active || !streamWanted) return null
        const streams = AudioService.playbackStreams
        const index = Logic.streamIndex(active, streams.map(node => {
            const props = node.properties || {}
            return { appName: props["application.name"] || "", binary: props["application.process.binary"] || "",
                     appId: props["application.id"] || "", pid: Number(props["application.process.id"] || 0) }
        }))
        return index >= 0 ? streams[index] : null
    }
    readonly property bool hasVolume: stream !== null || (active !== null && active.canControl && active.volumeSupported)
    readonly property real volume: stream && stream.audio ? stream.audio.volume : active && active.volumeSupported ? active.volume : 0
    readonly property bool muted: stream !== null && stream.audio !== null && stream.audio.muted

    function select(player) { selectedName = player ? player.dbusName : "" }
    function togglePlaying() { if (active && active.canTogglePlaying) active.togglePlaying() }
    function next() { if (active && active.canGoNext) active.next() }
    function previous() { if (active && active.canGoPrevious) active.previous() }
    function toggleShuffle() { if (canShuffle) active.shuffle = !active.shuffle }
    function cycleLoop() { if (canLoop) active.loopState = Logic.nextLoopState(active.loopState) }
    // As AudioService.setVolume: whole percent, and only when that changes - a D-Bus Set
    // (and its echo) per pointer event otherwise.
    function setVolume(value) {
        if (stream) AudioService.setVolume(stream, value)
        else if (active && active.canControl && active.volumeSupported) {
            const next = AudioLogic.wholePercent(value)
            if (AudioLogic.volumeChanged(active.volume, next)) active.volume = next
        }
    }
    function toggleMute() { if (stream) AudioService.toggleMute(stream) }
    // A player's length when it is a real one, else 0 (MediaLogic.realLength): a live stream
    // reports none, zero or INT64_MAX µs, so every consumer asks here.
    function lengthOf(player) {
        return player ? Logic.realLength(player.lengthSupported, player.length) : 0
    }
    readonly property real trackLength: lengthOf(active)
    // There is a track to seek along: a length worth drawing a bar for.
    readonly property bool hasLength: trackLength > 0
    function seekTo(ratio) {
        if (active && active.canSeek && hasLength)
            active.position = Math.max(0, Math.min(1, ratio)) * trackLength
    }

    // m:ss, or h:mm:ss for a track of an hour or more (pass its length as
    // `reference`, so elapsed and remaining keep one shape).
    function formatTime(seconds, reference) {
        return Logic.formatTime(seconds, reference)
    }

    // Not under the session lock or with the screens off, where nobody sees a progress bar.
    Timer {
        interval: 1000
        repeat: true
        running: root.trackers > 0 && root.playing && !LockStateService.unseen
        onTriggered: if (root.active) root.active.positionChanged()
    }

}
