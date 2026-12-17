import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../shell/settings/pages"

// What a Settings page costs to build: every item is built in the frame the
// page is chosen in, so the item count is the switch's cost, the same on
// every machine. Folded sections build when first opened (CardSection.lazyBody),
// so a page that starts folded holds none of their rows. A budget is the
// measured count plus about a fifth; a change that needs more says so here, on
// purpose. Times are not checked: offscreen they follow the machine's load.
ShellRoot {
    id: root
    property int waits: 0
    // Items per page, the budget (measured offscreen in the sandbox, after lazy
    // sections).
    readonly property var budgets: ({
        theme: 860, lockScreen: 310, input: 385, wallpaper: 1020,
        notifications: 325, power: 815, launcher: 480, dock: 830, desktop: 400
    })
    property var pages: Object.keys(budgets)
    property int at: 0

    Component { id: page_theme; ThemePage {} }
    Component { id: page_lockScreen; LockScreenPage {} }
    Component { id: page_input; InputPage {} }
    Component { id: page_wallpaper; WallpaperPage {} }
    Component { id: page_notifications; NotificationsPage {} }
    Component { id: page_power; PowerPage {} }
    Component { id: page_launcher; LauncherPage {} }
    Component { id: page_dock; DockPage {} }
    Component { id: page_desktop; DesktopPage {} }
    readonly property var components: ({ theme: page_theme, lockScreen: page_lockScreen, input: page_input, wallpaper: page_wallpaper, notifications: page_notifications, power: page_power, launcher: page_launcher, dock: page_dock, desktop: page_desktop })

    FloatingWindow {
        implicitWidth: 1000
        implicitHeight: 1400
        visible: true
        Loader {
            id: loader
            width: 960
            active: false
            onLoaded: Qt.callLater(root.measure)
        }
    }

    function count(item) {
        if (!item) return 0
        let total = 1
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) total += count(kids[i])
        return total
    }
    function foldedWithRows(item, out) {
        if (!item) return out
        if (item.hasOwnProperty("lazyBody") && item.lazyBody && !item.expanded && item.hasOwnProperty("contentCount")
                && item.contentCount > 0)
            out.push(item.title)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) foldedWithRows(kids[i], out)
        return out
    }

    function next() {
        if (at >= pages.length) {
            T.finish("SettingsPerfTest")
            return
        }
        const id = pages[at]
        loader.active = false
        loader.sourceComponent = components[id]
        loader.active = true
    }
    function measure() {
        const id = pages[at]
        const items = count(loader.item)
        T.ok(loader.item !== null, id + " builds")
        T.ok(items <= budgets[id], id + " builds " + items + " items, the budget is " + budgets[id])
        T.eq(foldedWithRows(loader.item, []), [], id + ": a folded lazy section holds no rows until opened")
        at += 1
        Qt.callLater(next)
    }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            if (!SettingsService.loaded && root.waits < 100) return
            running = false
            root.next()
        }
    }
}
