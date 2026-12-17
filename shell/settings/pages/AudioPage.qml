import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import qs.shell.controlcenter.pages

// Settings > Audio: output and input devices with volume, per-app volume and
// device details.
ColumnLayout {
    id: root
    spacing: Metrics.pageGap

    // The devices and streams are bound only while this page is in sight
    // (PageActivity): the Settings panel hides instead of destroying it.
    PageActivity {
        onOpened: AudioService.trackNodes()
        onClosed: AudioService.untrackNodes()
    }

    // Output and input side by side where the page is wide (round 20).
    GridLayout {
        Layout.fillWidth: true
        columns: root.width >= Metrics.settingsTwoColumns ? 2 : 1
        columnSpacing: Metrics.pageGap
        rowSpacing: Metrics.pageGap
        SettingsSection {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            title: "Output"
            description: AudioService.ready ? "" : "PipeWire is not ready"
            hint: "Speakers and headphones. The selected device plays all sound."

            Repeater {
                // Kept rows, not rebuilt ones: AudioService's lists are new
                // whenever any PipeWire node comes or goes (a notification
                // sound, a browser tab), and a rebuilt row ended a slider drag
                // under the hand and took the keyboard focus. The nodes keep
                // their identity (ScriptModel).
                model: ScriptModel { values: AudioService.sinks }
                ListRow {
                    level: 1
                    required property var modelData
                    // The port as the title and the card beside "In use", as in
                    // the control center (AudioService.labelParts).
                    readonly property var parts: AudioService.labelParts(modelData, AudioService.sinks)
                    Layout.fillWidth: true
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
            Layout.alignment: Qt.AlignTop
            title: "Input"
            description: AudioService.micInUse ? "A microphone is in use right now." : ""
            hint: "The selected microphone is used by all apps. Push to talk: it is on while you hold "
                + ShortcutService.keyHint("SUPER + T", true) + "."

            Repeater {
                model: ScriptModel { values: AudioService.sources }
                ListRow {
                    level: 1
                    required property var modelData
                    // The port as the title and the card beside "In use", as in
                    // the control center (AudioService.labelParts).
                    readonly property var parts: AudioService.labelParts(modelData, AudioService.sources)
                    Layout.fillWidth: true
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
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Applications"
        hint: "Apps that are playing sound right now."

        EmptyState { Layout.fillWidth: true; row: true; visible: AudioService.playbackStreams.length === 0; icon: "󰝛"; title: "No app is playing audio" }
        Repeater {
            model: ScriptModel { values: AudioService.playbackStreams }
            StreamRow { required property var modelData; node: modelData; Layout.fillWidth: true }
        }
    }

}
