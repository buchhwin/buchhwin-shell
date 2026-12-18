import QtQuick
import qs.shell.widgets
import qs.theme
import qs.services

// Shows while the microphone is recording or the screen is shared; hidden
// otherwise. Both at once: both glyphs, side by side as the clock's hints.
WidgetBase {
    id: root
    readonly property bool sharing: HyprlandService.screencastActive
    readonly property bool recording: AudioService.micInUse
    hasData: sharing || recording
    icon: sharing ? "󰹑" : "󰍬"
    iconColor: sharing ? dangerInk : warningInk
    glyph: sharing && recording ? both : null
    label: sharing && recording ? "Screen and microphone" : sharing ? "Screen is shared" : "Microphone active"
    maxLabelWidth: 200
    name: "In use"

    Component {
        id: both
        Row {
            spacing: root.columnSpacing
            Repeater {
                model: [{ glyph: "󰹑", ink: root.dangerInk }, { glyph: "󰍬", ink: root.warningInk }]
                Text {
                    required property var modelData
                    text: modelData.glyph
                    color: modelData.ink
                    font.family: Typography.iconFamily
                    font.pixelSize: Typography.titleSize * root.scaleFactor
                    textFormat: Text.PlainText
                    renderType: Typography.renderType
                }
            }
        }
    }
}
