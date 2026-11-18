import QtQuick
import qs.theme
import "../../services/appearance/DotGlyphLogic.js" as Dots

// A number on screen - a time, a level, a temperature - as text in the
// interface font, or as a dot matrix when the look draws its digits that way
// (Typography.digitStyle, theme/Looks.js). Takes what the Text took, so a
// clock is one line whichever way it is drawn; a text the matrix cannot draw
// (a 12-hour "PM", a second line) stays a font. The dots stand as tall as
// the font's capitals, so the two sizes read alike.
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
    // The matrix's dot gap: heavier dots for a big number (a clock across a
    // card), whose thin dots read as a grey pattern rather than digits.
    property bool bold: false
    property real gapRatio: bold ? Typography.dotGapBold
        : pixelSize >= Typography.headlineSize ? Typography.dotGapHeavy : Typography.dotGap
    // How much larger the matrix stands than the font's capitals (1 = alike).
    property real dotScale: 1
    // Always plain, as its Text is: markup in a string is never rendered
    // (and a check that holds every text of a widget to it can ask).
    readonly property int textFormat: Text.PlainText

    // A spaced colon (" : ", the large clocks' in the font) is two empty
    // columns either side in the matrix - the colon stood four pitches off
    // its digits, where the lock and the notch stand one (round 22). The
    // matrix draws it tight; the font keeps its spacing.
    readonly property string matrixText: text.indexOf(" : ") >= 0 ? text.replace(/ : /g, ":") : text
    readonly property bool dots: Typography.digitStyle === "dots" && Dots.drawable(matrixText)
    // What a Text calls contentWidth: the drawn width, whatever `width` is.
    readonly property real contentWidth: dots ? matrix.implicitWidth : label.contentWidth
    implicitWidth: dots ? matrix.implicitWidth : label.implicitWidth
    implicitHeight: dots ? Math.max(label.implicitHeight, matrix.implicitHeight) : label.implicitHeight

    Text {
        id: label
        visible: !root.dots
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
    DotDigits {
        id: matrix
        visible: root.dots
        text: root.dots ? root.matrixText : ""
        color: root.color
        size: Math.round(root.pixelSize * Typography.dotCapHeight * root.dotScale)
        gapRatio: root.gapRatio
        anchors.verticalCenter: parent.verticalCenter
        x: root.horizontalAlignment === Text.AlignHCenter ? Math.round((root.width - implicitWidth) / 2)
            : root.horizontalAlignment === Text.AlignRight ? root.width - implicitWidth : 0
    }
}
