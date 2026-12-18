pragma Singleton
import Quickshell
import Quickshell.Services.Pipewire
import QtQuick
import "audio/AudioLabelLogic.js" as Labels
import "audio/MicLogic.js" as MicLogic

// PipeWire devices and application streams.
Singleton {
    id: root
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var nodes: Pipewire.nodes.values
    readonly property var sinks: nodes.filter(node => !node.isStream && hasType(node, PwNodeType.AudioSink))
    readonly property var sources: nodes.filter(node => !node.isStream && hasType(node, PwNodeType.AudioSource)
                                                && !(node.name || "").endsWith(".monitor"))
    readonly property var playbackStreams: nodes.filter(node => node.isStream && hasType(node, PwNodeType.AudioOutStream))
    readonly property var inputStreams: nodes.filter(node => node.isStream && hasType(node, PwNodeType.AudioInStream))
    // One that records an output does not count as "in use" (MicLogic.isMonitorCapture: a peak
    // meter, a desktop-audio capture). Its properties need the node bound, so every one of
    // `inputStreams` is (the tracker below) - none while nothing records.
    readonly property var captureStreams: inputStreams.filter(node => !MicLogic.isMonitorCapture(node.properties))
    readonly property bool ready: Pipewire.ready
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : true
    readonly property bool micMuted: source && source.audio ? source.audio.muted : true
    readonly property real micVolume: source && source.audio ? source.audio.volume : 0
    readonly property bool micInUse: captureStreams.length > 0

    function hasType(node, flag) {
        return node && (node.type & flag) === flag
    }

    function label(node) {
        if (!node) return "No device"
        return node.description || node.nickname || node.name || "Audio device"
    }

    // The label as a row shows it, { title, subtitle }: the port as the title and the card
    // under it, so the part that tells two devices apart is not the part a narrow row cuts off
    // (AudioLabelLogic). `list` is the node's own list, sinks or sources.
    function labelParts(node, list) {
        if (!node) return { title: label(node), subtitle: "" }
        const props = node.properties || {}
        const others = Array.prototype.slice.call(list || []).filter(other => other !== node).map(other => label(other))
        return Labels.split(label(node), props["device.profile.description"] || "", others)
    }
    // The device on a line of its own (the volume popup's header): the label without a
    // trailing profile that names no device ("Razer Barracuda X 2.4", not "… Analog Stereo";
    // AudioLabelLogic.withoutProfile).
    function deviceName(node) {
        if (!node) return label(node)
        const props = node.properties || {}
        return Labels.withoutProfile(label(node), props["device.profile.description"] || "")
    }

    function streamLabel(node) {
        if (!node) return ""
        const props = node.properties || {}
        return props["application.name"] || node.description || node.name || "Application"
    }

    // The app's desktop entry, found by its program or its name (a Flatpak's Spotify plays
    // as "spotify", its entry is com.spotify.Client) and taken by `accept`, or null.
    function streamEntry(props, accept) {
        for (const key of [props["application.process.binary"], props["application.name"]]) {
            const entry = key ? DesktopEntries.heuristicLookup(String(key)) : null
            if (entry && accept(entry)) return entry
        }
        return null
    }

    // The first icon the theme has for the app (AudioLabelLogic.iconCandidates), else the
    // icon of its desktop entry, or "".
    function streamIcon(node) {
        const props = node && node.properties ? node.properties : {}
        const known = name => name.length > 0 && Quickshell.iconPath(name, true).length > 0
        const direct = Labels.iconCandidates(props).find(known)
        if (direct) return direct
        const entry = streamEntry(props, found => known(found.icon))
        return entry ? entry.icon : ""
    }

    // The app's name as a person reads it, for a tooltip and a screen reader: its desktop
    // entry's name ("Spotify", not "spotify"), Citrix's sound engine as Citrix (as its icon,
    // AudioLabelLogic.iconCandidates), else the name the stream gives.
    function streamName(node) {
        const props = node && node.properties ? node.properties : {}
        if (Labels.isCitrix(props)) return "Citrix Workspace"
        const entry = streamEntry(props, found => String(found.name || "").length > 0)
        return entry ? entry.name : streamLabel(node)
    }

    // The audio widget's app rows: the playing streams, one row per app as it is named
    // (streamName, AudioLabelLogic.groupByName), each with its streams. By the shown name,
    // not the stream's own: Citrix plays as "HdxRtcEngine" and "WEBRTC VoiceEngine" from
    // one program, which were two rows with the same icon and the same tooltip. Only bound
    // streams: the name needs the node's properties, and one keyed by its own name first
    // would rebuild its row (and split Citrix's) as the binding comes in when a view opens.
    readonly property var shownStreams: playbackStreams.filter(node => node.ready)
    readonly property var appGroups: Labels.groupByName(shownStreams.map(node => streamName(node)))
        .map(group => ({ key: group.key, nodes: group.indices.map(index => shownStreams[index]) }))

    // An app row sets all of its streams at once; its level is its first one's, and it is
    // muted only while every one of them is.
    function setGroupVolume(nodes, value) {
        for (const node of nodes) setVolume(node, value)
    }
    function setGroupMuted(nodes, muted) {
        for (const node of nodes) if (node && node.audio) node.audio.muted = muted
    }

    function deviceIcon(node, input) {
        const text = ((node && (node.description || node.name)) || "").toLowerCase()
        if (input) return text.includes("headset") ? "󰋎" : "󰍬"
        if (text.includes("headphone") || text.includes("headset") || text.includes("kopfhörer")) return "󰋋"
        if (text.includes("hdmi") || text.includes("displayport")) return "󰡁"
        if (text.includes("bluetooth") || text.includes("bluez")) return "󰂰"
        return "󰓃"
    }

    function volumeIcon(value, isMuted) {
        if (isMuted || value <= 0.001) return "󰝟"
        return value < 0.34 ? "󰕿" : value < 0.67 ? "󰖀" : "󰕾"
    }

    // In whole percent, and only when that changes: a slider drag would otherwise write
    // PipeWire (and WirePlumber's save, the OSD, the notch) on every pointer event.
    // `quiet`: from a control that shows the level beside it (Settings → Audio), so the OSD
    // keeps quiet for what it brings (quietUntil, as BrightnessService's).
    property real quietUntil: 0
    function setVolume(node, value, quiet) {
        if (!node || !node.audio) return
        if (quiet === true) quietUntil = Date.now() + 1500
        const next = Labels.wholePercent(value)
        if (Labels.volumeChanged(node.audio.volume, next)) node.audio.volume = next
        if (next > 0 && node.audio.muted) node.audio.muted = false
    }

    function toggleMute(node, quiet) {
        if (!node || !node.audio) return
        if (quiet === true) quietUntil = Date.now() + 1500
        node.audio.muted = !node.audio.muted
    }

    // One step of a volume key (AudioLabelLogic.stepVolume: within 0 and 1, and from above
    // 100 % down by one step), the mute left alone. False while the node is not bound, so the
    // caller can hand the key to wpctl.
    function stepVolume(node, delta) {
        if (!node || !node.audio) return false
        const next = Labels.stepVolume(node.audio.volume, delta)
        if (next !== node.audio.volume) node.audio.volume = next
        return true
    }

    // ---- the microphone key: every microphone (MicLogic.plan) ----------------
    // A press mutes every microphone (an app may have opened one beside the default), and the
    // next turns back on the ones it muted and the default. With a single microphone it
    // toggles the default. The others are bound for the press only: it waits until they are
    // ready (at most `micKeyWait`) and lets them go a moment after.
    // After a press with more than one microphone: `muted` what it did, `changed` how many it
    // turned on again, `total` how many there are (the OSD's "All microphones muted").
    signal microphonesSet(bool muted, int changed, int total)
    property bool micKeyBinding: false
    property bool micKeyPending: false
    property int micKeyTries: 0
    readonly property int micKeyWait: 600
    // The microphones the last press muted, by node name (an id is not kept across a
    // reconnect, a name is).
    property var micMutedByKey: []

    function micKey() {
        if (sources.length <= 1) {
            if (source && source.audio) toggleMute(source)
            else Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"])
            return
        }
        micKeyRelease.stop()
        micKeyBinding = true
        if (micKeyPending) return
        micKeyPending = true
        micKeyTries = 0
        // Bound already (a panel that shows them is open): at once.
        if (sources.every(node => node.ready && node.audio)) applyMicKey()
        else micKeyStep.restart()
    }
    function applyMicKey() {
        micKeyPending = false
        micKeyStep.stop()
        const list = sources.slice()
        // A node not bound yet reads as live (MicLogic.plan), so it is muted rather than left
        // open for not knowing.
        const step = MicLogic.plan(list.map(node => ({
            name: node.name || "", muted: node.ready && node.audio ? node.audio.muted : undefined
        })), source ? source.name || "" : "", micMutedByKey)
        micMutedByKey = step.remember
        for (const change of step.changes) {
            const node = list.find(item => (item.name || "") === change.name)
            if (!node) continue
            if (node.ready && node.audio) node.audio.muted = change.muted
            else Quickshell.execDetached(["wpctl", "set-mute", String(node.id), change.muted ? "1" : "0"])
        }
        microphonesSet(step.mute, step.mute ? 0 : step.changes.length, list.length)
        micKeyRelease.restart()
    }
    Timer {
        id: micKeyStep
        interval: 40
        repeat: true
        onTriggered: {
            root.micKeyTries += 1
            const ready = root.sources.every(node => node.ready && node.audio)
            if (ready || root.micKeyTries * interval >= root.micKeyWait) root.applyMicKey()
        }
    }
    Timer { id: micKeyRelease; interval: 2000; onTriggered: root.micKeyBinding = false }

    function setDefaultSink(node) { if (node) Pipewire.preferredDefaultAudioSink = node }
    function setDefaultSource(node) { if (node) Pipewire.preferredDefaultAudioSource = node }

    // Binding a node fills in its `properties` and live volume and mute; name, description,
    // type and stream flag are there without it. The default output and input are bound all
    // the time, everything else only while something shows it (a bound node reports every
    // change). The app streams for the audio widget (the volume popup by its panel id; the
    // control center's audio page and its tile's Apps tab while shown, and a player's volume
    // for MprisService, by the counter, `trackNodes`); every other output and input only for
    // Settings > Audio's counter (`trackDevices`), the one surface that lists them - a row's
    // label needs nothing bound, only its port does. Capture streams are bound whenever there
    // are any, for `micInUse`; they are few.
    property int nodeTrackers: 0
    function trackNodes() { nodeTrackers += 1 }
    function untrackNodes() { nodeTrackers = Math.max(0, nodeTrackers - 1) }
    property int deviceTrackers: 0
    function trackDevices() { deviceTrackers += 1 }
    function untrackDevices() { deviceTrackers = Math.max(0, deviceTrackers - 1) }
    readonly property var streamPanels: ["volumePopup"]
    readonly property bool devicesWanted: deviceTrackers > 0
    readonly property bool streamsWanted: devicesWanted || nodeTrackers > 0
        || streamPanels.indexOf(PanelService.active) >= 0
    // Released a moment after the last one leaves: rows still on screen during a close
    // animation keep their values, and a quick reopen binds nothing again.
    property bool devicesBound: false
    property bool streamsBound: false
    onDevicesWantedChanged: if (devicesWanted) devicesBound = true; else nodeRelease.restart()
    onStreamsWantedChanged: if (streamsWanted) streamsBound = true; else nodeRelease.restart()
    Component.onCompleted: {
        devicesBound = devicesWanted
        streamsBound = streamsWanted
    }
    Timer {
        id: nodeRelease
        interval: 2000
        onTriggered: {
            root.devicesBound = root.devicesWanted
            root.streamsBound = root.streamsWanted
        }
    }

    // The control center's page, "" for its overview (ControlCenter sets it): what it shows
    // of the levels decides what the OSD keeps quiet for (OsdLogic.suppressed).
    property string controlCenterPage: ""

    PwObjectTracker {
        objects: Labels.boundNodes({
            devicesBound: root.devicesBound, streamsBound: root.streamsBound, micKeyBinding: root.micKeyBinding,
            sinks: root.sinks, sources: root.sources, playbackStreams: root.playbackStreams,
            inputStreams: root.inputStreams, sink: root.sink, source: root.source
        })
    }
}
