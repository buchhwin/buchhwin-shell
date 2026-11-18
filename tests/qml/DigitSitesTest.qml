import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../shell/lock"
import "../../shell/widgets"

// The numbers that follow the look's digits, compiled and drawn in both
// looks: the lock's clock (rolling digits, or a dot matrix with heavier dots)
// and a widget's numeric label (WidgetBase.digitLabel). A Loader makes the
// lock clock's face, and a face only one look shows is a face no other test
// would ever compile.
ShellRoot {
    id: root
    property int waits: 0

    FloatingWindow {
        implicitWidth: 900
        implicitHeight: 400
        visible: true
        Column {
            LockClock { id: lockClock; time: new Date(2026, 10, 18, 9, 5) }
            WidgetBase { id: level; label: "47%"; digitLabel: true; icon: "x" }
            WidgetBase { id: plain; label: "47%"; icon: "x" }
            DigitText { id: notDrawable; text: "AC power" }
        }
    }

    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i], pred, out)
        return out
    }
    function matrices(under) { return walk(under, item => item.hasOwnProperty("gapRatio") && item.hasOwnProperty("m") && item.visible, []) }
    function shownDigits(under) { return walk(under, item => item.hasOwnProperty("dots") && item.hasOwnProperty("gapRatio") && item.visible, []) }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            if (!SettingsService.loaded && root.waits < 100) return
            running = false
            SettingsService.set("appearance.look", "default")
            Qt.callLater(root.underDefault)
        }
    }

    function underDefault() {
        T.eq(matrices(lockClock).length, 0, "Default: the lock clock rolls digits in the font")
        T.ok(lockClock.implicitWidth > 0, "and has a width")
        T.eq(shownDigits(level).length, 0, "a numeric label is the font's text")
        SettingsService.set("appearance.look", "nothing")
        Qt.callLater(root.underNothing)
    }

    function underNothing() {
        const lockDots = matrices(lockClock)
        // The glow and the clock itself: two faces, each one matrix.
        T.eq(lockDots.length, 2, "Nothing: the lock clock is a dot matrix (and its glow)")
        T.eq(lockDots[0].text, "09:05", "hour and minute with the colon")
        T.eq(lockDots[0].gapRatio, Typography.dotGapHeavy, "in heavier dots")
        T.ok(lockClock.implicitWidth > 0 && lockClock.implicitHeight >= lockDots[0].size, "it keeps a size the lock can place")
        T.eq(shownDigits(level).length, 1, "a numeric label is drawn in dots")
        T.eq(shownDigits(plain).length, 0, "a label that is no number keeps the font")
        T.eq(notDrawable.dots, false, "what the matrix cannot draw stays text")
        SettingsService.set("appearance.look", "default")
        T.finish("DigitSitesTest")
    }
}
