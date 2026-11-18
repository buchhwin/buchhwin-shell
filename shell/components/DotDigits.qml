import QtQuick
import qs.theme
import "../../services/appearance/DotGlyphLogic.js" as Dots

// Digits as a dot matrix: a 5 x 7 grid of round dots per character, `size`
// tall (DotGlyphLogic has the glyphs and the arithmetic). Built to be cheap
// to tick: one slot per character with its grid of dots, and a change of
// the text changes which dots are lit - a binding each - rather than
// rebuilding anything. Only a change in the number of characters (or a
// character of another width, the colon beside a digit) makes or drops a
// slot. Set `text` to what a Text would show; DigitText chooses between
// this and a font.
Item {
    id: root
    property string text: ""
    property real size: Typography.bodySize
    property real gapRatio: Typography.dotGap
    property color color: Colors.text

    readonly property var m: Dots.metrics(size, gapRatio)
    implicitWidth: Dots.width(text, size, gapRatio)
    implicitHeight: size

    Row {
        spacing: root.m.pitch
        Repeater {
            // The count, not the characters: a new time keeps its slots.
            model: root.text.length
            Item {
                id: slot
                required property int index
                readonly property string character: root.text.charAt(index)
                readonly property int cols: Dots.glyph(character).cols
                width: cols * root.m.pitch - root.m.gap
                height: root.size
                Repeater {
                    model: slot.cols * Dots.ROWS
                    Rectangle {
                        required property int index
                        readonly property int row: Math.floor(index / slot.cols)
                        readonly property int col: index % slot.cols
                        x: col * root.m.pitch
                        y: row * root.m.pitch
                        width: root.m.dot
                        height: root.m.dot
                        radius: width / 2
                        color: root.color
                        visible: Dots.lit(slot.character, row, col)
                    }
                }
            }
        }
    }
}
