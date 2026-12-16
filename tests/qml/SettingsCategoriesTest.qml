import Quickshell
import QtQuick
import qs.theme
import qs.services
import "Harness.js" as T
import "../../shell/settings"

// Settings' categories (round 27): the real window, offscreen. A category
// stacks its pages, the first built at once and each other one only once it
// scrolls near the view - the budget SettingsPerfTest holds per page would
// otherwise be paid for a whole category in one frame. Page ids stay what
// `settings open` and the deep links name: one opens its category scrolled
// to the page (and to a section), a category's id opens it at the top.
// The window is opened at its smallest height, so the first page of a
// category is taller than two views and the lazy building can be seen.
ShellRoot {
    id: root
    property int waits: 0
    property int stage: 0

    LazyLoader {
        id: loader
        active: false
        SettingsPanel {}
    }
    readonly property var panel: loader.item

    function blocks() {
        const list = []
        const walk = item => {
            if (item.settingsPageBlock === true) { list.push(item); return }
            for (const child of item.children) walk(child)
        }
        if (panel) walk(panel.contentItem)
        return list
    }
    function block(id) { return blocks().find(item => item.pageId === id) || null }
    function loaded() { return blocks().filter(item => item.page !== null).map(item => item.pageId) }
    // The pages' Flickable: the scrolling item that holds the blocks.
    function flick() {
        let item = blocks().length ? blocks()[0].parent : null
        while (item && (item.contentY === undefined || item.contentItem === undefined)) item = item.parent
        return item
    }
    // The block (or section) stands at the top of the view, or the view is
    // at its end with it in sight - a page too short to reach the top.
    function atTop(item) {
        const view = flick()
        const top = item.mapToItem(view.contentItem, 0, 0).y
        const end = Math.max(0, view.contentHeight - view.height)
        return Math.abs(view.contentY - Math.min(end, top)) <= Metrics.spaceLg + 1
    }
    function expandedSection(item, title) {
        if (!item) return false
        if (item.title === title && item.keywords !== undefined) return item.expanded === true
        for (const child of item.children) if (expandedSection(child, title)) return true
        return false
    }
    function findSection(item, title) {
        if (!item) return null
        if (item.title === title && item.keywords !== undefined) return item
        for (const child of item.children) {
            const found = findSection(child, title)
            if (found) return found
        }
        return null
    }

    Timer {
        id: ticker
        interval: 300
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            if (root.waits > 80) {
                T.ok(false, "the test ran out of time at stage " + root.stage)
                T.finish("SettingsCategoriesTest")
                running = false
                return
            }
            if (root.run(root.stage)) root.stage += 1
        }
    }

    // One step a tick; false waits for the next tick.
    function run(at) {
        if (at === 0) {
            if (!SettingsService.loaded) return false
            SettingsService.setAll({ "desktop.settingsWidth": Metrics.settingsMinWidth, "desktop.settingsHeight": Metrics.settingsMinHeight })
            loader.active = true
            PanelService.open("settings", {})
            return true
        }
        if (at === 1) {
            T.eq(panel.category, "appearance", "Settings opens on the first category")
            T.eq(blocks().map(item => item.pageId), ["theme", "wallpaper"], "its pages, one block each, in order")
            T.ok(flick().height > 0 && block("theme").page !== null && block("theme").page.height > flick().height * 2,
                 "the window is small enough that Theme is taller than two views")
            T.eq(loaded(), ["theme"], "only the first page is built; Wallpaper, far below the view, is not")
            T.eq(panel.footer, null, "no page here has a footer")
            flick().contentY = block("wallpaper").y - flick().height * 1.5
            return true
        }
        if (at === 2) {
            T.eq(loaded(), ["theme", "wallpaper"], "scrolled within a view's height of it, Wallpaper is built")
            T.ok(!block("wallpaper").seen, "but not seen yet: its page starts nothing (PageActivity)")
            flick().contentY = block("wallpaper").y
            return true
        }
        if (at === 3) {
            T.ok(block("wallpaper").seen, "in view, it is seen")
            PanelService.open("settings", { page: "input" })
            return true
        }
        if (at === 4) {
            T.eq(panel.category, "devices", "a page id opens its category")
            T.ok(block("input").page !== null && atTop(block("input")), "built at once and scrolled to, wherever it stands")
            T.ok(panel.footer !== null, "Displays' footer stands under the Devices category")
            T.ok(!block("audio").seen, "Audio above it, loaded or not, is not seen")
            PanelService.open("settings", { page: "connections" })
            return true
        }
        if (at === 5) {
            T.eq([panel.category, flick().contentY], ["connections", 0], "a category's id opens it at its top")
            T.eq(loaded()[0], "network", "with its first page built")
            T.eq(panel.footer, null, "and the footer gone with Displays")
            PanelService.open("settings", { page: "installed", section: "Default apps" })
            return true
        }
        if (at === 6) {
            if (panel.askedSection.length) return false
            T.eq(panel.category, "apps", "a page with a section opens the page's category")
            const section = findSection(block("installed").page, "Default apps")
            T.ok(section !== null && section.expanded && atTop(section), "and the section, inside a page placed in it, opened and scrolled to")
            panel.goBack()
            return true
        }
        if (at === 7) {
            T.eq(panel.category, "connections", "back walks the categories' history")
            panel.goForward()
            T.eq(panel.category, "apps", "and forward again")
            panel.search = "nearby"
            panel.selectFirstMatch()
            return true
        }
        if (at === 8) {
            T.eq(panel.rows.map(row => row.id), ["connections"], "the search lists the categories with a matching page")
            T.eq(panel.category, "connections", "the first becomes the category")
            T.ok(block("bluetooth").page !== null && atTop(block("bluetooth")), "scrolled to its first matching page, built for it")
            panel.search = ""
            panel.stepCategory(1, false)
            T.eq(panel.category, "devices", "Down walks to the next category")
            panel.stepCategory(-1, false)
            T.eq(panel.category, "connections", "and Up back")
            PanelService.open("settings", { page: "nowhere" })
            return true
        }
        if (at === 9) {
            T.eq(panel.category, "connections", "an unknown page leaves the category as it was")
            T.ok(blocks().length > 0 && blocks().every(item => item.pageId === "network" || item.pageId === "bluetooth"), "and its pages")
            panel.pageKept = false
            return true
        }
        if (at === 10) {
            T.eq(loaded(), [], "let go, no page of the category stays built")
            panel.pageKept = true
            return true
        }
        T.eq(loaded()[0], "network", "kept again, the first page is built again")
        PanelService.close("settings")
        ticker.running = false
        T.finish("SettingsCategoriesTest")
        return false
    }
}
