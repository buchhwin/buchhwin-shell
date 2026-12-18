import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/audio/AudioLabelLogic.js" as L

// AudioService.setVolume, the one place every volume slider writes through:
// whole percent, and no write when the node has that already (not one per
// pointer event). Against stand-in nodes that count their writes. Then the
// volume keys' step, and which PipeWire nodes are bound when (the shell's
// idle cost: a bound node reports every change).
ShellRoot {
    Component.onCompleted: {
        // The stand-in's setter counts its writes on the node.
        const counted = { writes: 0, audio: null }
        counted.audio = { _volume: 0.5, muted: false,
            get volume() { return this._volume },
            set volume(value) { this._volume = value; counted.writes += 1 } }

        AudioService.setVolume(counted, 0.5031)
        T.eq(counted.writes, 0, "a move within the same percent writes nothing")
        AudioService.setVolume(counted, 0.5172)
        T.eq([counted.writes, counted.audio.volume], [1, 0.52], "a new percent is written, rounded")
        AudioService.setVolume(counted, 0.5212)
        T.eq(counted.writes, 1, "and the next move inside it again nothing")
        AudioService.setVolume(counted, 1.7)
        T.eq(counted.audio.volume, 1, "above the top it is the top")
        AudioService.setVolume(counted, -0.2)
        T.eq(counted.audio.volume, 0, "below zero zero")

        counted.audio.muted = true
        AudioService.setVolume(counted, 0.004)
        T.eq([counted.audio.volume, counted.audio.muted], [0, true], "a value that rounds to nothing leaves the mute on")
        AudioService.setVolume(counted, 0.3)
        T.eq([counted.audio.volume, counted.audio.muted], [0.3, false], "raising it unmutes")
        counted.audio.muted = true
        const before = counted.writes
        AudioService.setVolume(counted, 0.3)
        T.eq([counted.writes, counted.audio.muted], [before, false], "the same volume still unmutes, without a volume write")

        AudioService.setVolume(null, 0.5)
        AudioService.setVolume({}, 0.5)
        T.ok(true, "a node that is not bound is left alone")

        // ---- the volume keys ----------------------------------------------
        T.eq([L.stepVolume(0.5, 0.05), L.stepVolume(0.98, 0.05), L.stepVolume(0.02, -0.05)], [0.55, 1, 0],
             "a key steps within 0 and 1")
        T.eq(L.stepVolume(1.5, 0.05), 1.5, "above 100 % (pavucontrol) a step up leaves it, rather than dropping to 100 %")
        T.eq(Math.round(L.stepVolume(1.5, -0.05) * 100), 145, "and a step down is one step, not a fall of 50")
        const keyed = { writes: 0, audio: null }
        keyed.audio = { _volume: 1.5, muted: false,
            get volume() { return this._volume },
            set volume(value) { this._volume = value; keyed.writes += 1 } }
        T.eq([AudioService.stepVolume(keyed, 0.05), keyed.writes], [true, 0], "a step up above 100 % writes nothing")
        AudioService.stepVolume(keyed, -0.05)
        T.eq([keyed.writes, Math.round(keyed.audio.volume * 100)], [1, 145], "a step down writes the one step")
        T.eq(AudioService.stepVolume({}, 0.05), false, "a node not bound goes to wpctl")
        T.eq([L.wholePercent(0.5172), L.wholePercent(1.7), L.wholePercent("x")], [0.52, 1, 0], "whole percent within 0 and 1")
        T.eq([L.volumeChanged(0.5, 0.5031), L.volumeChanged(0.5, 0.51)], [false, true],
             "an MPRIS player's level is written only when the percent changes")

        // ---- what is bound ------------------------------------------------
        const sink = { id: "sink" }, other = { id: "other sink" }, mic = { id: "mic" }, headset = { id: "headset mic" }
        const music = { id: "music" }, call = { id: "call" }
        const nodes = { sinks: [sink, other], sources: [mic, headset], playbackStreams: [music],
                        inputStreams: [call], sink: sink, source: mic }
        const names = state => L.boundNodes(Object.assign({}, nodes, state)).map(node => node.id)
        T.eq(names({}), ["call", "sink", "mic"], "at rest: the defaults and the capture streams, no other device, no player")
        T.eq(names({ streamsBound: true }), ["music", "call", "sink", "mic"],
             "a view with the app rows: the playing streams, and still no other device")
        T.eq(names({ devicesBound: true, streamsBound: true }), ["sink", "other sink", "mic", "headset mic", "music", "call"],
             "Settings > Audio: every device too")
        T.eq(names({ micKeyBinding: true }), ["mic", "headset mic", "call", "sink"], "a microphone key press: the inputs")
        T.eq(L.boundNodes({}), [], "nothing at all")

        // The dashboard's media card and the control center track the position
        // only; the player's volume (its stream, so every stream bound) is the
        // media popup's alone.
        const trackedBefore = AudioService.nodeTrackers
        MprisService.trackers += 1
        T.eq(AudioService.nodeTrackers, trackedBefore, "a position tracker binds no stream")
        MprisService.volumeTrackers += 1
        T.eq(AudioService.nodeTrackers, trackedBefore + 1, "a volume tracker does")
        MprisService.volumeTrackers -= 1
        MprisService.trackers -= 1
        T.eq(AudioService.nodeTrackers, trackedBefore, "and lets go again")

        // A write from Settings → Audio, beside its own level: the OSD keeps quiet a moment.
        AudioService.quietUntil = 0
        AudioService.setVolume(counted, 0.4)
        AudioService.toggleMute(counted)
        T.eq(AudioService.quietUntil, 0, "a key or the popup's slider leaves the OSD alone")
        AudioService.setVolume(counted, 0.45, true)
        T.ok(AudioService.quietUntil > Date.now(), "a quiet write keeps it quiet")
        AudioService.quietUntil = 0
        const muted = counted.audio.muted
        AudioService.toggleMute(counted, true)
        T.ok(counted.audio.muted !== muted && AudioService.quietUntil > Date.now(), "so does a quiet mute")

        T.finish("AudioVolumeTest")
    }
}
