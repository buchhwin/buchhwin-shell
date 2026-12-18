import Quickshell
import QtQuick
import qs.services
import qs.shell.controlcenter.pages
import "Harness.js" as T
import "../../services/audio/AudioLabelLogic.js" as Labels

// The audio widget's app rows (AppVolumeRow) and the setters behind them
// (AudioService.setGroupVolume, setGroupMuted): a row whose app plays nothing
// stands empty without an error, a group's level and mute reach every
// stream of it, and the rows are keyed by the name shown (AudioService.appGroups:
// streamName, then groupByName), so Citrix's two sound engines are one row.
// Against stand-in nodes; nothing here reaches PipeWire.
ShellRoot {
    id: root

    FloatingWindow {
        implicitWidth: 300
        implicitHeight: 40
        AppVolumeRow { id: gone; width: 300; appKey: "no such app" }
    }

    Component.onCompleted: {
        T.eq(gone.nodes, [], "an app that plays nothing has no streams")
        T.eq(gone.first, null, "nor a first one")
        T.eq(gone.muted, false, "and is not muted")
        T.eq(gone.name, "no such app", "its name is its key")

        const stream = (volume, muted) => ({ audio: { volume: volume, muted: muted } })
        const citrix = [stream(0.2, true), stream(0.2, false), stream(0.5, true)]
        AudioService.setGroupMuted(citrix, true)
        T.eq(citrix.map(node => node.audio.muted), [true, true, true], "muting an app mutes every stream")
        AudioService.setGroupMuted(citrix, false)
        T.eq(citrix.map(node => node.audio.muted), [false, false, false], "and unmuting unmutes every one")

        AudioService.setGroupMuted(citrix, true)
        AudioService.setGroupVolume(citrix, 0.4)
        T.eq(citrix.map(node => node.audio.volume), [0.4, 0.4, 0.4], "a level reaches every stream")
        T.eq(citrix.map(node => node.audio.muted), [false, false, false], "and a level above 0 unmutes them")
        AudioService.setGroupVolume(citrix, 0)
        T.eq(citrix.map(node => node.audio.volume), [0, 0, 0], "down to nothing")

        const mixed = [stream(0.3, false), null, {}]
        AudioService.setGroupMuted(mixed, true)
        AudioService.setGroupVolume(mixed, 0.6)
        T.eq([mixed[0].audio.volume, mixed[0].audio.muted], [0.6, false],
             "a stream that went or is not bound is passed over, the rest are set")
        AudioService.setGroupMuted([], true)
        AudioService.setGroupVolume([], 0.5)
        T.ok(true, "an app without streams sets nothing")

        // Citrix plays as two engines of one program, beside another app: keyed as
        // appGroups keys them, one row for Citrix with both streams.
        const node = (binary, name) => ({ properties: { "application.process.binary": binary, "application.name": name } })
        const playing = [node("wfica", "HdxRtcEngine"), node("buchhwin-test-player", "Test Player"), node("hdxrtcengine", "WEBRTC VoiceEngine")]
        const groups = Labels.groupByName(playing.map(item => AudioService.streamName(item)))
        T.eq(groups.map(group => [group.key, group.indices]), [["Citrix Workspace", [0, 2]], ["Test Player", [1]]],
             "Citrix's engines are one row by the name shown, the other app its own")
        T.finish("AudioWidgetTest")
    }
}
