import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../services/appearance/LookTemplateLogic.js" as LookTemplate
import "../../shell/settings/pages"

// Settings > Theme in the runner's sandbox: one card per look with a sketch
// in that look's own colours, a card chooses its look, and while a look sets
// its own accent the swatches are the plain choices (no white extra one) and
// choose nothing. The sketches never switch the shell's look themselves.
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
    function cards() { return walk(loader.item, item => item.hasOwnProperty("lookId"), []) }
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
            SettingsService.set("appearance.look", "default")
            SettingsService.set("appearance.accent", "#8b6cf6")
            loader.active = true
            Qt.callLater(root.check)
        }
    }

    function check() {
        T.ok(loader.item !== null, "the page loads")
        const looks = cards()
        T.eq(looks.map(card => card.lookId), Colors.looks, "a card for every look, in order")
        T.eq(looks.map(card => card.chosen), [true, false], "the profile's look is the chosen card")
        const nothing = looks[1].look
        T.eq([String(nothing.panel), String(nothing.accent)], Colors.dark ? ["#000000", "#ffffff"] : ["#f5f5f5", "#111111"],
             "the Nothing card draws in Nothing's own colours")
        T.eq(String(looks[0].look.accent), "#8b6cf6", "the Default card in the chosen accent")
        T.eq(Colors.look, "default", "drawing a card switches nothing")
        // Round 23: the Nothing card's clock asks for the dot font, which
        // only the look in use loaded (it drew Inter at wght 900); and the
        // sketch's switch knows whether the accent is the ink.
        T.ok(Typography.dotDemand > 0 && Typography.dotLoader.active, "under Default the Nothing card loads the dot font")
        T.eq([looks[0].look.accentInk, looks[1].look.accentInk], [false, true], "the cards know which accent is the ink")
        T.ok(swatches().length === Colors.accentSwatches.length + 1 && swatches().every(swatch => swatch.enabledState), "the swatches and the Ink one choose")

        looks[1].choose()
        T.eq(SettingsService.look, "nothing", "a card chooses its look")
        Qt.callLater(root.underNothing)
    }

    function underNothing() {
        // Round 20: the card wrote its template; every value stays free.
        T.eq([Colors.accentInk, Typography.digitStyle, Typography.captionMono, SettingsService.value("appearance.shellRadius")],
             [true, "dots", true, 25], "the Nothing card sets the Ink accent, dots, mono small caps and rounder corners")
        const shown = swatches()
        T.ok(shown.every(swatch => swatch.enabledState), "every swatch still chooses")
        shown[1].choose()
        T.eq([Colors.accentInk, SettingsService.accent], [false, Colors.accentSwatches[0]], "a swatch under Nothing is the accent now")
        T.eq(cards().map(card => card.chosen), [false, true], "the Nothing card is the chosen one now")

        // Round 22: a folded section (Font) holds no rows until it is first
        // opened, then keeps them while folded again.
        const font = walk(loader.item, item => item.title === "Font" && item.lazyBody !== undefined, [])[0]
        const rows = () => walk(font, item => item.label !== undefined && item.labelFills !== undefined, []).length
        T.ok(font && font.lazyBody !== null && !font.expanded && font.collapsible, "Font is a lazy section, folded")
        T.eq(rows(), 0, "and holds no rows while never opened")
        font.expanded = true
        const opened = rows()
        T.ok(opened >= 4, "opened, it builds its rows (" + opened + ")")
        font.expanded = false
        T.eq(rows(), opened, "and keeps them folded again")
        T.ok(walk(loader.item, item => item.lookId === "default", [])[0] !== undefined
             && walk(walk(loader.item, item => item.lookId === "default", [])[0], item => item.shownText !== undefined && item.dots === true, []).length === 0,
             "the Default look card builds no dot matrix")

        SettingsService.setAll(LookTemplate.settingsFor("default"))
        loader.active = false
        Qt.callLater(root.closed)
    }

    function closed() {
        T.eq([Typography.dotDemand, Typography.dotLoader.active], [0, false], "the page gone, the dot font goes too")
        T.finish("ThemePageTest")
    }
}
