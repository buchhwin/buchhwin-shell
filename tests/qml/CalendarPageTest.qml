import Quickshell
import QtQuick
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../shell/settings/pages"

// Settings > Calendar in the runner's sandbox: the page loads, without a way
// to add a calendar from a link, and asks for the calendars only while its
// window shows.
ShellRoot {
    id: root
    property int waits: 0

    FloatingWindow {
        id: win
        implicitWidth: 900
        implicitHeight: 1400
        visible: true
        Loader { id: loader; width: 860; active: false; sourceComponent: CalendarPage {} }
    }

    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i], pred, out)
        return out
    }
    function button(text) {
        return walk(loader.item, item => item.hasOwnProperty("shownText") && item.text === text, [])[0] || null
    }
    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            if (!SettingsService.loaded && root.waits < 100) return
            running = false
            root.trackersBefore = CalendarService.trackers
            loader.active = true
            Qt.callLater(root.check)
        }
    }
    property int trackersBefore: 0

    function check() {
        T.ok(loader.item !== null, "the page loads")
        T.eq(button("Add calendar from a link …"), null, "with no calendars from a link")
        T.eq(CalendarService.trackers, root.trackersBefore + 1, "the page in view asks for the calendars")
        win.visible = false
        T.eq(CalendarService.trackers, root.trackersBefore, "its window gone, it lets them go")
        win.visible = true
        T.eq(CalendarService.trackers, root.trackersBefore + 1, "and asks again when it shows")
        T.finish("CalendarPageTest")
    }
}
