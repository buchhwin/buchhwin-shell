import Quickshell
import QtQuick
import qs.services
import qs.theme
import qs.shell.widgets
import qs.shell.components
import qs.shell.notch
import "Harness.js" as T
import "../../services/appearance/ContrastLogic.js" as C

// The status colours: a good state - a battery charging, a tunnel up - is
// the green, in both themes and on dark, light, black and white panels for
// every swatch and two accents of the user's own. It reads where it is drawn
// (4.5:1 as words on a card, 3:1 as glyphs on any panel step and on the
// black notch), and what a widget wears from it: on the notch with the
// glyphs in the accent a charging battery is still green, a low one red;
// a finished fingerprint enrollment (Settings > Lock screen) is a good state
// too. Under the Nothing look a warning is the look's red (round 23), and a
// critical title in the notch is lifted from it to text's 4.5:1. Only
// Settings and the panel style are touched, and the widgets are plain
// WidgetBase: no service with a side effect (pitfall 82).
ShellRoot {
    id: root
    property int waits: 0
    // The offered swatches, a dark accent of the user's own (lifted on the
    // notch, lightened on dark panels) and a light one (darkened on light).
    readonly property var accents: ["#4f8ff7", "#8b6cf6", "#d46ad8", "#ef5f67", "#f28b3c", "#e7b43c", "#4fbf73", "#50e2cb", "#8f97a6",
                                    "#1a2a6a", "#d8f0ff"]
    readonly property string black: "#000000"

    Item {
        // On a panel (the bar, the desktop).
        WidgetBase { id: panelWidget; icon: "x" }
        // On the notch, with its status glyphs in the accent
        // (notch.accentGlyphs "all"): NotchStrip hands both.
        WidgetBase { id: notchWidget; icon: "x"; onDark: true; glyphInk: Colors.notchAccent }
        // A battery coloured the way BatteryWidget colours it, without
        // PowerService: charging, low or the surface's ink; the level in the
        // state's fill or the accent's.
        WidgetBase {
            id: notchBattery
            property bool charging: false
            property bool low: false
            icon: "x"
            onDark: true
            glyphInk: Colors.notchAccent
            meter: 0.5
            iconColor: charging ? successInk : low ? dangerInk : glyphInk
            meterColor: charging ? successFill : low ? dangerInk : levelFill
        }
        WidgetBase {
            id: panelBattery
            property bool charging: false
            property bool low: false
            icon: "x"
            meter: 0.5
            iconColor: charging ? successInk : low ? dangerInk : glyphInk
            meterColor: charging ? successFill : low ? dangerInk : levelFill
        }
        // The enrollment's check mark, with the colours it brings itself.
        FingerprintGlyph { id: fingerprint; mode: "done" }
        // A critical notification as the notch shows it.
        NotchDisplayContent { id: criticalNote; content: ({ kind: "notification", icon: "x", critical: true, title: "Battery low" }) }
    }
    // The items under `item` that `pred` holds for.
    function find(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) find(kids[i], pred, out)
        return out
    }

    // A colour property or a "#rrggbb" string as "#rrggbb", without alpha.
    function hex(color) { return typeof color === "string" ? color : String(Qt.rgba(color.r, color.g, color.b, 1)) }
    function contrast(first, second) { return C.contrast(hex(first), hex(second)) }
    // Only what differs is written: every write rebuilds the settings.
    function put(path, value) { if (SettingsService.value(path) !== value) SettingsService.set(path, value) }
    function look(theme, panelColor, accent) {
        put("appearance.theme", theme)
        put("appearance.panelColor", panelColor)
        put("appearance.accent", accent)
    }
    // Where a good state is drawn, it reads: as a word on a card, as a glyph
    // on every step of the panel, and on the black notch.
    function reads(label) {
        T.ok(contrast(Colors.success, Colors.contrastBase) >= 4.5, label + ": a word on a card " + hex(Colors.success))
        for (const base of [Colors.panelBase, Colors.cardBase, Colors.innerBase])
            T.ok(contrast(Colors.success, base) >= 3, label + ": a glyph on " + hex(base) + " " + contrast(Colors.success, base))
        T.ok(contrast(Colors.successOnDark, root.black) >= 3, label + ": a glyph on the notch " + hex(Colors.successOnDark))
    }

    Timer {
        id: ready
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            if (!SettingsService.loaded && ++root.waits < 250) return
            stop()
            root.run()
        }
    }

    function run() {
        // ---- the green, everywhere ---------------------------------------
        for (const theme of ["dark", "light"])
            for (const panel of ["auto", "#000000", "#ffffff"])
                for (const accent of root.accents) {
                    look(theme, panel, accent)
                    reads(theme + " " + panel + " " + accent)
                }

        // ---- what a widget wears ------------------------------------------
        for (const theme of ["dark", "light"]) {
            look(theme, "auto", "#50e2cb")
            const label = theme
            T.ok(Qt.colorEqual(panelWidget.successInk, Colors.success), label + ": a panel widget's good state")
            T.ok(Qt.colorEqual(panelWidget.successFill, Colors.success), label + ": and its level")
            T.ok(Qt.colorEqual(panelWidget.levelFill, Colors.accentFill), label + ": the plain level, the accent as a fill")
            T.ok(Qt.colorEqual(panelWidget.dangerInk, Colors.danger), label + ": danger as before")
            T.ok(Qt.colorEqual(notchWidget.successInk, Colors.successOnDark), label + ": on the notch, the on-dark good state")
            T.ok(Qt.colorEqual(notchWidget.successFill, Colors.successOnDark), label + ": and its level")
            T.ok(Qt.colorEqual(notchWidget.levelFill, Colors.notchAccent), label + ": the plain level, the notch's accent")
            T.ok(Qt.colorEqual(notchWidget.dangerInk, Colors.dangerOnDark) && Qt.colorEqual(notchWidget.warningInk, Colors.warningOnDark),
                 label + ": the on-dark red and amber as before")
            T.ok(Qt.colorEqual(fingerprint.activeColor, Colors.success), label + ": a finished enrollment's check mark")
            T.ok(Qt.colorEqual(fingerprint.errorColor, Colors.danger), label + ": a failed one stays red")

            // With the notch's glyphs in the accent, a charging battery is
            // still the green, and its bar the green too.
            notchBattery.charging = true
            panelBattery.charging = true
            T.eq(Qt.colorEqual(notchBattery.iconColor, notchBattery.glyphInk), false, label + ": a charging glyph is not the accent glyph ink")
            T.ok(Qt.colorEqual(notchBattery.iconColor, Colors.successOnDark), label + ": charging on the notch")
            T.ok(Qt.colorEqual(panelBattery.iconColor, Colors.success), label + ": charging on a panel")
            T.ok(Qt.colorEqual(notchBattery.meterColor, Colors.successOnDark) && Qt.colorEqual(panelBattery.meterColor, Colors.success),
                 label + ": the level on the charger")
            notchBattery.charging = false
            panelBattery.charging = false

            // Low is red, over the accent glyph ink.
            notchBattery.low = true
            panelBattery.low = true
            T.ok(Qt.colorEqual(notchBattery.iconColor, Colors.dangerOnDark), label + ": a low battery on the notch stays red")
            T.ok(Qt.colorEqual(panelBattery.iconColor, Colors.danger), label + ": and on a panel")
            T.ok(Qt.colorEqual(notchBattery.meterColor, Colors.dangerOnDark), label + ": its level too")
            notchBattery.low = false
            panelBattery.low = false
        }

        // The Nothing look's green reads wherever Default's does; red stays
        // for what is bad.
        put("appearance.look", "nothing")
        for (const theme of ["dark", "light"])
            for (const panel of ["auto", "#000000", "#ffffff"]) {
                look(theme, panel, "#4f8ff7")
                reads("nothing " + theme + " " + panel)
                T.ok(hex(Colors.success) !== hex(Colors.danger), "nothing " + theme + " " + panel + ": good is not red")
                // Its warning is its red (round 23, #58), and reads where the red does.
                T.eq([hex(Colors.warning), hex(Colors.warningOnDark)], [hex(Colors.danger), hex(Colors.dangerOnDark)],
                     "nothing " + theme + " " + panel + ": a warning in the look's red")
                T.ok(contrast(Colors.warning, Colors.contrastBase) >= 4.5 && contrast(Colors.warningOnDark, root.black) >= 3,
                     "nothing " + theme + " " + panel + ": as a word on a card and a glyph on the notch")
                // A critical notification in the notch: the glyph in the red,
                // its title (small text) lifted to 4.5:1 on the black.
                const glyph = find(criticalNote, item => item instanceof ShellIcon, [])[0]
                const title = find(criticalNote, item => item.text === "Battery low", [])[0]
                T.ok(glyph && Qt.colorEqual(glyph.color, Colors.warningOnDark) && title && contrast(title.color, root.black) >= 4.5,
                     "nothing " + theme + " " + panel + ": a critical title in the notch reads, its glyph stays red")
            }
        put("appearance.look", "default")

        look("dark", "auto", "#4f8ff7")
        T.finish("StatusColorsTest")
    }
}
