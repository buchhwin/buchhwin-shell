import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../shell/settings/pages"

// Settings > Theme in the runner's sandbox: no look cards since the Nothing
// look went (16.12.), the accent's swatches and the Ink one choose, and the
// Font section is built only once it is opened.
ShellRoot {
    id: root
    property int waits: 0

    FloatingWindow {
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
        return walk(loader.item, item => item.hasOwnProperty("fill") && item.hasOwnProperty("enabledState") && item.hasOwnProperty("selected"), [])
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
        T.ok(swatches().length === Colors.accentSwatches.length + 1 && swatches().every(swatch => swatch.enabledState), "the swatches and the Ink one choose")
        const shown = swatches()
        shown.filter(swatch => swatch.label === "Ink")[0].choose()
        T.eq([Colors.accentInk, String(Colors.accent)], [true, String(Colors.text)], "the Ink swatch makes the ink the accent")
        shown.filter(swatch => swatch.label !== "Ink")[0].choose()
        T.eq([Colors.accentInk, SettingsService.accent], [false, Colors.accentSwatches[0]], "a colour swatch is the accent again")

        // Round 22: a folded section (Font) holds no rows until it is first
        // opened, then keeps them while folded again.
        const font = walk(loader.item, item => item.title === "Font" && item.lazyBody !== undefined, [])[0]
        const rows = () => walk(font, item => item.label !== undefined && item.labelFills !== undefined, []).length
        T.ok(font && font.lazyBody !== null && !font.expanded && font.collapsible, "Font is a lazy section, folded")
        T.eq(rows(), 0, "and holds no rows while never opened")
        font.expanded = true
        const opened = rows()
        T.ok(opened >= 3, "opened, it builds its rows (" + opened + ")")
        font.expanded = false
        T.eq(rows(), opened, "and keeps them folded again")

        SettingsService.setAll({ "appearance.accentInk": false, "appearance.accent": "#4f8ff7" })
        loader.active = false
        Qt.callLater(root.closed)
    }

    function closed() {
        T.finish("ThemePageTest")
    }
}
