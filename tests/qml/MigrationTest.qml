import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../config/migrations/Migrations.js" as Migrations
import "../../services/LayoutLogic.js" as Logic

// Reading layout.json (config/migrations/Migrations.js): a v5 file as it is,
// a newer or broken one read-only, and an empty or older one (the steps from
// v1 to v4 went in round 28) as no layout at all - the defaults, a first
// start.
ShellRoot {
    FileView { id: current; path: Qt.resolvedUrl("../fixtures/layout-v5.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: older; path: Qt.resolvedUrl("../fixtures/layout-v4-modes.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: future; path: Qt.resolvedUrl("../fixtures/layout-v6-future.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: broken; path: Qt.resolvedUrl("../fixtures/layout-broken.json").toString().replace("file://", ""); blockLoading: true }

    Component.onCompleted: {
        const empty = Migrations.migrate("")
        T.ok(empty.ok && !empty.readOnly && !empty.changed, "empty file uses defaults without writing")
        T.eq(empty.blank, true, "and is no layout of the user's (a first start)")

        // ---- a v5 file: read as it is ----------------------------------------
        const five = Migrations.migrate(current.text())
        T.eq([five.ok, five.readOnly, five.changed, five.blank, five.from, five.to], [true, false, false, false, 5, 5],
             "a v5 file is the user's and is not written on its own")
        const read = Logic.sanitize(five.config)
        T.eq([read.activeProfile, Logic.profileNames(read), read.dock.pins, read.adopted],
             ["default", ["default"], ["@files", "@terminal"], ["quickSizes", "profileState"]],
             "its profile, its dock's pins and its markers")
        T.eq(Logic.desktopOf(read, "default").quick, Logic.sanitizeQuick(JSON.parse(current.text()).profiles.default.quick),
             "and its quick panel")
        const twice = Migrations.migrate(JSON.stringify(read))
        T.ok(twice.ok && !twice.changed, "written back, it reads the same way")
        T.eq(Logic.sanitize(twice.config), read, "as the same layout")
        T.eq(Logic.sanitize({ configVersion: 5, profiles: {} }).configVersion, 5, "a sanitized layout says v5")

        // ---- an older file: the defaults ---------------------------------------
        const four = Migrations.migrate(older.text())
        T.eq([four.ok, four.readOnly, four.changed, four.blank, four.from, four.to], [true, false, true, true, 4, 5],
             "a v4 file is no layout to read: a first start, and written over (LayoutService keeps a copy)")
        T.eq(four.config, Migrations.emptyConfig(), "with the defaults")
        T.eq(Logic.profileNames(Logic.sanitize(four.config)), ["default"], "which sanitize to a Default")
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

        // Round 21: a widget type the shell no longer has (the command widgets)
        // leaves the layout as it is read - the dock's pills, the notch.
        const zones = Logic.sanitizeZones({ left: [{ id: "p", items: [{ type: "command2" }, { type: "clock" }] },
                                                   { id: "q", items: [{ type: "command3" }] }] }, ["left"])
        T.eq(zones.left.map(pill => pill.items.map(item => item.type)), [["clock"]],
             "a command widget is dropped from a pill, and a pill with nothing else goes too")

        T.finish("MigrationTest")
    }
}
