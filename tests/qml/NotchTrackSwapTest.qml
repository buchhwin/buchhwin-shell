import Quickshell
import QtQuick
import qs.theme
import "Harness.js" as T
import "../../shell/notch"

// A track that follows one on show changes in place (round 24): the display
// keeps drawing the one going while its words fade out, then the new one; a
// change of anything else (the play glyph, an artist that arrives) is drawn at
// once, and so is a display of another kind.
ShellRoot {
    id: root
    property int step: 0

    FloatingWindow {
        implicitWidth: 500
        implicitHeight: 100
        visible: true
        NotchDisplayContent {
            id: display
            content: ({ kind: "media", icon: "p", title: "One", subtitle: "A" })
        }
    }

    Timer {
        interval: 50
        running: true
        repeat: true
        onTriggered: {
            root.step++
            if (root.step === 1) {
                T.eq(display.shown.title, "One", "the first track is drawn as it comes")
                display.content = { kind: "media", icon: "q", title: "One", subtitle: "B" }
                T.eq([display.shown.icon, display.shown.subtitle], ["q", "B"], "the same track's glyph and artist change at once")
                display.content = { kind: "media", icon: "q", title: "Two", subtitle: "C" }
                if (Animations.motionEnabled)
                    T.eq(display.shown.title, "One", "the next track waits for the old words to fade out")
            } else if (root.step === 8) {
                T.eq([display.shown.title, display.shown.subtitle], ["Two", "C"], "then it is drawn in their place")
                display.content = { kind: "osd", icon: "v", level: 0.5, value: "50%" }
                T.eq(display.kind, "osd", "another kind is drawn at once")
                T.finish("NotchTrackSwapTest")
                running = false
            }
        }
    }
}
