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
    // The device on a line of its own beside a state ("In use · Digital Microphone"): the port
    // where the card goes without saying, else the whole label (AudioLabelLogic.shortName).
    function shortLabel(node, list) {
        if (!node) return label(node)
        const props = node.properties || {}
        const others = Array.prototype.slice.call(list || []).filter(other => other !== node).map(other => label(other))
        return Labels.shortName(label(node), props["device.profile.description"] || "", others)
    }

    function streamLabel(node) {
        if (!node) return ""
        const props = node.properties || {}
        return props["application.name"] || node.description || node.name || "Application"
    }

    // The first icon the theme has for the app (AudioLabelLogic.iconCandidates), else the
    // icon of its desktop entry found by program or name (a Flatpak's Spotify plays as
    // "spotify", its entry and icon are com.spotify.Client), or "".
    function streamIcon(node) {
        const props = node && node.properties ? node.properties : {}
        const known = name => name.length > 0 && Quickshell.iconPath(name, true).length > 0
        const direct = Labels.iconCandidates(props).find(known)
        if (direct) return direct
        for (const key of [props["application.process.binary"], props["application.name"]]) {
            const entry = key ? DesktopEntries.heuristicLookup(String(key)) : null
            if (entry && known(entry.icon)) return entry.icon
        }
        return ""
    }

    // The audio widget's app rows: the playing streams, one row per app name
    // (AudioLabelLogic.groupByName), each with its streams.
    readonly property var appGroups: Labels.groupByName(playbackStreams.map(node => streamLabel(node)))
        .map(group => ({ key: group.key, nodes: group.indices.map(index => playbackStreams[index]) }))

    // An app row sets all of its streams at once; it shows its first one.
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
    function setVolume(node, value) {
        if (!node || !node.audio) return
        const next = Math.round(Math.max(0, Math.min(1, Number(value) || 0)) * 100) / 100
        if (Math.abs(node.audio.volume - next) >= 0.005) node.audio.volume = next
        if (next > 0 && node.audio.muted) node.audio.muted = false
    }

    function toggleMute(node) {
        if (node && node.audio) node.audio.muted = !node.audio.muted
    }

    // One step of a volume key: `delta` added within 0 and 1 as `wpctl set-volume -l 1.0`
    // keeps it, the mute left alone. False while the node is not bound, so the caller can hand
    // the key to wpctl.
    function stepVolume(node, delta) {
        if (!node || !node.audio) return false
        node.audio.volume = Math.max(0, Math.min(1, node.audio.volume + Number(delta)))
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
    // the time, every other device and stream only while something shows it (a bound stream
    // reports every change). Demand comes from page counters (Settings > Audio, MprisService)
    // and from the panels below. Capture streams are bound whenever there are any, for
    // `micInUse`; they are few.
    property int nodeTrackers: 0
    function trackNodes() { nodeTrackers += 1 }
    function untrackNodes() { nodeTrackers = Math.max(0, nodeTrackers - 1) }
    readonly property var nodePanels: ["volumePopup", "privacyPopup", "controlCenter"]
    readonly property bool nodesWanted: nodeTrackers > 0
        || nodePanels.indexOf(PanelService.active) >= 0
    // Released a moment after the last one leaves: rows still on screen during a close
    // animation keep their values, and a quick reopen binds nothing again.
    property bool nodesBound: false
    onNodesWantedChanged: {
        if (nodesWanted) {
            nodeRelease.stop()
            nodesBound = true
        } else {
            nodeRelease.restart()
        }
    }
    Component.onCompleted: nodesBound = nodesWanted
    Timer { id: nodeRelease; interval: 2000; onTriggered: root.nodesBound = root.nodesWanted }

    PwObjectTracker {
        objects: {
            const list = (root.nodesBound ? root.sinks.concat(root.sources, root.playbackStreams)
                : root.micKeyBinding ? root.sources.slice() : []).concat(root.inputStreams)
            for (const node of [root.sink, root.source]) {
                if (node && list.indexOf(node) < 0) list.push(node)
            }
            return list
        }
    }
}
