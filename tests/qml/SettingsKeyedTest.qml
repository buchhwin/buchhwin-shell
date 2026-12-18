import Quickshell
import QtQuick
import QtTest
import qs.services
import "Harness.js" as T
import "../../shell/settings/pages"
import "../../services/display/DisplayLogic.js" as D

// Settings pages whose lists come anew from a service keep their rows - and
// the row the keyboard is on - when the list changes: a Repeater over the
// list itself built every row again, and the focus went with the row.
// Loaded for real, offscreen, one after the other: Displays (a key step on
// Scale; a click on a tile moves nothing, a drag does), Default apps (a new
// list after a read), Desktop (its Notch
// section's Panels open row stores where panels open and shows it).
ShellRoot {
    id: root
    readonly property var sample: [
        { name: "eDP-1", description: "", make: "Sample", model: "Panel", width: 1920, height: 1200, refreshRate: 60, x: 0, y: 0, scale: 1,
          transform: 0, vrr: false, disabled: false, focused: true, availableModes: ["1920x1200@60.00Hz", "1920x1080@60.00Hz"] },
        { name: "DP-1", description: "", make: "Sample", model: "27", width: 2560, height: 1440, refreshRate: 60, x: 1920, y: 0, scale: 1,
          transform: 0, vrr: false, disabled: false, focused: false, availableModes: ["2560x1440@60.00Hz"] }
    ]
    function category(id, label, current, source) {
        return { id: id, label: label, current: current, source: source, session: source === "session",
                 candidates: [{ id: "a.desktop", name: "App A" }, { id: "b.desktop", name: "App B" }] }
    }

    FloatingWindow {
        id: win
        implicitWidth: 900
        implicitHeight: 1600
        visible: true
        Component { id: displaysPage; DisplaysPage {} }
        Component { id: defaultAppsPage; DefaultAppsPage {} }
        Component { id: desktopPage; DesktopPage {} }
        Loader { id: loader; width: 860; active: false }
    }

    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i], pred, out)
        return out
    }
    function find(pred) { return walk(loader.item, pred, [])[0] || null }
    function load(component) {
        loader.active = false
        loader.sourceComponent = component
        loader.active = true
        // Lazy sections built, as Settings builds them near its view.
        walk(loader.item, item => { if (item.lazyBody) item.built = true; return false }, [])
    }

    // Displays: Right on the chosen monitor's Scale control changes the
    // draft and leaves the section, the control and its focus where they are.
    function displaysSection() {
        return find(item => typeof item.title === "string" && item.title.indexOf("Display 1") === 0 && item.visible)
    }
    function scaleControl(section) {
        return walk(section, item => Array.isArray(item.options) && item.options.length && typeof item.step === "function"
                    && String(item.options[0].label).indexOf("%") > 0, [])[0] || null
    }
    Timer {
        interval: 100; running: true
        onTriggered: {
            const parsed = D.parseMonitors(JSON.stringify(root.sample))
            DisplayService.monitors = parsed
            DisplayService.draft = parsed.slice()
            root.load(displaysPage)
            displaysStep.start()
        }
    }
    Timer {
        id: displaysStep; interval: 200
        onTriggered: {
            const section = root.displaysSection()
            const scale = root.scaleControl(section)
            T.ok(section !== null && scale !== null, "the chosen display's section and its Scale control")
            if (!scale) { root.done(); return }
            const held = item => root.walk(item, inner => inner.activeFocus === true, []).length > 0
            scale.focusInput()
            T.ok(held(scale), "the keyboard is on Scale")
            scale.step(1)
            T.eq(DisplayService.draft.find(monitor => monitor.name === "eDP-1").scale, 1.25, "Right took the next scale into the draft")
            T.ok(root.displaysSection() === section, "the section is the same one")
            T.ok(root.scaleControl(section) === scale && held(scale), "and Scale still has the keyboard")
            scale.step(1)
            T.eq(DisplayService.draft.find(monitor => monitor.name === "eDP-1").scale, 1.5, "so the next press goes on from there")
            DisplayService.draft = DisplayService.monitors.slice()
            // A display set a little below its neighbour's top edge, within the snap.
            const offset = root.sample.map(monitor => Object.assign({}, monitor, monitor.name === "DP-1" ? { y: 40 } : {}))
            const parsedOffset = D.parseMonitors(JSON.stringify(offset))
            DisplayService.monitors = parsedOffset
            DisplayService.draft = parsedOffset.slice()
            tileStep.start()
        }
    }
    // A click on a display's tile chooses it and moves nothing; a drag moves it.
    TestEvent { id: events }
    function tile(name) {
        return walk(loader.item, item => typeof item.nudge === "function" && item.modelData && item.modelData.name === name, [])[0] || null
    }
    Timer {
        id: tileStep; interval: 200
        onTriggered: {
            const tile = root.tile("DP-1")
            T.ok(tile !== null && tile.width > 0, "the second display's tile")
            if (tile) events.mouseClick(tile, tile.width / 2, tile.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
            T.eq(DisplayService.draft.find(monitor => monitor.name === "DP-1").y, 40, "a click on a tile leaves it where it is")
            T.eq(DisplayService.dirty, false, "and the draft unchanged")
            if (tile) {
                events.mousePress(tile, tile.width / 2, tile.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
                for (let step = 1; step <= 8; ++step)
                    events.mouseMove(tile, tile.width / 2, tile.height / 2 + step * 8, -1, Qt.LeftButton, Qt.NoModifier)
                events.mouseRelease(tile, tile.width / 2, tile.height / 2 + 64, Qt.LeftButton, Qt.NoModifier, -1)
            }
            T.ok(DisplayService.draft.find(monitor => monitor.name === "DP-1").y > 40, "a drag down moves it")
            DisplayService.draft = DisplayService.monitors.slice()
            root.load(defaultAppsPage)
            defaultAppsWait.start()
        }
    }

    // Default apps: the page reads its own list as it opens; once that is in,
    // a list of new objects with one row changed keeps every row.
    property int waits: 0
    Timer {
        id: defaultAppsWait; interval: 50; repeat: true
        onTriggered: {
            root.waits += 1
            if (DefaultAppsService.loading && root.waits < 100) return
            stop()
            DefaultAppsService.categories = [root.category("browser", "Web browser", "a.desktop", "system"),
                                              root.category("files", "File manager", "a.desktop", "system")]
            const rows = root.walk(loader.item, item => item.category !== undefined && item.modelData !== undefined, [])
            T.eq(rows.map(row => row.modelData), ["browser", "files"], "a row per category, keyed by its id")
            const select = rows.length ? root.walk(rows[1], item => item.objectName !== "shellTextField" && item.options !== undefined
                                                   && item.placeholder !== undefined, [])[0] : null
            if (select) select.focusInput()
            const focused = item => root.walk(item, inner => inner.activeFocus === true, []).length > 0
            T.ok(select !== null && focused(select), "the keyboard is on the second row's select")
            DefaultAppsService.categories = [root.category("browser", "Web browser", "a.desktop", "system"),
                                              root.category("files", "File manager", "b.desktop", "session")]
            const after = root.walk(loader.item, item => item.category !== undefined && item.modelData !== undefined, [])
            T.ok(after.length === 2 && after[0] === rows[0] && after[1] === rows[1], "a new list keeps the rows")
            T.eq([after[1].category.current, after[1].category.source], ["b.desktop", "session"], "and the changed row reads its new values")
            T.ok(select !== null && after.length === 2 && root.walk(after[1], item => item === select, []).length === 1 && focused(select),
                 "the select stays in its row and keeps the keyboard")
            root.load(desktopPage)
            root.waits = 0
            barWait.start()
        }
    }

    // Desktop: its Notch section's Panels open row. Gives up in 10 s, under the
    // runner's ~15 s, so the failure is named here.
    Timer {
        id: barWait; interval: 50; repeat: true
        onTriggered: {
            root.waits += 1
            const settled = LayoutService.loaded && LayoutService.freshDecided
            if (!settled && root.waits < 200) return
            stop()
            T.ok(settled, "the layout is read before the Desktop page is checked")
            barStep.start()
        }
    }
    Timer {
        id: barStep; interval: 200
        onTriggered: {
            // A pick stores where panels open, and the control reads the
            // stored one back.
            const originRow = root.find(item => item.label === "Panels open" && typeof item.hint === "string")
            const origin = originRow ? root.walk(originRow, item => typeof item.step === "function" && item.options !== undefined, [])[0] || null : null
            T.ok(origin !== null, "the Notch section's Panels open row and its control")
            if (origin) {
                const was = SettingsService.value("notch.panelOrigin")
                const other = was === "below" ? "notch" : "below"
                origin.selected(other)
                T.eq([SettingsService.value("notch.panelOrigin"), origin.current], [other, other],
                     "a pick stores where panels open, the control shows it")
                origin.selected(was)
                T.eq([SettingsService.value("notch.panelOrigin"), origin.current], [was, was], "and back")
            }
            root.done()
        }
    }

    function done() {
        loader.active = false
        T.finish("SettingsKeyedTest")
    }
}
