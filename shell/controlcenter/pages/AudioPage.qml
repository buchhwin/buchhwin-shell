import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The audio widget, in the volume popup and on the control center's audio page: the output's
// and the microphone's levels, and under them one level per app that plays. Nothing to set
// up here - devices are chosen in Settings → Audio.
ColumnLayout {
    id: root
    spacing: Metrics.pageGap

    // Mute, level and figure of a device: the output or the microphone.
    component LevelRow: RowLayout {
        id: level
        property var node: null
        property real volume: 0
        property bool muted: false
        property string glyph: ""
        property string name: ""
        Layout.fillWidth: true
        ShellButton { focusOnTab: false; toolTip: (level.muted ? "Unmute " : "Mute ") + level.name; icon: level.glyph; variant: "ghost"; compact: true; enabledState: level.node !== null; onClicked: AudioService.toggleMute(level.node) }
        ShellSlider { focusOnTab: false; Layout.fillWidth: true; accessibleName: level.name + " volume"; value: level.volume; dimmed: level.muted; enabledState: level.node !== null; onMoved: value => AudioService.setVolume(level.node, value) }
        // A fixed width with even digits, so the slider beside it keeps its length
        // while dragged.
        ShellText {
            Layout.minimumWidth: Metrics.iconXl
            horizontalAlignment: Text.AlignRight
            text: Math.round(level.volume * 100) + "%"  // digits: font - beside its own level
            role: "small"; muted: true
            font.features: { "tnum": 1 }
        }
    }

    CardSection {
        Layout.fillWidth: true
        spacing: Metrics.spaceSm
        LevelRow {
            node: AudioService.sink; volume: AudioService.volume; muted: AudioService.muted; name: "output"
            glyph: AudioService.volumeIcon(AudioService.volume, AudioService.muted)
        }
        LevelRow {
            node: AudioService.source; volume: AudioService.micVolume; muted: AudioService.micMuted; name: "microphone"
            glyph: AudioService.micMuted ? "󰍭" : "󰍬"
        }
    }

    // Only the apps that play; none, no card.
    CardSection {
        Layout.fillWidth: true
        visible: AudioService.appGroups.length > 0
        spacing: Metrics.spaceXs
        Repeater {
            // The app names, not the groups: a name keeps its row while its streams come
            // and go, and a rebuilt row would end a slider drag under the hand.
            model: ScriptModel { values: AudioService.appGroups.map(group => group.key) }
            AppVolumeRow { required property var modelData; appKey: modelData; Layout.fillWidth: true }
        }
    }
}
