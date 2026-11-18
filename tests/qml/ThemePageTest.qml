import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "Harness.js" as T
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
    function swatches() {
        return walk(loader.item, item => item.hasOwnProperty("fill") && item.hasOwnProperty("enabledState") && item.hasOwnProperty("selected"), [])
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
        T.ok(swatches().length === Colors.accentSwatches.length && swatches().every(swatch => swatch.enabledState), "the swatches choose under Default")

        looks[1].choose()
        T.eq(SettingsService.look, "nothing", "a card chooses its look")
        Qt.callLater(root.underNothing)
    }

    function underNothing() {
        T.ok(Colors.accentFixed, "Nothing sets its own accent")
        const shown = swatches()
        T.eq(shown.map(swatch => String(swatch.fill)), Colors.accentChoices, "the plain choices, no swatch for the ink")
        T.ok(shown.every(swatch => !swatch.enabledState), "and none of them chooses")
        shown[0].choose()
        T.eq(SettingsService.accent, "#8b6cf6", "a click on a swatch changes nothing")
        T.eq(cards().map(card => card.chosen), [false, true], "the Nothing card is the chosen one now")

        SettingsService.set("appearance.look", "default")
        T.finish("ThemePageTest")
    }
}
