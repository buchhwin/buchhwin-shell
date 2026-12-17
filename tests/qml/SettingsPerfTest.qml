import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../shell/settings/pages"

// What a Settings page costs to build (round 22, the user: Settings still
// lagged). Every item a page makes is built in the frame the page is chosen
// in, so the item count is the page switch's cost - and unlike a time it is
// the same on every machine. Lazy sections build when they come near
// Settings' view (SettingsSection.lazyBody): inside a page block, before
// that, they must hold none of their rows. A budget is the count measured at round 22 plus about a fifth; a
// change that needs more says so here, on purpose. Times are not checked:
// offscreen they follow the machine's load.
ShellRoot {
    id: root
    property int waits: 0
    // Items per page, the budget; measured at round 22 (offscreen sandbox,
    // after lazy sections): theme 842, bar 1234, lockScreen 256, input 336,
    // wallpaper 925, notifications 277, power 690, launcher 400, dock 752,
    // desktop 364. Before lazy sections theme was 1572 and bar 1563. Round
    // 23 thinned the rows (the same sandbox): theme 672, input 319,
    // wallpaper 848, notifications 270, power 677, dock 690, desktop 332 -
    // their budgets came down with them.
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
        // Stands in for Settings' page block, so lazy sections wait to be built.
        Item {
            readonly property bool settingsPageBlock: true
            readonly property bool seen: false
            width: 960
            Loader {
                id: loader
                width: 960
                active: false
                onLoaded: Qt.callLater(root.measure)
            }
        }
    }

    function count(item) {
        if (!item) return 0
        let total = 1
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) total += count(kids[i])
        return total
    }
    function rowsIn(item) {
        if (!item) return 0
        let total = item.hasOwnProperty("wide") && item.hasOwnProperty("description") ? 1 : 0
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) total += rowsIn(kids[i])
        return total
    }
    function unbuiltWithRows(item, out) {
        if (!item) return out
        if (item.hasOwnProperty("lazyBody") && item.lazyBody && item.built === false && rowsIn(item) > 0)
            out.push(item.title)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) unbuiltWithRows(kids[i], out)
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
        T.eq(unbuiltWithRows(loader.item, []), [], id + ": a lazy section holds no rows until built")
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
