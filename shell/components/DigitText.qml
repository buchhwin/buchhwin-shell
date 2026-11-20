import QtQuick
import qs.theme

// A number on screen - a time, a level, a temperature - as text in the
// interface font, or in the dot-matrix font when the look draws its digits
// that way (Typography.digitStyle, theme/Looks.js; Doto since round 22, which
// draws every character, a "PM" too). Takes what the Text took, so a clock
// is one line whichever way it is drawn. The dots stand as tall as the
// font's capitals, so the two sizes read alike.
//
// Which numbers are one (round 22, one rule for every surface): a number that
// is the reading of its place - a clock, a level, a temperature, a count on a
// badge, the figure heading a popup or a page, the notch's, the lock's, an
// OSD's - is a DigitText. A number inside words or in a row of a list (a
// health line, a limit beside its slider, a forecast's rows) stays in the
// font: dots in a line of text read as two different things (round 20).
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
    // Heavier dots: `bold` for a clock or a level that is the thing to read
    // in a small place, `heavy` for a large readout (a clock across a card),
    // whose regular dots read as a grey pattern rather than digits.
    property bool bold: false
    property bool heavy: pixelSize >= Typography.headlineSize
    // How much larger the dots stand than the font's capitals (1 = alike).
    property real dotScale: 1
    // The look's digits, or another look's (a look card's sketch on the
    // Theme page shows the look it stands for).
    property string digitStyle: Typography.digitStyle
    // Always plain, as its Text is: markup in a string is never rendered
    // (and a check that holds every text of a widget to it can ask).
    readonly property int textFormat: Text.PlainText

    // A spaced colon (" : ", the large clocks' in the font) stands tight in
    // the dots - spaced, it stood four pitches off its digits, where the lock
    // and the notch stand one (round 22). The font keeps its spacing.
    readonly property bool dots: digitStyle === "dots"
    readonly property string shownText: dots && text.indexOf(" : ") >= 0 ? text.replace(/ : /g, ":") : text
    // Doto draws its colon as two crosses of five dots each, which read as a
    // "‡" at a clock's size; between the digits the colon is two plain dots
    // on the font's grid instead (round 22). Every other character is the
    // font's.
    readonly property bool splitColon: dots && shownText.indexOf(":") >= 0
    readonly property real dotSize: Math.round(label.font.pixelSize * dotFontSize)
    // The grid: seven rows to the capitals (0.7 of the size), a dot a little
    // under its pitch - fuller for bold dots.
    readonly property real pitch: label.font.pixelSize * 0.1
    readonly property real dotFontSize: bold ? 0.09 : heavy ? 0.085 : 0.08
    // What a Text calls contentWidth: the drawn width, whatever `width` is.
    readonly property real contentWidth: splitColon ? row.implicitWidth : label.contentWidth
    implicitWidth: splitColon ? row.implicitWidth : label.implicitWidth
    implicitHeight: label.implicitHeight

    Text {
        id: label
        visible: !root.splitColon
        width: root.width > 0 ? root.width : implicitWidth
        anchors.verticalCenter: parent.verticalCenter
        text: root.shownText
        color: root.color
        font.family: root.dots ? Typography.dotFamily : root.family
        font.pixelSize: root.dots ? Math.round(root.pixelSize * root.dotScale) : root.pixelSize
        font.weight: root.dots ? Font.Normal : root.weight
        font.variableAxes: root.dots ? Typography.dotAxes(root.bold ? Typography.dotWeightBold
                                                          : root.heavy ? Typography.dotWeightHeavy : Typography.dotWeight)
                                     : ({})
        font.letterSpacing: root.dots ? 0 : root.letterSpacing
        font.features: { "tnum": 1 }
        horizontalAlignment: root.horizontalAlignment
        lineHeight: root.lineHeight
        elide: root.elide
        textFormat: Text.PlainText
        renderType: Typography.renderType
    }
    Row {
        id: row
        visible: root.splitColon
        anchors.verticalCenter: parent.verticalCenter
        x: root.horizontalAlignment === Text.AlignHCenter ? Math.round((root.width - implicitWidth) / 2)
            : root.horizontalAlignment === Text.AlignRight ? root.width - implicitWidth : 0
        Repeater {
            // Read from the text itself: `parts` may still be the last
            // text's while `splitColon` already follows the new one.
            model: root.splitColon ? Math.max(0, root.shownText.split(":").length * 2 - 1) : 0
            Item {
                id: piece
                required property int index
                readonly property bool colon: index % 2 === 1
                implicitWidth: colon ? Math.round(root.pitch * 3) : segment.implicitWidth
                implicitHeight: label.implicitHeight
                Text {
                    id: segment
                    visible: !piece.colon
                    anchors.verticalCenter: parent.verticalCenter
                    text: piece.colon ? "" : (root.shownText.split(":")[piece.index / 2] || "")
                    color: root.color
                    font: label.font
                    textFormat: Text.PlainText
                    renderType: Typography.renderType
                }
                // Rows 2 and 4 of the seven the capitals stand on.
                Repeater {
                    model: piece.colon ? [2, 4] : []
                    Rectangle {
                        required property int modelData
                        width: root.dotSize
                        height: root.dotSize
                        radius: width / 2
                        color: root.color
                        x: Math.round((piece.width - width) / 2)
                        y: Math.round(segment.y + segment.baselineOffset - root.pitch * 7 + root.pitch * (modelData + 0.5) - height / 2)
                    }
                }
            }
        }
    }
}
