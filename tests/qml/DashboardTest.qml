import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/dashboard/DashboardLogic.js" as D
import "../../services/LayoutLogic.js" as L

// The dashboard's cards: the catalogue, and the surface they sit on - the
// control center's surface with another catalogue, so most of this checks
// that the shared reading really is shared. Which cards it shows is fixed.
// And what an open and a day click ask of its day pane.
ShellRoot {
    function types(dashboard) { return L.dashboardTypes(dashboard) }

    Component.onCompleted: {
        // ---- the catalogue --------------------------------------------------
        T.eq(D.label("calendar"), "Month", "a card has a name")
        T.eq(D.label("nonsense"), "nonsense", "an unknown type is its own name")
        T.eq([D.isKnown("calendar"), D.isKnown("agenda"), D.isKnown("events"), D.isKnown("nonsense")], [true, false, false, false],
             "known and not - the week and day card is gone, and the day's events are the day pane now")
        // A start size that cannot be stored is not a start size: the layout
        // file clamps every cell to GRID_MAX_H, so nothing may begin above it.
        T.ok(D.catalogue.every(card => card.h >= 1 && card.h <= L.GRID_MAX_H),
             "no card starts taller than a layout file can hold")
        T.ok(D.catalogue.every(card => card.w >= 1 && card.w <= L.GRID_MAX_W),
             "nor wider")
        // Not in the table means a desktop widget the dashboard accepts, and a
        // widget is a line, not a card: one 64 px row, not three.
        T.eq(D.size("cpu"), { w: 1, h: 1 }, "a widget starts one row tall")

        // ---- the surface ----------------------------------------------------
        const d = L.defaultDashboard()
        // The month alone: a day's events open beside it.
        T.eq(types(d), ["calendar"], "the dashboard it starts with")
        T.ok(types(d).every(type => D.isKnown(type)), "and every one of them is in the catalogue")
        T.eq(L.dashboardItems(d)[0].id, "dashboard-1", "ids are the surface's own")
        T.eq(L.dashboardItems(d).map(card => [card.w, card.h]), [[1, 5]], "a card is stored with its size")
        T.eq(types(L.sanitizeDashboard({ dashboard: [{ id: "a", items: [{ type: "calendar" }] }, { id: "b", items: [{ type: "events" }] }] })),
             ["calendar"], "a stored day's events card is dropped as it is read")
        T.eq(types(L.sanitizeDashboard({ dashboard: [{ id: "b", items: [{ type: "events" }] }] })), ["calendar"],
             "and a dashboard of nothing else is the shipped one")

        // Sanitizing: the same rules the control center's tiles get.
        T.eq(types(L.sanitizeDashboard(null)), types(d), "nothing becomes the default")
        T.eq(types(L.sanitizeDashboard({ dashboard: [] })), types(d), "and so does an empty one")
        T.eq(L.sanitizeDashboard({ dashboard: [{ id: "a", items: [{ type: "clock" }, { type: "weather" }] }] })
              .dashboard[0].items.length, 1, "one card per pill")

        // The two new ones, and the reason their start sizes are not the
        // control center's: a row is 30 px there and 64 here.
        T.eq(D.size("media"), { w: 1, h: 3 }, "a player opens three rows tall, not the quick panel's five")
        T.eq(D.size("system"), { w: 1, h: 3 }, "and so do the three meters")
        T.eq(D.minSize("media"), { w: 1, h: 2 },
             "a player at one row is not a smaller player, it is not a player")
        T.eq(D.minSize("system"), { w: 1, h: 2 }, "and one meter is not a readout")
        T.ok(D.catalogue.every(card => card.h <= 6), "nothing starts above the grid's own ceiling")

        // The two surfaces are the same surface: their ids never collide and
        // neither one's list reaches into the other.
        const mode = L.sanitize({ configVersion: 5 })
        T.ok(mode.dashboard !== undefined && mode.quick !== undefined,
             "the layout carries both surfaces")
        T.eq(types(mode.dashboard), types(d), "the dashboard is filled in like the tiles are")
        T.ok(L.dashboardItems(mode.dashboard).every(card => card.id.indexOf("dashboard-") === 0),
             "and its ids are its own")

        // A card that names a floor is not drawn below it, and one that does
        // not goes down to a single step. A month grid below five rows
        // loses its sixth week (DashboardCardTest measures it).
        T.eq(D.minSize("calendar"), { w: 1, h: 5 }, "the month grid names its own floor")
        T.eq(D.minSize("clock"), { w: 1, h: 1 }, "the clock is happy at a single step")
        T.eq(D.minSize("nothing at all"), { w: 1, h: 1 }, "and an unknown card has no floor to keep")
        const month = L.dashboardItems(L.sanitizeDashboard({ dashboard: [{ id: "m", items: [{ type: "calendar", w: 1, h: 1 }] }] }))[0]
        T.eq([month.w, month.h], [1, 5], "a month grid stored squashed loads at the floor")
        T.eq(L.dashboardItems(L.sanitizeDashboard({ dashboard: [{ id: "c", items: [{ type: "clock", w: 9, h: 99 }] }] }))[0].h,
             L.GRID_MAX_H, "and nothing past the grid")
        // Every start size is still inside the grid, and not below its own
        // floor either - a start size that is clamped on the first write is
        // not a start size.
        T.ok(D.catalogue.every(card => card.h <= 6 && card.w <= 4
                               && card.h >= D.minSize(card.type).h
                               && card.w >= D.minSize(card.type).w),
             "every card starts inside the grid and above its own floor")

        // A desktop widget a stored list carries stays: the layout library
        // cannot see the registry, so it cannot tell it from a typo.
        T.eq(types(L.sanitizeDashboard({ dashboard: [{ id: "c", items: [{ type: "cpu" }] }] })), ["cpu"],
             "a widget on the dashboard is kept")

        // ---- the day pane -----------------------------------------------------
        const asked = D.paneArgs({ day: "2026-12-15", pane: "new" })
        T.eq([asked.day.getFullYear(), asked.day.getMonth(), asked.day.getDate(), asked.pane, asked.event],
             [2026, 11, 15, "new", null], "an open for a new event: the day and its form")
        const event = { title: "Sample", start: new Date(2026, 11, 15, 9) }
        T.eq(D.paneArgs({ day: "2026-12-15", pane: "event", event: event }).event, event, "an event's open carries it")
        T.eq(D.paneArgs({ day: "2026-12-15" }).pane, "", "a day alone opens no pane")
        T.eq(D.paneArgs({ day: "2026-12-15", pane: "agenda" }).pane, "", "nor does a mode it does not know")
        T.eq([D.paneArgs({ pane: "day" }).day, D.paneArgs({ pane: "day" }).pane], [null, ""], "no day, no pane")
        T.eq(D.paneArgs({ day: "15.12.2026", pane: "day" }).day, null, "a day that is no date is none")
        T.eq(D.paneArgs(undefined).pane, "", "and nothing asks for nothing")
        const day = new Date(2026, 11, 15), later = new Date(2026, 11, 15, 18), other = new Date(2026, 11, 16)
        T.eq([D.clickCloses(true, day, later), D.clickCloses(true, day, other), D.clickCloses(false, day, day)],
             [true, false, false], "the open pane's own day closes it; another day or a closed pane opens it")

        T.finish("DashboardTest")
    }
}
