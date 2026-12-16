import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L
import "../../services/dock/DockLogic.js" as D

// The dock's layout in layout.json (LayoutLogic: the bar's zone -> pill ->
// item shape, always the apps alone in the middle, the dock's own pins, kept
// in a profile's state) and where its zones go along it. (Until round 26 also
// the layout editor's operations on it and its frames, until 16.12. the
// Taskbar and Dock presets.)
ShellRoot {

    function types(zone) { return zone.map(pill => pill.items.map(item => item.type).join("+")) }

    Component.onCompleted: {
        // ---- the default and sanitizing -----------------------------------------
        const fresh = L.defaultDock()
        T.eq(types(fresh.center), ["apps"], "the default dock is its apps, in the middle")
        T.eq(fresh.pins, ["@files", "@terminal", "@settings", "@browser"], "pinned: files, terminal, Settings, browser")
        T.eq(L.sanitizeDock(null), fresh, "nothing stored: the default")
        T.eq(L.sanitize({}).dock, fresh, "a layout file without a dock gets the default")
        // A layout stored while the Taskbar was there: its start button and
        // readouts go, the apps stand alone in the middle, the pins stay.
        const taskbar = L.sanitizeDock({ left: [{ id: "dock-start", items: [{ type: "start" }] }, { id: "dock-apps", items: [{ type: "apps" }] }],
                                        center: [{ items: [] }],
                                        right: [{ id: "dock-status", items: [{ type: "network" }, { type: "battery" }] },
                                                { id: "dock-clock", items: [{ type: "clock" }, { type: "date" }] }],
                                        pins: ["org.kde.dolphin.desktop", "@terminal", "@nope", "a b", "@terminal"] })
        T.eq([taskbar.left, types(taskbar.center), taskbar.right], [[], ["apps"], []], "stored zones go: the apps alone in the middle")
        T.eq(taskbar.center, fresh.center, "as the default has them")
        T.eq(taskbar.pins, ["org.kde.dolphin", "@terminal", "a b"], "pins: ids without .desktop, known defaults, once each")
        // Citrix's subscribed apps are desktop ids with spaces and '$'
        // (StartupWMClass=RDS-…): "Pin to dock" did nothing for them.
        const citrix = "Citrix_subscribed_XenApp 7.x.RDS-Sample $S101-255"
        T.eq(L.sanitizeDockPins([citrix + ".desktop"]), [citrix], "an id with spaces and '$' is a pin")
        T.eq(L.dockPinAt(fresh, citrix).pins.slice(-1), [citrix], "and can be pinned")
        T.eq(L.dockUnpin(L.dockPinAt(fresh, citrix), citrix).pins, fresh.pins, "and unpinned")
        T.eq(L.sanitizeDockPins(["", "  ", "a\nb", "tab\there", "x/y", "-rf", "@nope", "../up", "a".repeat(300)]), [],
             "but nothing, a control character, a slash, a leading dash, an unknown @ name or a run-on is none")
        T.eq(L.sanitizeDock({ left: [] }).pins, fresh.pins, "no pins stored: the default ones")
        T.eq(L.sanitizeDock({ left: [], pins: [] }).pins, [], "but an empty list stays empty")
        const many = L.sanitizeDock({ pins: Array.from({ length: 20 }, (_, i) => "app" + i) })
        T.eq(many.pins.length, L.DOCK_PIN_LIMIT, "at most the limit")

        // ---- pins -------------------------------------------------------------------
        let dock = L.dockPinAt(fresh, "org.kde.kate")
        T.eq(dock.pins[dock.pins.length - 1], "org.kde.kate", "pinned at the end")
        dock = L.dockPinAt(dock, "org.kde.kate", 0)
        T.eq(dock.pins[0], "org.kde.kate", "moved to the front, not doubled")
        T.eq(dock.pins.length, 5, "five pins")
        dock = L.dockUnpin(dock, "org.kde.kate.desktop")
        T.eq(dock.pins, fresh.pins, "unpinned by id, .desktop or not")
        const full = L.sanitizeDock({ pins: Array.from({ length: L.DOCK_PIN_LIMIT }, (_, i) => "app" + i) })
        T.eq(L.dockPinAt(full, "more").pins, full.pins, "nothing new past the limit")
        T.eq(L.dockPinAt(full, "app5", 0).pins[0], "app5", "but a pinned one still moves")

        // ---- a profile keeps its dock ----------------------------------------------------
        const state = L.sanitizeProfileState({ settings: {}, dock: { center: [{ id: "dock-apps", items: [{ type: "apps" }] }], pins: ["x"] } })
        T.eq(state.dock.pins, ["x"], "a profile's state keeps its dock")
        T.eq(L.sanitizeProfileState({ settings: {} }).dock, null, "a state without one leaves the dock as it is")
        const restored = L.restoreStateLayout(L.sanitize({}), state)
        T.eq(restored.dock.pins, ["x"], "entering the profile puts it back")

        // ---- options --------------------------------------------------------------------------
        // The Taskbar's own options went with it (16.12.).
        T.eq(["span", "margin", "activeClick"].map(key => D.optionValue(key, key === "margin" ? "8" : "full")), [null, null, null],
             "span, margin and the active click are no dock options")
        T.eq(D.optionValue("iconSize", "48"), 48, "the icon size still is")

        // ---- zones along the dock ------------------------------------------------------------
        T.eq(D.zonesLength([100, 0, 50], 12), 162, "the zones' length: what they hold and one gap between them")
        T.eq(D.zonesLength([0, 0, 0], 12), 0, "nothing")
        T.eq(D.zoneStarts([100, 0, 50], 6, 12), [6, 118, 118], "one after the other, an empty one takes no room")
        T.eq(D.zoneStarts([0, 80, 0], 6, 12), [6, 6, 98], "the apps alone: at the padding")

        // ---- defaults and starting ---------------------------------------------------------------
        const categories = [{ id: "terminal", current: "Alacritty.desktop" }, { id: "browser", current: "brave-browser.desktop" }]
        T.eq([D.pinCategory("@terminal"), D.pinCategory("@files"), D.pinCategory("@settings"), D.pinCategory("kitty")],
             ["terminal", "files", "", ""], "the defaults' categories")
        T.eq(D.defaultFor("@terminal", categories), "Alacritty", "the default terminal now")
        T.eq(D.defaultFor("@browser", categories), "brave-browser", "the default browser")
        T.eq(D.defaultFor("@files", categories), "", "not read yet: nothing")
        T.eq(D.defaultFor("kitty", categories), "", "an id is not a default")
        T.ok(D.launchSettled(2, 1, 0, 100, 10000), "a window more than before: started")
        T.ok(!D.launchSettled(1, 1, 0, 100, 10000), "not yet")
        T.ok(D.launchSettled(1, 1, 0, 10000, 10000), "given up after the limit")
        T.eq(D.dropPlan({ pin: "@terminal", entryId: "Alacritty", pinned: true }, 0, ["@files", "@terminal"], 12),
             { action: "move", id: "@terminal", index: 0 }, "a default is moved by its token")
        T.eq(D.dropPlan({ pin: "@settings", entryId: "shell-settings", pinned: true, special: "settings" }, 1, ["@settings", "x"], 12),
             { action: "move", id: "@settings", index: 1 }, "Settings too")

        T.finish("DockLayoutTest")
    }
}
