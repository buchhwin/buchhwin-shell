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

    // Bound only while the page is in sight: Settings hides pages, it keeps them. Every
    // device, for its port in the row's title, and the app streams.
    PageActivity {
        onOpened: AudioService.trackDevices()
        onClosed: AudioService.untrackDevices()
    }

    // The figures beside the levels are as wide as "100%", so the device and app sliders
    // end in one line and keep their length while dragged.
    TextMetrics { id: widest; font.family: Typography.family; font.pixelSize: Typography.smallSize; font.features: { "tnum": 1 }; text: "100%" }  // digits: font - the figures' widest reading
    readonly property real figureWidth: Math.ceil(widest.advanceWidth)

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
                // The default is the selected row; no words for it.
                subtitle: parts.subtitle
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
                // Faded while muted, and still without an output, as the audio widget's.
                dimmed: AudioService.muted
                enabledState: !!AudioService.sink
                onMoved: value => AudioService.setVolume(AudioService.sink, value)
            }
            ShellText { text: Math.round(AudioService.volume * 100) + "%"; role: "small"; muted: true; font.features: { "tnum": 1 }; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: root.figureWidth; Layout.minimumWidth: root.figureWidth } // digits: font - beside its own level
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Input"
        // An app recording now: the microphone in the warning ink, as the clock shows it,
        // rather than words.
        actions: ShellIcon {
            visible: AudioService.micInUse
            glyph: "󰍬"
            size: Metrics.iconSm
            color: Colors.warning
            Accessible.name: "An app is recording"
        }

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
                subtitle: parts.subtitle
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
                dimmed: AudioService.micMuted
                enabledState: !!AudioService.source
                onMoved: value => AudioService.setVolume(AudioService.source, value)
            }
            ShellText { text: Math.round(AudioService.micVolume * 100) + "%"; role: "small"; muted: true; font.features: { "tnum": 1 }; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: root.figureWidth; Layout.minimumWidth: root.figureWidth } // digits: font - beside its own level
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Applications"

        EmptyState { Layout.fillWidth: true; row: true; visible: AudioService.appGroups.length === 0; icon: "󰝛"; title: "No app is playing audio" }
        // One row per app, as the audio widget has them (AppVolumeRow): its name, then its
        // icon that mutes it and its level, laid out as the volume rows above. By the app
        // names, so a row keeps a slider drag while its streams come and go.
        Repeater {
            model: ScriptModel { values: AudioService.appGroups.map(group => group.key) }
            SettingRow {
                id: appRow
                required property var modelData
                readonly property var group: AudioService.appGroups.find(entry => entry.key === appRow.modelData)
                label: group && group.nodes.length ? AudioService.streamName(group.nodes[0]) : appRow.modelData
                wide: true
                AppVolumeRow { appKey: appRow.modelData; slim: true; spacing: Metrics.spaceSm; endWidth: root.figureWidth; Layout.fillWidth: true }
            }
        }
    }
}
