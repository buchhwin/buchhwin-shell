import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../config/migrations/Migrations.js" as Migrations
import "../../services/LayoutLogic.js" as Logic

// Reading layout.json (config/migrations/Migrations.js): a v6 file as it is,
// a v5 one moved on (the dashboard becomes the month alone, the rest stays),
// one written with profiles folded (LayoutLogic.foldProfiles), a newer or
// broken one read-only, and an empty or older (v1-v4) one as no layout at
// all: the defaults, a first start.
ShellRoot {
    FileView { id: current; path: Qt.resolvedUrl("../fixtures/layout-v5.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: older; path: Qt.resolvedUrl("../fixtures/layout-v4-modes.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: future; path: Qt.resolvedUrl("../fixtures/layout-v7-future.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: withProfiles; path: Qt.resolvedUrl("../fixtures/layout-v5-profiles.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: broken; path: Qt.resolvedUrl("../fixtures/layout-broken.json").toString().replace("file://", ""); blockLoading: true }

    Component.onCompleted: {
        const empty = Migrations.migrate("")
        T.ok(empty.ok && !empty.readOnly && !empty.changed, "empty file uses defaults without writing")
        T.eq(empty.blank, true, "and is no layout of the user's (a first start)")

        // ---- a v5 file: moved on to v6 -----------------------------------------
        // The user's own layout, so not a first start; written over (LayoutService
        // keeps the old file as Migrations.backupName). Only its dashboard changes.
        const five = Migrations.migrate(current.text())
        T.eq([five.ok, five.readOnly, five.changed, five.blank, five.from, five.to], [true, false, true, false, 5, 6],
             "a v5 file is the user's, moved on to v6")
        const read = Logic.sanitize(five.config)
        const shipped = JSON.parse(current.text())
        T.eq([read.dock.pins, Logic.quickTypes(read.quick), Logic.dashboardTypes(read.dashboard)],
             [["@files", "@terminal"], ["wifi"], ["calendar"]], "its dock's pins and tiles, and the month alone on the dashboard")
        T.eq(read.quick, Logic.sanitizeQuick(shipped.quick), "its quick panel as stored")
        T.eq([read.notch, read.lock], [Logic.sanitizeNotch(shipped.notch), Logic.sanitizeLock(shipped.lock)],
             "its notch and lock screen as stored")
        T.eq(Object.keys(read).sort(), ["configVersion", "dashboard", "dock", "lock", "notch", "quick"],
             "and nothing else")
        T.eq(shipped.dashboard.dashboard[0].items[0].type, "clock", "the file read is left as it was")
        // The shipped v5 dashboard (calendar, notes, the day's events) becomes the month.
        const notes = Migrations.migrate(JSON.stringify(Object.assign({}, shipped, { dashboard: { dashboard: [
            { id: "dashboard-1", items: [{ type: "calendar", w: 1, h: 5 }] },
            { id: "dashboard-2", items: [{ type: "notes", w: 1, h: 3 }] },
            { id: "dashboard-3", items: [{ type: "events", w: 1, h: 2 }] }] } })))
        T.eq(Logic.dashboardItems(Logic.sanitize(notes.config).dashboard).map(card => [card.type, card.w, card.h]),
             [["calendar", 1, 5]], "the old shipped dashboard: the month alone")
        const twice = Migrations.migrate(JSON.stringify(read))
        T.ok(twice.ok && !twice.changed, "written back, it reads the same way")
        T.eq(Logic.sanitize(twice.config), read, "as the same layout")
        T.eq(Logic.sanitize({ configVersion: 5 }).configVersion, 6, "a sanitized layout says v6")
        T.eq(Logic.hasProfiles(five.config), false, "a flat file has nothing to fold")
        T.eq([Migrations.backupName(5, 6), Migrations.backupName(4, 6), Migrations.backupName(6, 6)],
             ["layout.v5-v6.backup.json", "layout.v4-v6.backup.json", "layout.v6.backup.json"],
             "the copy kept is named by the step, so a later one never overwrites an earlier one's")

        // ---- a v5 file written with profiles ----------------------------
        // The tiles and cards only in the profile in use, the notch, the dock and the
        // lock screen at the top.
        const live = JSON.parse(withProfiles.text())
        const liveRead = Migrations.migrate(withProfiles.text())
        T.eq([liveRead.ok, liveRead.readOnly, liveRead.blank, liveRead.from], [true, false, false, 5],
             "read as the user's v5 layout")
        T.ok(Object.keys(liveRead.config.profiles).every(name => liveRead.config.profiles[name].dashboard === undefined),
             "with no profile's dashboard left to fold back")
        T.eq(Logic.hasProfiles(liveRead.config), true, "with profiles to fold")
        const folded = Logic.sanitize(liveRead.config)
        T.eq(Object.keys(folded).sort(), ["configVersion", "dashboard", "dock", "lock", "notch", "quick"],
             "folded: no profiles, no profile in use, no markers")
        T.eq([Logic.quickTypes(folded.quick), Logic.dashboardTypes(folded.dashboard)],
             [["wifi", "vpn", "dnd", "battery", "audio"], ["calendar"]],
             "the tiles of the profile in use, and the month alone")
        T.eq(folded.quick, Logic.sanitizeQuick(live.profiles["default"].quick), "as it stored them")
        T.eq([folded.notch, folded.dock, folded.lock],
             [Logic.sanitizeNotch(live.notch), Logic.sanitizeDock(live.dock), Logic.sanitizeLock(live.lock)],
             "the notch, the dock and the lock screen in use as they were")
        T.eq(folded.dock.pins, ["@files", "@terminal", "@browser", "org.example.Editor"], "the pins kept")
        const work = Logic.sanitize(Object.assign({}, liveRead.config, { activeProfile: "work" }))
        T.eq([Logic.quickTypes(work.quick), Logic.dashboardTypes(work.dashboard)], [["bluetooth", "media"], ["calendar"]],
             "another profile in use gives its own tiles")
        const lost = Logic.sanitize(Object.assign({}, live, { activeProfile: "gone" }))
        T.eq(Logic.quickTypes(lost.quick), ["wifi", "vpn", "dnd", "battery", "audio"], "one that is not there: Default's")
        const refolded = Migrations.migrate(JSON.stringify(folded))
        T.eq([Logic.hasProfiles(refolded.config), Logic.sanitize(refolded.config)], [false, folded],
             "written back, it reads flat and the same")

        // ---- an older file: the defaults ---------------------------------------
        const four = Migrations.migrate(older.text())
        T.eq([four.ok, four.readOnly, four.changed, four.blank, four.from, four.to], [true, false, true, true, 4, 6],
             "a v4 file is no layout to read: a first start, and written over (LayoutService keeps a copy)")
        T.eq(four.config, Migrations.emptyConfig(), "with the defaults")
        T.eq(Logic.quickTypes(Logic.sanitize(four.config).quick), Logic.quickTypes(Logic.defaultQuick()),
             "which sanitize to the shipped tiles")
        const unversioned = Migrations.migrate({ monitors: { "HDMI-A-1": { widgets: {} } } })
        T.eq([unversioned.ok, unversioned.blank, unversioned.from], [true, true, 1], "a file without a version is v1, and as old")
        T.eq(Migrations.migrate('{\n  "configVersion": 1,\n  "monitors": {}\n}\n').blank, true,
             "the installer's empty v1 file of before round 24 too")

        // ---- what is never written -------------------------------------------------
        const newer = Migrations.migrate(future.text())
        T.ok(!newer.ok && newer.readOnly, "future version is read-only")
        const bad = Migrations.migrate(broken.text())
        T.ok(!bad.ok && bad.readOnly, "broken JSON is read-only")
        T.ok(Migrations.migrate("[1]").readOnly && Migrations.migrate("null").readOnly, "and so is a file that is no object")

        // A widget type the shell does not have (the command widgets) leaves the
        // layout as it is read: the dock's pills, the notch.
        const zones = Logic.sanitizeZones({ left: [{ id: "p", items: [{ type: "command2" }, { type: "clock" }] },
                                                   { id: "q", items: [{ type: "command3" }] }] }, ["left"])
        T.eq(zones.left.map(pill => pill.items.map(item => item.type)), [["clock"]],
             "a command widget is dropped from a pill, and a pill with nothing else goes too")

        T.finish("MigrationTest")
    }
}
