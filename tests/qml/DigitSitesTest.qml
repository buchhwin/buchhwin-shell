import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../shell/lock"
import "../../shell/widgets"
import "../../shell/notch"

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
            DigitText { id: notDrawable; text: "9:05 PM" }
            // Round 22: the large clocks' spaced colon, a label on the notch,
            // a system readout.
            DigitText { id: spaced; text: "18 : 52" }
            WidgetBase { id: onNotch; label: "40%"; digitLabel: true; icon: "x"; onDark: true }
            SystemStatWidget { id: stat; sampling: false }
            // The notch says it is the notch; the ink alone no longer does
            // (Nothing's dark theme has the notch's white as its text).
            WorkspaceWidget { id: barWorkspaces; textColor: Colors.notchText }
            WorkspaceWidget { id: notchWorkspaces; onDark: true }
            // Words handed to a DigitText stay the font: the matrix draws
            // digits and a few signs only, and the call sites count on it.
            DigitText { id: mutedWord; text: "Muted" }
            DigitText { id: acPower; text: "AC power" }
            DigitText { id: lightStep; text: "Off" }
            DigitText { id: namedSpace; text: "web" }
            DigitText { id: dash; text: "–" }
            DigitText { id: range; text: "H 21° L 12°" }
            DigitText { id: timer; text: "1:05:09" }
            // The notch's display: a level's value is its figure, a message
            // (published without a level) is words with their width cap.
            NotchDisplayContent { id: osdLevel; content: ({ kind: "osd", icon: "x", level: 0.4, value: "40%" }) }
            NotchDisplayContent { id: osdMuted; content: ({ kind: "osd", icon: "x", level: 0.4, muted: true, value: "Muted" }) }
            NotchDisplayContent { id: osdMessage; content: ({ kind: "osd", icon: "x", level: undefined, value: "All microphones muted" }) }
        }
    }

    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i], pred, out)
        return out
    }
    // DigitTexts (they carry `dots` and `matrixText`) that draw their matrix.
    function matrices(under) { return walk(under, item => item.hasOwnProperty("matrixText") && item.dots && item.visible, []) }
    function shownDigits(under) { return matrices(under) }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            // Up to 12 s: with the suite's tests side by side the settings
            // came later than 5 s, and a set before they are loaded is lost.
            if (!SettingsService.loaded && root.waits < 240) return
            running = false
            SettingsService.set("appearance.digits", "text")
            Qt.callLater(root.underDefault)
        }
    }

    function underDefault() {
        T.eq(matrices(lockClock).length, 0, "Default: the lock clock rolls digits in the font")
        T.ok(lockClock.implicitWidth > 0, "and has a width")
        T.eq(shownDigits(level).length, 0, "a numeric label is the font's text")
        T.eq(Typography.besideCapsule(63.4), "63%", "a battery figure beside the capsule keeps its % in the font")
        T.eq(matrices(spaced).length, 0, "and a spaced clock is the font's text")
        SettingsService.set("appearance.digits", "dots")
        // The lock clock's dot face comes from a Loader, and every matrix is
        // an item per dot: wait until all the ones checked below are there - a fixed 200 ms was
        // too short while the whole suite ran beside it (round 23).
        nothingTimer.start()
    }

    Timer {
        id: nothingTimer
        interval: 50
        repeat: true
        property int tries: 0
        onTriggered: {
            tries += 1
            // The layout's first read applies the active profile's settings;
            // side by side with other tests it can come after the set above
            // and put the digits back - ask again until they hold.
            if (Typography.digitStyle !== "dots") SettingsService.set("appearance.digits", "dots")
            if ((Typography.digitStyle !== "dots" || root.matrices(lockClock).length < 2 || root.shownDigits(level).length < 1 || root.shownDigits(onNotch).length < 1
                 || root.matrices(spaced).length < 1) && tries < 240) return
            stop()
            root.underNothing()
        }
    }

    function underNothing() {
        const lockDots = matrices(lockClock)
        // The glow and the clock itself: two faces, each one matrix.
        T.eq(lockDots.length, 2, "Nothing: the lock clock is a dot matrix (and its glow)")
        const lockFace = lockDots[0] || ({})
        T.eq(lockFace.text, "09:05", "hour and minute with the colon")
        T.eq(lockFace.heavy, true, "in heavier dots")
        T.ok(lockClock.implicitWidth > 0 && lockClock.implicitHeight >= (lockFace.pixelSize || 0) * 0.7, "it keeps a size the lock can place (at least the dots' capitals)")
        T.eq(shownDigits(level).length, 1, "a numeric label is drawn in dots")
        T.eq(shownDigits(plain).length, 0, "a label that is no number keeps the font")
        T.eq(notDrawable.dots, false, "what the matrix cannot draw stays text (a 12-hour PM)")
        T.eq(Typography.besideCapsule(63.4), "63", "beside the capsule the number alone (bar, notch, lock)")
        T.eq([mutedWord.dots, acPower.dots, lightStep.dots, namedSpace.dots, dash.dots], [false, false, false, false, false],
             "a word is the font: Muted, AC power, the keyboard light's step, a workspace's name, the unknown place's dash")
        T.eq([range.dots, timer.dots], [false, true], "letters keep a reading in the font (H/L); a timer is dots")
        T.eq([osdLevel.figure, osdMuted.figure, osdMessage.figure], [true, true, false],
             "the notch's figure is a level's value; a message is words")
        const mutedFigure = walk(osdMuted, item => item.hasOwnProperty("matrixText") && item.visible, [])
        T.eq(mutedFigure.length === 1 ? mutedFigure[0].dots : null, false, "and a muted level's word stays the font")
        T.eq(matrices(osdMessage).length, 0, "a message in the notch is never dots")
        const tight = matrices(spaced)
        T.eq(tight.length === 1 ? tight[0].matrixText : "", "18:52", "a spaced colon is drawn tight in dots")
        const notchDots = shownDigits(onNotch)
        T.eq(notchDots.length === 1 ? notchDots[0].bold : null, true, "a label on the notch is in bold dots")
        const barDots = shownDigits(level)
        T.eq(barDots.length === 1 ? barDots[0].bold : null, true, "and anywhere else: one weight for every label")
        T.ok(stat.digitLabel, "a system readout is a number")
        T.eq([barWorkspaces.onNotch, notchWorkspaces.onNotch], [false, true], "workspaces know the notch by onDark, not by the ink")
        T.ok(Qt.colorEqual(notchWorkspaces.levelFill, Colors.notchAccent) && Qt.colorEqual(barWorkspaces.levelFill, Colors.accentFill),
             "the active one in the accent made for its surface")
        SettingsService.set("appearance.digits", "text")
        T.finish("DigitSitesTest")
    }
}
