import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T

// AudioService.setVolume, the one place every volume slider and the media
// popup's stream volume write through: in whole percent, and no write when
// that is what the node has already - a drag used to set the node on every
// pointer event. Against stand-in nodes that count their writes.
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

        T.finish("AudioVolumeTest")
    }
}
