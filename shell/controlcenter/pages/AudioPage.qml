import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The audio view of the control center's page and of the volume popup: output and input
// side by side, each its level on top and its devices under it, the applications across
// both below, and on the page the device info under them. The lists are kept rows
// (ScriptModel over PipeWire's nodes, which keep their identity): AudioService's lists are
// new whenever any node comes or goes, and rebuilt rows end a slider drag under the hand.
GridLayout {
    id: root
    // The page's device info card; the popup leaves it out.
    property bool showInfo: true
    columns: width >= Metrics.compactWidth ? 2 : 1
    columnSpacing: Metrics.pageGap
    rowSpacing: Metrics.pageGap

    CardSection {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        title: "Output"
        spacing: Metrics.spaceSm
        RowLayout {
            Layout.fillWidth: true
            ShellButton { focusOnTab: false; toolTip: AudioService.muted ? "Unmute" : "Mute"; icon: AudioService.volumeIcon(AudioService.volume, AudioService.muted); variant: "ghost"; compact: true; enabledState: AudioService.sink !== null; onClicked: AudioService.toggleMute(AudioService.sink) }
            ShellSlider { focusOnTab: false; Layout.fillWidth: true; accessibleName: "Output volume"; value: AudioService.volume; dimmed: AudioService.muted; enabledState: AudioService.sink !== null; onMoved: value => AudioService.setVolume(AudioService.sink, value) }
            // A fixed width with even digits, so the slider beside it keeps its length
            // while dragged.
            ShellText {
                Layout.minimumWidth: Metrics.iconXl
                horizontalAlignment: Text.AlignRight
                text: Math.round(AudioService.volume * 100) + "%"  // digits: font - beside its own level
                role: "small"; muted: true
                font.features: { "tnum": 1 }
            }
        }
        Repeater {
            model: ScriptModel { values: AudioService.sinks }
            ListRow {
                focusOnTab: false
                level: 1
                required property var modelData
                // The port as the title, the card under it: the whole description elided
                // at the right hid what tells two devices apart (AudioService.labelParts).
                readonly property var parts: AudioService.labelParts(modelData, AudioService.sinks)
                Layout.fillWidth: true
                icon: AudioService.deviceIcon(modelData, false)
                title: parts.title
                subtitle: parts.subtitle
                selected: modelData === AudioService.sink
                onClicked: AudioService.setDefaultSink(modelData)
            }
        }
    }

    CardSection {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        title: "Input"
        spacing: Metrics.spaceSm
        RowLayout {
            Layout.fillWidth: true
            ShellButton { focusOnTab: false; toolTip: AudioService.micMuted ? "Unmute microphone" : "Mute microphone"; icon: AudioService.micMuted ? "󰍭" : "󰍬"; variant: "ghost"; compact: true; enabledState: AudioService.source !== null; onClicked: AudioService.toggleMute(AudioService.source) }
            ShellSlider { focusOnTab: false; Layout.fillWidth: true; accessibleName: "Input volume"; value: AudioService.micVolume; dimmed: AudioService.micMuted; enabledState: AudioService.source !== null; onMoved: value => AudioService.setVolume(AudioService.source, value) }
            ShellText {
                Layout.minimumWidth: Metrics.iconXl
                horizontalAlignment: Text.AlignRight
                text: Math.round(AudioService.micVolume * 100) + "%"  // digits: font - beside its own level
                role: "small"; muted: true
                font.features: { "tnum": 1 }
            }
        }
        Repeater {
            model: ScriptModel { values: AudioService.sources }
            ListRow {
                focusOnTab: false
                level: 1
                required property var modelData
                readonly property var parts: AudioService.labelParts(modelData, AudioService.sources)
                Layout.fillWidth: true
                icon: AudioService.deviceIcon(modelData, true)
                title: parts.title
                subtitle: parts.subtitle
                selected: modelData === AudioService.source
                onClicked: AudioService.setDefaultSource(modelData)
            }
        }
    }

    CardSection {
        Layout.fillWidth: true
        Layout.columnSpan: root.columns
        title: "Applications"
        spacing: Metrics.spaceSm
        EmptyState { visible: AudioService.playbackStreams.length === 0; row: true; icon: "󰝛"; title: "No app is playing audio" }
        // In the columns the devices stand in, as the Wi-Fi popup lays out its networks.
        GridLayout {
            Layout.fillWidth: true
            visible: AudioService.playbackStreams.length > 0
            columns: root.columns
            columnSpacing: Metrics.spaceXl
            rowSpacing: Metrics.spaceSm
            Repeater {
                model: ScriptModel { values: AudioService.playbackStreams }
                StreamRow { required property var modelData; node: modelData; Layout.fillWidth: true; Layout.preferredWidth: 1 }
            }
        }
    }

    CardSection {
        visible: root.showInfo
        Layout.fillWidth: true
        Layout.columnSpan: root.columns
        title: "Device info"
        spacing: Metrics.spaceXs
        ShellText { Layout.fillWidth: true; text: AudioService.label(AudioService.sink); role: "bodyLarge" }
        ShellText {
            Layout.fillWidth: true
            text: AudioService.sink ? (AudioService.sink.name || "") : ""
            role: "caption"; wrapMode: Text.WrapAnywhere; maximumLineCount: 2
        }
        ShellText {
            Layout.fillWidth: true
            text: AudioService.sink && AudioService.sink.audio ? AudioService.sink.audio.channels.length + " channels · Default" : ""
            role: "small"; muted: true
        }
    }
}
