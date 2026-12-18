import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../shell/settings/pages"

// A settings page's scans run once per showing of Settings: PageActivity's
// `opened` fires on every return into view, `firstOpened` only at the first
// of each showing, and again after the window was hidden and shown (an
// `opened` handler reads which through openedOnce). The cursor themes are
// scanned only when a page asks (AppearanceService), not at the shell's start.
ShellRoot {
    id: root
    property int opens: 0
    property int firsts: 0
    property int waits: 0
    // openedOnce as each `opened` reads it: false at a showing's first (LauncherPage asks all then).
    property var onceSeen: []

    FloatingWindow {
        id: win
        implicitWidth: 400
        implicitHeight: 300
        visible: true
        PageActivity {
            id: activity
            onOpened: { root.opens += 1; root.onceSeen.push(openedOnce) }
            onFirstOpened: root.firsts += 1
        }
    }

    Timer {
        interval: 50
        running: true
        repeat: true
        onTriggered: {
            root.waits += 1
            if (!SettingsService.loaded && root.waits < 100) return
            stop()
            T.eq([root.opens, root.firsts], [1, 1], "shown, the page opens once and first-opens once")
            activity.wanted = false
            activity.wanted = true
            activity.wanted = false
            activity.wanted = true
            T.eq([root.opens, root.firsts], [3, 1], "back into view twice: opened again, no first open")
            win.visible = false
            win.visible = true
            T.eq([root.opens, root.firsts], [4, 2], "a new showing of the window first-opens again")
            T.eq(root.onceSeen, [false, true, true, false], "an `opened` handler tells a showing's first from a return")
            T.eq(AppearanceService.cursorsScanned, false, "the cursor themes are not scanned at start")
            AppearanceService.loadCursors()
            root.waits = 0
            scanned.start()
        }
    }
    Timer {
        id: scanned
        interval: 50
        repeat: true
        onTriggered: {
            root.waits += 1
            if (!AppearanceService.cursorsScanned && root.waits < 100) return
            stop()
            T.eq(AppearanceService.cursorsScanned, true, "they are once a page asks")
            T.finish("PageActivityTest")
        }
    }
}
