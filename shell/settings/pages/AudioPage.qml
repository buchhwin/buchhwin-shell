import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import qs.shell.controlcenter.pages

ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap

    // Bound only while the page is in sight: Settings hides pages, it keeps them.
    PageActivity {
        onOpened: AudioService.trackNodes()
        onClosed: AudioService.untrackNodes()
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Output"
        description: AudioService.ready ? "" : "PipeWire is not ready"

        Repeater {
            // Kept rows: a new node list must not end a drag or take the focus.
            model: ScriptModel { values: AudioService.sinks }
            ListRow {
                level: 1
                required property var modelData
                // The port as the title, the card under it (AudioService.labelParts).
                readonly property var parts: AudioService.labelParts(modelData, AudioService.sinks)
                Layout.fillWidth: true
                Layout.leftMargin: -Metrics.settingsCardPadX
                Layout.rightMargin: -Metrics.settingsCardPadX
                icon: AudioService.deviceIcon(modelData, false)
                title: parts.title
                subtitle: [parts.subtitle, modelData === AudioService.sink ? "In use" : ""].filter(part => part.length).join(" · ")
                selected: modelData === AudioService.sink
                onClicked: AudioService.setDefaultSink(modelData)
            }
        }
        EmptyState { Layout.fillWidth: true; row: true; visible: AudioService.sinks.length === 0; icon: "󰓃"; title: "No output devices" }
        SettingRow {
            label: "Volume"
            wide: true
            ShellButton {
                icon: AudioService.volumeIcon(AudioService.volume, AudioService.muted)
                variant: "ghost"
                compact: true
                toolTip: AudioService.muted ? "Unmute" : "Mute"
                onClicked: AudioService.toggleMute(AudioService.sink)
            }
            ShellSlider {
                slim: true
                Layout.fillWidth: true
                value: AudioService.volume
                onMoved: value => AudioService.setVolume(AudioService.sink, value)
            }
            ShellText { text: Math.round(AudioService.volume * 100) + "%"; role: "small"; muted: true; Layout.minimumWidth: Metrics.iconXl } // digits: font - beside its own level
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Input"
        description: AudioService.micInUse ? "In use" : ""

        Repeater {
            model: ScriptModel { values: AudioService.sources }
            ListRow {
                level: 1
                required property var modelData
                // The port as the title, the card under it (AudioService.labelParts).
                readonly property var parts: AudioService.labelParts(modelData, AudioService.sources)
                Layout.fillWidth: true
                Layout.leftMargin: -Metrics.settingsCardPadX
                Layout.rightMargin: -Metrics.settingsCardPadX
                icon: AudioService.deviceIcon(modelData, true)
                title: parts.title
                subtitle: [parts.subtitle, modelData === AudioService.source ? "In use" : ""].filter(part => part.length).join(" · ")
                selected: modelData === AudioService.source
                onClicked: AudioService.setDefaultSource(modelData)
            }
        }
        EmptyState { Layout.fillWidth: true; row: true; visible: AudioService.sources.length === 0; icon: "󰍬"; title: "No input devices" }
        SettingRow {
            label: "Input volume"
            wide: true
            ShellButton {
                icon: AudioService.micMuted ? "󰍭" : "󰍬"
                variant: "ghost"
                compact: true
                toolTip: AudioService.micMuted ? "Unmute" : "Mute"
                onClicked: AudioService.toggleMute(AudioService.source)
            }
            ShellSlider {
                slim: true
                Layout.fillWidth: true
                value: AudioService.micVolume
                onMoved: value => AudioService.setVolume(AudioService.source, value)
            }
            ShellText { text: Math.round(AudioService.micVolume * 100) + "%"; role: "small"; muted: true; Layout.minimumWidth: Metrics.iconXl } // digits: font - beside its own level
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Applications"

        EmptyState { Layout.fillWidth: true; row: true; visible: AudioService.playbackStreams.length === 0; icon: "󰝛"; title: "No app is playing audio" }
        Repeater {
            model: ScriptModel { values: AudioService.playbackStreams }
            StreamRow { required property var modelData; node: modelData; Layout.fillWidth: true }
        }
    }
}
