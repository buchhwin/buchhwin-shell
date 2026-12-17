import QtQuick
import qs.theme

// A reading (a time, a level, a temperature) in tabular figures, so a clock does not jitter as it
// ticks. A number inside words or in a list row stays plain text.
Item {
    id: root
    property string text: ""
    property color color: Colors.text
    property real pixelSize: Typography.bodySize
    property int weight: Typography.regular
    property string family: Typography.family
    property real letterSpacing: 0
    property int horizontalAlignment: Text.AlignLeft
    property real lineHeight: 1
    property int elide: Text.ElideNone
    // Always plain: markup is never rendered, and the text checks can ask.
    readonly property int textFormat: Text.PlainText

    // What a Text calls contentWidth: the drawn width, whatever `width` is.
    readonly property real contentWidth: label.contentWidth
    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight
    baselineOffset: label.baselineOffset

    Text {
        id: label
        width: root.width > 0 ? root.width : implicitWidth
        text: root.text
        color: root.color
        font.family: root.family
        font.pixelSize: root.pixelSize
        font.weight: root.weight
        font.letterSpacing: root.letterSpacing
        font.features: { "tnum": 1 }
        horizontalAlignment: root.horizontalAlignment
        lineHeight: root.lineHeight
        elide: root.elide
        textFormat: Text.PlainText
        renderType: Typography.renderType
    }
}
