import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../shell/settings/pages"
import "../../services/display/DisplayLogic.js" as D

// Settings pages whose lists come anew from a service keep their rows - and
// the row the keyboard is on - when the list changes: a Repeater over the
// list itself built every row again, and the focus went with the row.
// Loaded for real, offscreen, one after the other: Displays (a key step on
// Scale), Default apps (a new list after a read), Bar & notch (its Notch
// section's Shape row, which the layout editor used to carry too, is one undo
// step; the pill bar's cards it also checked went in round 26).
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
        Component { id: barPage; BarPage {} }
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
        // The sections built once opened (round 22, CardSection.lazyBody)
        // opened, as Settings opens them for a link or a search.
        walk(loader.item, item => { if (item.lazyBody) item.expanded = true; return false }, [])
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
            scale.forceActiveFocus()
            T.ok(scale.activeFocus, "the keyboard is on Scale")
            scale.Keys.rightPressed(null)
            T.eq(DisplayService.draft.find(monitor => monitor.name === "eDP-1").scale, 1.25, "Right took the next scale into the draft")
            T.ok(root.displaysSection() === section, "the section is the same one")
            T.ok(root.scaleControl(section) === scale && scale.activeFocus, "and Scale still has the keyboard")
            scale.Keys.rightPressed(null)
            T.eq(DisplayService.draft.find(monitor => monitor.name === "eDP-1").scale, 1.5, "so the next press goes on from there")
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
            root.load(barPage)
            barWait.start()
        }
    }

    // Bar & notch: its Notch section's Shape row.
    Timer {
        id: barWait; interval: 50; repeat: true
        onTriggered: {
            root.waits += 1
            const settled = LayoutService.loaded && LayoutService.stateSettled && !LayoutService.builtinApplying.length
            if (!settled && root.waits < 400) return
            stop()
            barStep.start()
        }
    }
    Timer {
        id: barStep; interval: 200
        onTriggered: {
            // A pick stores the shape as one undo step, and the control reads
            // the stored one back.
            const shapeRow = root.find(item => item.label === "Shape" && typeof item.hint === "string")
            const shape = shapeRow ? root.walk(shapeRow, item => typeof item.choose === "function", [])[0] || null : null
            T.ok(shape !== null, "the Notch section's Shape row and its control")
            if (shape) {
                const was = SettingsService.value("notch.shape")
                const other = was === "pill" ? "notch" : "pill"
                const depth = LayoutService.undoStack.length
                shape.choose(other)
                T.eq([SettingsService.value("notch.shape"), shape.current, LayoutService.undoStack.length], [other, other, depth + 1],
                     "a pick stores the shape, the control shows it, one undo step")
                LayoutService.undo()
                T.eq([SettingsService.value("notch.shape"), shape.current, LayoutService.undoStack.length], [was, was, depth],
                     "undo brings it back")
            }
            root.done()
        }
    }

    function done() {
        loader.active = false
        T.finish("SettingsKeyedTest")
    }
}
