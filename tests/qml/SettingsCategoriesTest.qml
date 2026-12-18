import Quickshell
import QtQuick
import QtTest
import qs.theme
import qs.services
import "Harness.js" as T
import "../../shell/settings"

// Settings' categories: the real window, offscreen. A category stacks its
// pages, the first built at once and each other only once it scrolls near the
// view (else SettingsPerfTest's per-page budget is paid for a whole category
// in one frame). Page ids stay what `settings open` and the deep links name:
// one opens its category scrolled to the page (and section), a category's id
// opens it at the top. The window is at its smallest height, so a category's
// first page is taller than two views and the lazy building can be seen.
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
    TestEvent { id: events }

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
    // The block (or section) stands at the top of the view, or, too near the
    // end to get there, in sight under a heading above it (SettingsPanel.headingAbove).
    function atTop(item) {
        const view = flick()
        const top = item.mapToItem(view.contentItem, 0, 0).y
        const end = Math.max(0, view.contentHeight - view.height)
        if (Math.abs(view.contentY - Math.min(end, top)) <= Metrics.spaceLg + 1) return true
        return top > end && view.contentY <= end && top < view.contentY + view.height
    }
    // Where each drawn heading starts in the view: a titled block's title, a
    // section's own (spaceLg above it). A section named as its page draws none.
    function headingTops() {
        const view = flick()
        const tops = []
        const walk = item => {
            if (!item || item.visible === false) return
            if (item.keywords !== undefined && item.shownTitle !== undefined) {
                if (item.shownTitle.length) tops.push(item.mapToItem(view.contentItem, 0, 0).y - Metrics.spaceLg)
                return
            }
            for (const child of item.children) walk(child)
        }
        for (const item of blocks()) {
            if (item.titled) tops.push(item.mapToItem(view.contentItem, 0, 0).y)
            walk(item.page)
        }
        return tops
    }
    // The sidebar's search field.
    function searchField() {
        const walk = item => {
            if (item.placeholder === "Search" && item.inputActiveFocus !== undefined) return item
            for (const child of item.children) {
                const found = walk(child)
                if (found) return found
            }
            return null
        }
        return walk(panel.contentItem)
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
            // Under the runner's ~15 s, so its own message names the stage.
            if (root.waits > 40) {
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
            T.eq(panel.footer, null, "Displays' footer stays with the Displays category")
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
            T.ok(section !== null && section.built && atTop(section), "and the section, inside a page placed in it, built and scrolled to")
            panel.goBack()
            return true
        }
        if (at === 7) {
            T.eq(panel.category, "connections", "back walks the categories' history")
            panel.goForward()
            T.eq(panel.category, "apps", "and forward again")
            // Typed into the sidebar's field: the category follows after its pause.
            searchField().text = "nearby"
            T.eq(panel.category, "apps", "not at once while typing")
            return true
        }
        if (at === 8) {
            // Chosen after the field's pause, then scrolled once the page lays out.
            if (panel.category !== "connections" || panel.askedPage.length || panel.askedWords.length) return false
            T.eq(panel.rows.map(row => row.id), ["connections"], "the search lists the categories with a matching page")
            T.eq(panel.category, "connections", "the first becomes the category")
            T.ok(block("bluetooth").page !== null && atTop(findSection(block("bluetooth").page, "Nearby devices")),
                 "scrolled to the matching section of its first matching page, built for it")
            // Too near the end to reach the top, it does not stop with a heading cut under the
            // page title: the view starts at a heading drawn above it. Without NetworkManager
            // and BlueZ (the runner keeps the system bus away) both pages are short, so
            // "Nearby devices" is always late here.
            const nearbyTop = findSection(block("bluetooth").page, "Nearby devices").mapToItem(flick().contentItem, 0, 0).y
            const end = Math.max(0, flick().contentHeight - flick().height)
            T.ok(nearbyTop > end + 1, "Nearby devices is too near the end to reach the top")
            T.ok(flick().contentY < nearbyTop && headingTops().some(y => Math.abs(y - flick().contentY) <= 1),
                 "a late section stops at a heading drawn above it, not part-way into one: " + flick().contentY
                 + " among " + JSON.stringify(headingTops()))
            // A heading that only repeats the one above it is left out (Bluetooth / Bluetooth).
            T.eq([block("bluetooth").titled, findSection(block("bluetooth").page, "Bluetooth").shownTitle,
                  findSection(block("bluetooth").page, "Nearby devices").shownTitle], [true, "", "Nearby devices"],
                 "a section named as its page shows no name of its own")
            panel.search = ""
            panel.selectFirstMatch()
            T.eq(panel.category, "connections", "an emptied search keeps the category")
            panel.stepCategory(1, false)
            T.eq(panel.category, "displays", "Down walks to the next category")
            panel.stepCategory(-1, false)
            T.eq(panel.category, "connections", "and Up back")
            PanelService.open("settings", { page: "nowhere" })
            return true
        }
        if (at === 9) {
            T.eq(panel.category, "connections", "an unknown page leaves the category as it was")
            T.ok(blocks().length > 0 && blocks().every(item => item.pageId === "network" || item.pageId === "bluetooth"), "and its pages")
            // With nothing focused (as Settings opens) the keys reach the window itself:
            // Down walks the categories, Alt+Left goes back.
            events.keyClick(Qt.Key_Down, Qt.NoModifier, -1)
            T.eq(panel.category, "displays", "Down walks the categories with nothing focused")
            events.keyClick(Qt.Key_Left, Qt.AltModifier, -1)
            T.eq(panel.category, "connections", "and Alt+Left goes back")
            panel.pageKept = false
            return true
        }
        if (at === 10) {
            T.eq(loaded(), [], "let go, no page of the category stays built")
            panel.pageKept = true
            return true
        }
        T.eq(loaded()[0], "network", "kept again, the first page is built again")
        // A size kept from a larger monitor is no larger than the screen it opens on.
        const screen = panel.fitScreen
        SettingsService.setAll({ "desktop.settingsWidth": 100000, "desktop.settingsHeight": 100000 })
        T.ok(screen !== null && panel.implicitWidth === screen.width - Metrics.windowGap * 2
             && panel.implicitHeight === screen.height - Metrics.windowGap * 2,
             "a stored size larger than the screen is fitted to it (" + panel.implicitWidth + "x" + panel.implicitHeight + ")")
        PanelService.close("settings")
        ticker.running = false
        T.finish("SettingsCategoriesTest")
        return false
    }
}
