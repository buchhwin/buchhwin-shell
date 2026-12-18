import Quickshell
import QtQuick
import QtTest
import qs.theme
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../shell/settings/pages"

// Settings > Theme in the runner's sandbox: no look cards since the Nothing
// look went (16.12.), the accent's swatches and the Ink one choose, and the
// Font section is built only once it is opened. A Transparency drag cut off
// by the window going leaves no preview behind.
ShellRoot {
    id: root
    property int waits: 0
    TestEvent { id: events }

    FloatingWindow {
        id: win
        implicitWidth: 900
        implicitHeight: 1600
        visible: true
        Loader { id: loader; width: 860; active: false; sourceComponent: ThemePage {} }
    }

    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i], pred, out)
        return out
    }
    // The accent's swatches: Ink and the colours. The page holds Appearance
    // since round 20, whose panel colours are swatches too.
    function swatches() {
        return walk(loader.item, item => item.hasOwnProperty("fill") && item.hasOwnProperty("markColor") && item.hasOwnProperty("selected"), [])
            .filter(swatch => swatch.label === "Ink" || Colors.accentSwatches.indexOf(String(swatch.fill)) >= 0)
    }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            if (!SettingsService.loaded && root.waits < 100) return
            running = false
            SettingsService.set("appearance.accent", "#8b6cf6")
            loader.active = true
            Qt.callLater(root.check)
        }
    }

    function check() {
        T.ok(loader.item !== null, "the page loads")
        T.eq(walk(loader.item, item => item.hasOwnProperty("lookId") || item.title === "Look", []).length, 0, "no look to choose")
        T.ok(swatches().length === Colors.accentSwatches.length + 1 && swatches().every(swatch => swatch.activeFocusOnTab), "the swatches and the Ink one choose")
        const shown = swatches()
        shown.filter(swatch => swatch.label === "Ink")[0].choose()
        T.eq([Colors.accentInk, String(Colors.accent)], [true, String(Colors.text)], "the Ink swatch makes the ink the accent")
        shown.filter(swatch => swatch.label !== "Ink")[0].choose()
        T.eq([Colors.accentInk, SettingsService.accent], [false, Colors.accentSwatches[0]], "a colour swatch is the accent again")

        // Font is a lazy section; outside Settings' page blocks it is built at once.
        const font = walk(loader.item, item => item.title === "Font" && item.lazyBody !== undefined, [])[0]
        const rows = walk(font, item => item.label !== undefined && item.wide !== undefined, []).length
        T.ok(font && font.lazyBody !== null && font.built, "Font is a lazy section, built outside Settings")
        T.ok(rows >= 3, "with its rows (" + rows + ")")

        // A Transparency drag that ends without a release (Settings closed mid-drag)
        // leaves no unsaved preview on the panels.
        const opacity = walk(loader.item, item => item.liveValue !== undefined && item.from === PanelStyleService.minOpacity, [])[0]
        T.ok(opacity !== undefined, "the Transparency slider")
        if (opacity) {
            events.mousePress(opacity, opacity.width * 0.9, opacity.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
            events.mouseMove(opacity, opacity.width * 0.5, opacity.height / 2, -1, Qt.LeftButton, Qt.NoModifier)
            T.ok("default" in PanelStyleService.preview, "dragged, the panels preview it")
            win.visible = false
            cancelled.slider = opacity
        }
        cancelled.start()
    }
    Timer {
        id: cancelled
        property var slider: null
        interval: 100
        onTriggered: {
            if (slider) {
                T.eq("default" in PanelStyleService.preview, false, "the window gone mid-drag, the preview goes")
                win.visible = true
            }
            SettingsService.setAll({ "appearance.accentInk": false, "appearance.accent": "#4f8ff7" })
            loader.active = false
            Qt.callLater(root.closed)
        }
    }

    function closed() {
        T.finish("ThemePageTest")
    }
}
