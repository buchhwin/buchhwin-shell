import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import qs.shell.controlcenter.pages

// Volume pill/widget: output volume and mute, output devices, per-app volume
// and the microphone switch.
PopupPanel {
    id: root
    panelId: "volumePopup"
    heading: "Audio"
    detail: AudioService.label(AudioService.sink)
    glyph: AudioService.volumeIcon(AudioService.volume, AudioService.muted)
    glyphActive: !AudioService.muted && AudioService.sink !== null
    footerText: "Audio settings"
    onFooterClicked: PanelService.open("settings", { page: "audio" })

    body: ColumnLayout {
        spacing: Metrics.pageGap

        CardSection {
            Layout.fillWidth: true
            padding: Metrics.spaceMd
            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                ShellButton {
                    icon: AudioService.volumeIcon(AudioService.volume, AudioService.muted)
                    iconSize: Metrics.iconMd
                    variant: "ghost"; compact: true
                    toolTip: AudioService.muted ? "Unmute" : "Mute"
                    enabledState: AudioService.sink !== null
                    onClicked: AudioService.toggleMute(AudioService.sink)
                }
                ShellSlider {
                    Layout.fillWidth: true
                    // Named on the slider, as the control center's audio page
                    // names its own: the glyph and the figure beside it are
                    // siblings, and a screen reader said "slider, 40%".
                    accessibleName: "Output volume"
                    value: AudioService.volume
                    enabledState: AudioService.sink !== null
                    onMoved: value => AudioService.setVolume(AudioService.sink, value)
                }
                ShellText {
                    Layout.minimumWidth: Metrics.iconXl
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(AudioService.volume * 100) + "%"  // digits: font - beside its own level
                    role: "small"; muted: true
                    font.features: { "tnum": 1 }
                }
            }
        }

        ScrollList {
            id: outputs
            Layout.fillWidth: true
            title: "Output"
            // Three whole rows and the two gaps between them (the list's
            // spaceXxs) under the title: the height counts the card's
            // padding and its title too (ScrollList.contentMax), and at three
            // rows' height alone only two fitted - with the desk's three
            // outputs the one in use, the one with the check, was the third.
            // The title's height does not depend on this, so no loop.
            maxHeight: Metrics.rowHeight * 3 + Metrics.spaceXxs * 2 + outputs.padding * 2 + outputs.headHeight
            Repeater {
                // Kept rows (see AudioPage): PipeWire's nodes keep their
                // identity, AudioService's lists do not.
                model: ScriptModel { values: AudioService.sinks }
                ListRow {
                    level: 1
                    required property var modelData
                    // The port as the title, the card under it
                    // (AudioService.labelParts).
                    readonly property var parts: AudioService.labelParts(modelData, AudioService.sinks)
                    width: parent.width
                    icon: AudioService.deviceIcon(modelData, false)
                    title: parts.title
                    subtitle: parts.subtitle
                    selected: modelData === AudioService.sink
                    onClicked: AudioService.setDefaultSink(modelData)
                    ShellIcon { visible: modelData === AudioService.sink; glyph: Icons.check; size: Metrics.iconSm; color: Colors.accentForeground }
                }
            }
        }

        ScrollList {
            Layout.fillWidth: true
            title: "Applications"
            maxHeight: Metrics.popupListHeight
            EmptyState {
                visible: AudioService.playbackStreams.length === 0
                // Inset like the rows (ListRow's spaceLg), so its icon lines
                // up with theirs instead of sitting at the card's padding.
                x: Metrics.spaceLg
                width: parent.width - Metrics.spaceLg * 2
                row: true
                icon: "󰝛"
                title: "No app is playing audio"
            }
            Repeater {
                model: ScriptModel { values: AudioService.playbackStreams }
                // Inset like the output rows above (ListRow's spaceLg), so the
                // app icons line up with the device icons instead of sitting
                // at the card's padding.
                StreamRow {
                    required property var modelData
                    node: modelData
                    showOutput: false
                    x: Metrics.spaceLg
                    width: parent.width - Metrics.spaceLg * 2
                }
            }
        }

        // No rule next to a card: the card already separates the block.
        CardSection {
            Layout.fillWidth: true
            padding: Metrics.spaceSm
            ListRow {
                Layout.fillWidth: true
                level: 1
                // The input's port ("Digital Microphone") where the card
                // goes without saying, not the whole description: the
                // card's name came first and the line ended "Ryzen HD Audio
                // Controller Di…" (AudioService.shortLabel).
                readonly property string device: AudioService.shortLabel(AudioService.source, AudioService.sources)
                icon: AudioService.micMuted ? "󰍭" : "󰍬"
                title: "Microphone"
                subtitle: AudioService.source === null ? "No input device"
                    : AudioService.micMuted ? "Muted" : AudioService.micInUse ? "In use · " + device
                    : device
                onClicked: AudioService.toggleMute(AudioService.source)
                ShellToggle {
                    checked: !AudioService.micMuted
                    enabledState: AudioService.source !== null
                    onToggled: AudioService.toggleMute(AudioService.source)
                }
            }
        }
    }
}
