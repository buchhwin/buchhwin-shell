import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../shell/lock"
import "../../shell/widgets"

// The places that show a reading, compiled and drawn: the lock's rolling
// clock, a widget's label, a battery figure and the workspaces on the notch.
ShellRoot {
    id: root

    FloatingWindow {
        implicitWidth: 900
        implicitHeight: 400
        visible: true
        Column {
            LockClock { id: lockClock; time: new Date(2026, 10, 18, 9, 5) }
            WidgetBase { id: level; label: "47%"; icon: "x" }
            DigitText { id: spaced; text: "18 : 52" }
            // The notch says it is the notch; the ink alone does not (the
            // notch's white can be the panels' ink too).
            WorkspaceWidget { id: barWorkspaces; textColor: Colors.notchText }
            WorkspaceWidget { id: notchWorkspaces; onDark: true }
        }
    }

    Timer {
        interval: 200
        running: true
        onTriggered: {
            T.ok(lockClock.implicitWidth > 0, "the lock clock rolls digits in the font and has a width")
            T.ok(level.implicitWidth > 0 && spaced.contentWidth > 0, "a label and a spaced clock are drawn")
            T.eq(Typography.besideCapsule(63.4), "63%", "a battery figure beside the capsule keeps its %")
            T.eq([barWorkspaces.onNotch, notchWorkspaces.onNotch], [false, true], "workspaces know the notch by onDark, not by the ink")
            T.ok(Qt.colorEqual(notchWorkspaces.levelFill, Colors.notchAccent) && Qt.colorEqual(barWorkspaces.levelFill, Colors.accentFill),
                 "the active one in the accent made for its surface")
            T.finish("DigitSitesTest")
        }
    }
}
