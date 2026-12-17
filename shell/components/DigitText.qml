import QtQuick
import qs.theme

// A number on screen - a time, a level, a temperature - in the interface
// font with tabular figures, so a clock does not jitter as it ticks. Takes
// what a Text takes.
//
// Which numbers are one: a number that is the reading of its place - a
// clock, a level, a temperature, a count on a badge, the figure heading a
// popup or a page, the notch's, the lock's, an OSD's - is a DigitText. A
// number inside words or in a row of a list stays a plain text.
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
    // Always plain, as its Text is: markup in a string is never rendered
    // (and a check that holds every text of a widget to it can ask).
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
