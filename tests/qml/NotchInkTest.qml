import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.shell.widgets
import "Harness.js" as T
import "../../services/appearance/ContrastLogic.js" as C

// What a widget is handed on the notch: the glyph's neutral ink, which a
// state colour still overrides; the notch's own accent and dim ink, readable
// on black; and the cap a long label ends in "…" at rather than running on.
// No window here, so the layout is never polished: the bound is read where the
// label takes it, not off the laid-out widths.
ShellRoot {
    id: root
    readonly property string longText: "A window title far too long for any cell of the notch's overview"

    Item {
        WidgetBase { id: plain; icon: "x"; label: "42%" }
        WidgetBase {
            id: stated
            icon: "x"
            property bool warning: false
            iconColor: warning ? "#ff0000" : glyphInk
        }
        WidgetBase { id: wide; icon: "x"; label: root.longText }
        WidgetBase { id: large; sizeClass: "large"; icon: "x"; label: root.longText; detail: root.longText }
        WidgetBase { id: dark; icon: "x"; label: "<img src=\"http://127.0.0.1:9/x.png\"> - Brave" }
    }

    // The label Text of a widget: the one showing its label.
    function labelOf(widget) { return widget.children.find(child => child.text === widget.label) }
    function detailOf(widget) { return widget.children.find(child => child.text === widget.detail && child !== labelOf(widget)) }

    Component.onCompleted: {
        const black = String(Colors.notch)

        // ---- the glyph's ink -------------------------------------------
        T.ok(Qt.colorEqual(plain.glyphInk, plain.textColor), "the ink is the text's colour by default")
        T.ok(Qt.colorEqual(plain.iconColor, plain.glyphInk), "and the glyph wears it")
        plain.textColor = Colors.notchText
        T.ok(Qt.colorEqual(plain.iconColor, Colors.notchText), "a surface's text colour reaches the glyph")
        plain.glyphInk = Qt.binding(() => Colors.notchAccent)
        T.ok(Qt.colorEqual(plain.iconColor, Colors.notchAccent), "the ink a surface hands over is the glyph's")
        T.ok(Qt.colorEqual(plain.textColor, Colors.notchText), "and leaves the text as it was")

        stated.glyphInk = Colors.notchAccent
        T.ok(Qt.colorEqual(stated.iconColor, Colors.notchAccent), "a widget without a state shows the ink")
        stated.warning = true
        T.ok(Qt.colorEqual(stated.iconColor, "#ff0000"), "a state colour wins over the ink")

        T.ok(Qt.colorEqual(plain.trackColor, Colors.track), "the meter's groove is the theme's by default")

        // ---- states on a surface that stays dark ---------------------------
        T.ok(Qt.colorEqual(dark.successInk, Colors.success), "a state is the theme's colour by default")
        T.ok(Qt.colorEqual(dark.dangerInk, Colors.danger), "danger too")
        T.ok(Qt.colorEqual(dark.warningInk, Colors.warning), "warning too")
        T.ok(Qt.colorEqual(dark.accentInk, Colors.accentForeground), "and the accent ink")
        dark.onDark = true
        T.ok(Qt.colorEqual(dark.successInk, Colors.successOnDark), "on the notch, the on-dark green")
        T.ok(Qt.colorEqual(dark.dangerInk, Colors.dangerOnDark), "the on-dark red")
        T.ok(Qt.colorEqual(dark.warningInk, Colors.warningOnDark), "the on-dark amber")
        T.ok(Qt.colorEqual(dark.accentInk, Colors.notchAccent), "and the accent made for black")
        for (const ink of [Colors.successOnDark, Colors.dangerOnDark, Colors.warningOnDark, Colors.notchAccent])
            T.ok(C.contrast(String(ink), black) >= 3, "each reads at 3:1 on the notch (" + ink + ")")

        // ---- somebody else's string stays text ----------------------------
        const markup = labelOf(dark)
        T.ok(markup !== undefined && markup.textFormat === Text.PlainText,
             "a label is plain text, so a title with <img> is not fetched")
        T.ok(dark.children.filter(child => child.text !== undefined).every(child => child.textFormat === Text.PlainText),
             "and so is every line of the widget")

        // ---- the notch's own inks --------------------------------------
        T.ok(C.contrast(String(Colors.notchAccent), black) >= 3, "the notch accent keeps 3:1 on black")
        T.eq(String(Colors.notchAccent), C.readable(String(Colors.accent), black, 3), "it is the accent made readable there")
        T.eq(C.readable("#4f8ff7", black, 3), "#4f8ff7", "the calm blue stays as it is")
        T.ok(C.contrast(C.readable("#1a2a6a", black, 3), black) >= 3, "a dark accent is lifted to 3:1")
        // The dim ink is a translucent white; over black that is its grey.
        const subtle = Colors.notchSubtleText
        const grey = C.toHex({ r: subtle.r * subtle.a, g: subtle.g * subtle.a, b: subtle.b * subtle.a })
        T.ok(C.contrast(grey, black) >= 3, "an icon that is off still reads at 3:1 (" + grey + ")")
        const muted = Colors.notchMutedText
        const before = C.toHex({ r: muted.a * 0.4, g: muted.a * 0.4, b: muted.a * 0.4 })
        T.ok(C.contrast(before, black) < 2, "where the dimmed muted ink did not (" + before + ")")

        // ---- the cap of a long label -----------------------------------
        const wideLabel = labelOf(wide)
        T.ok(wideLabel !== undefined && wideLabel.elide === Text.ElideRight, "the label elides")
        T.eq(wideLabel.Layout.maximumWidth, 220, "at the 220-px cap")
        const largeDetail = detailOf(large)
        T.ok(largeDetail !== undefined && largeDetail.elide === Text.ElideRight, "the detail elides too")
        T.eq([labelOf(large).Layout.maximumWidth, largeDetail.Layout.maximumWidth], [220, 220], "at the same cap")

        T.finish("NotchInkTest")
    }
}
