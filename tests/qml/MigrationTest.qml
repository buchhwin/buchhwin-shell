import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../config/migrations/Migrations.js" as Migrations
import "../../config/migrations/v3_to_v4.js" as V3
import "../../services/LayoutLogic.js" as Logic

ShellRoot {
    // A profile is one desktop since v4 (round 20); until then it held five
    // modes. The v2 steps are in ProfileLevelTest; v3 to v4 and its
    // acceptance test - every profile keeps the desktop of the mode it was
    // in, and nothing but the modes goes - are here, and so is v4 to v5:
    // the desktop mode, the bar and the arranged launcher go, the notch is
    // every profile's (round 26).
    function desktop(config, name) { return Logic.desktopOf(config, name || "default") }

    FileView { id: legacy; path: Qt.resolvedUrl("../fixtures/layout-v1-legacy-clock.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: future; path: Qt.resolvedUrl("../fixtures/layout-v6-future.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: v3; path: Qt.resolvedUrl("../fixtures/layout-v3-modes.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: v4; path: Qt.resolvedUrl("../fixtures/layout-v4-modes.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: broken; path: Qt.resolvedUrl("../fixtures/layout-broken.json").toString().replace("file://", ""); blockLoading: true }

    Component.onCompleted: {
        const empty = Migrations.migrate("")
        T.ok(empty.ok && !empty.readOnly && !empty.changed, "empty file uses defaults without writing")
        T.eq(empty.blank, true, "and is no layout of the user's (a first start)")
        // What install.sh wrote for a new user until round 24: no layout of
        // the user's either. Migrated, it was a Default with no bar and no
        // notch on every fresh install.
        const skeleton = Migrations.migrate('{\n  "configVersion": 1,\n  "monitors": {}\n}\n')
        T.eq([skeleton.ok, skeleton.readOnly, skeleton.changed, skeleton.blank, skeleton.from],
             [true, false, false, true, 0], "the installer's empty v1 file is a missing one")
        T.eq(Object.keys(skeleton.config.profiles.default), ["label"], "a Default with nothing but its label: the template's notch")
        T.eq(Migrations.migrate({ configVersion: 1, monitors: {}, activeProfile: "x" }).blank, false,
             "anything more in it is the user's")

        const result = Migrations.migrate(legacy.text())
        T.ok(result.ok && result.changed, "v1 migrates")
        T.eq(result.from, 1, "source version")
        // v1 knew one layout; it lands in the Default profile. Every
        // migration step runs in one pass.
        T.eq(result.to, 5, "and lands on the current version")
        const profile = desktop(Logic.sanitize(result.config))
        const clock = profile.widgets.find(widget => widget.type === "clock")
        T.eq(clock.id, "clock-eDP-1", "clock id")
        T.eq([clock.x, clock.y, clock.scale, clock.anchorX], [0.9, 0.05, 1.2, "right"], "legacy clock fields keep position")
        T.eq(profile.widgets.find(widget => widget.type === "date").visible, true, "date visibility kept")
        T.eq(profile.widgets.find(widget => widget.type === "battery").visible, false, "battery visibility kept")
        T.eq(profile.screens, ["eDP-1"], "migrated screen is materialized")
        T.ok(profile.desktopMode === undefined && result.config.profiles.default.desktopMode === undefined,
             "and no desktop mode: the notch is every profile's since v5")

        T.eq(result.blank, false, "a real v1 layout is the user's")
        const plain = Migrations.migrate({ configVersion: 1, monitors: { "HDMI-A-1": { widgets: {} } } })
        T.eq(plain.blank, false, "and so is one with a monitor in it")
        T.eq(desktop(Logic.sanitize(plain.config)).widgets.length, 1, "v1 screen without entries keeps default clock")

        const newer = Migrations.migrate(future.text())
        T.ok(!newer.ok && newer.readOnly, "future version is read-only")
        const bad = Migrations.migrate(broken.text())
        T.ok(!bad.ok && bad.readOnly, "broken JSON is read-only")

        const sane = Logic.sanitize({ profiles: { default: {
            widgets: [{ id: "a", type: "clock", screen: "X", x: 4, y: -1, scale: 9, style: "neon", extra: {}, options: { a: 1, b: {} } },
                      { id: "b", type: "date", screen: "X", group: "missing" }],
            groups: [{ id: "g", screen: "X", members: ["a", "ghost"] }, { id: "empty", screen: "X", members: [] }] } } })
        const saneMode = desktop(sane)
        const saneWidget = saneMode.widgets[0]
        T.eq([saneWidget.x, saneWidget.y, saneWidget.scale, saneWidget.style], [1, 0, 2, "minimal"], "sanitize clamps values")
        T.eq(saneWidget.options, { a: 1 }, "sanitize keeps primitive options only")
        T.ok(saneWidget.extra === undefined, "sanitize drops unknown fields")
        T.eq(saneMode.groups.map(group => group.id), ["g"], "empty groups removed")
        T.eq(saneMode.groups[0].members, ["a"], "unknown members removed")
        T.eq(saneMode.widgets[1].group, "", "dangling group reference cleared")

        const made = Logic.materialize({ widgets: [
            { key: "c", type: "clock", screen: "*", anchorX: "right", x: 0.98, y: 0.02 },
            { key: "b", type: "battery", screen: "*", x: 0.9, y: 0.02 },
            { key: "w", type: "weather", screen: "*" }],
            groups: [{ members: ["b", "c"], x: 0.98, y: 0.02 }] }, "DP-1", ["clock-DP-1"], type => type !== "weather")
        T.eq(made.widgets.map(widget => widget.id), ["clock-DP-1-2", "battery-DP-1"], "materialize avoids id clashes and unknown types")
        T.eq(made.groups[0].members, ["battery-DP-1", "clock-DP-1-2"], "template groups map keys")
        T.eq(made.widgets[0].group, made.groups[0].id, "grouped widget references group")

        const profileState = { widgets: made.widgets, groups: made.groups }
        T.eq(Logic.placements(profileState, "DP-1", false), [made.groups[0].id], "grouped widgets are placed through the group")

        T.eq(Logic.pixelPosition({ anchorX: "right", x: 1, y: 0 }, 100, 40, 1000, 500), { x: 900, y: 0 }, "right anchor")
        T.eq(Logic.pixelPosition({ anchorX: "center", x: 0.5, y: 0.5 }, 100, 40, 1000, 500), { x: 450, y: 250 }, "center anchor")
        T.eq(Logic.relativePosition(10, 50, 100, 40, 1000, 500), { anchorX: "left", x: 0.01, y: 0.1 }, "left third")
        T.eq(Logic.relativePosition(880, 0, 100, 40, 1000, 500), { anchorX: "right", x: 0.98, y: 0 }, "right third")

        // ---- v3 to v4: the modes go ----------------------------------------
        const before = JSON.parse(v3.text())
        const chained = Migrations.migrate(v3.text())
        T.ok(chained.ok && chained.changed && !chained.readOnly, "a v3 layout migrates")
        T.eq([chained.from, chained.to], [3, 5], "from v3 to the current version in one pass")
        // The step itself, as it ran until round 26: what the user saw stayed.
        const four = { config: V3.migrate(JSON.parse(v3.text())) }
        T.eq(four.config.configVersion, 4, "v3 to v4")
        T.ok(four.config.activeMode === undefined && Object.keys(four.config.profiles)
             .every(name => four.config.profiles[name].modes === undefined), "no mode is left, nor the mode in use")
        const migrated = Logic.sanitize(four.config)
        const work = before.profiles.default.modes.work
        const kept = desktop(migrated, "default")
        // The mode in use is what every profile keeps, field by field: the
        // desktop the user sees must come out the same.
        T.eq([four.config.profiles.default.desktopMode, four.config.profiles.default.bar, kept.quick, kept.screens],
             [work.desktopMode, work.bar, Logic.sanitizeQuick(work.quick), work.screens],
             "the profile in use keeps the desktop of the mode it was in: the bar, the quick panel, the screens")
        T.eq(kept.widgets.map(widget => [widget.id, widget.visible]), [["clock-DP-1", false], ["date-DP-1", false]],
             "widgets the bar hid stay hidden: they show beside the bar now, and the desktop looks as it did")
        T.eq(kept.groups.map(group => [group.id, group.visible, group.members]), [["group-DP-1", false, ["clock-DP-1", "date-DP-1"]]],
             "and so does their group, members and all")
        T.eq(kept.widgets.map(widget => [widget.x, widget.y, widget.style]), work.widgets.map(widget => [widget.x, widget.y, widget.style]),
             "where they were, as they were")
        T.eq(four.config.profiles.studio.desktopMode, "notch", "a profile without that mode keeps its minimal one")
        T.eq(four.config.profiles.nothing.desktopMode, "notch", "and one with it keeps it, whatever else it had")
        T.eq([four.config.profiles.fresh.desktopMode, desktop(migrated, "fresh").widgets], ["notch", []],
             "a profile never entered gets the template: the notch, no widgets")
        // The mode's appearance is the profile's own setting now.
        T.eq(four.config.profiles.default.state.settings.appearance,
             { accent: "#123456", theme: "dark", blurStrength: 0.25, gapsIn: 3, gapsOut: 7, animationMode: "reduced" },
             "the mode's appearance goes into the profile's settings beside the rest")
        T.eq(four.config.profiles.studio.state.settings.appearance, { accent: "#abcdef", blurStrength: 0.75, windowRadius: 4 },
             "the mode's value wins over a stale one in the state: the mode applied it as it was entered")
        T.ok(four.config.profiles.fresh.state === undefined, "a profile without a state is not given one")
        T.eq(four.config.profiles.default.state.notch, before.profiles.default.state.notch, "the rest of a state stays")
        T.eq(four.config.profiles.default.state.settings.bar, before.profiles.default.state.settings.bar, "every setting of it")
        T.ok(four.config.profiles.default.dnd === undefined && kept.dnd === undefined && kept.appearance === undefined,
             "the mode's Do Not Disturb and appearance are not desktop fields")
        T.eq([migrated.profiles.default.builtin, migrated.profiles.nothing.builtin, migrated.profiles.studio.label],
             ["default", "nothing", "Studio"], "labels and built-in ids stay")
        T.eq([migrated.notch, migrated.dock.pins, migrated.lock], [Logic.sanitizeNotch(before.notch), ["@files"], Logic.sanitizeLock(before.lock)],
             "the notch, the dock and the lock screen are not the migration's business")
        T.eq(migrated.adopted, ["dashboardAgenda", "profileState"], "the marker of the mode appearance one-shot goes, the rest stay")
        T.eq(migrated.activeProfile, "default", "the profile in use stays the profile in use")
        T.eq(Logic.sanitize(chained.config), migrated, "and v4 to v5 changes nothing else of it")

        // ---- v4 to v5: the desktop mode, the bar and the launcher's blocks go (round 26)
        const fourBefore = JSON.parse(v4.text())
        const five = Migrations.migrate(v4.text())
        T.ok(five.ok && five.changed && !five.readOnly, "a v4 layout migrates")
        T.eq([five.from, five.to, five.config.configVersion], [4, 5, 5], "from v4 to v5")
        T.ok(Object.keys(five.config.profiles).every(name => five.config.profiles[name].desktopMode === undefined
                                                             && five.config.profiles[name].bar === undefined),
             "no profile keeps a desktop mode or a bar: the bar's and none's become the notch")
        T.eq(Object.keys(five.config.profiles), ["default", "test", "bare"], "every profile stays, in its order")
        const six = Logic.sanitize(five.config)
        const kept5 = name => desktop(six, name)
        T.eq([kept5("test").widgets.map(widget => [widget.id, widget.visible, widget.x]), kept5("test").screens],
             [[["date-DP-1", false, 0.1]], ["DP-1", "HDMI-A-1"]], "the profile that showed the bar keeps its widgets and screens")
        T.eq(kept5("default").quick, Logic.sanitizeQuick(fourBefore.profiles.default.quick), "the quick panel stays")
        // The arrangement editors went with it (stage B3): what the panels
        // show is the stored list, read only, so it stays; the arranged
        // launcher's blocks are read by nothing and go.
        T.eq(kept5("default").dashboard, Logic.sanitizeDashboard(fourBefore.profiles.default.dashboard), "the dashboard's cards stay")
        T.ok(Object.keys(five.config.profiles).every(name => five.config.profiles[name].launcher === undefined)
             && six.profiles.default.launcher === undefined, "the launcher's blocks go")
        const stateDesktop = six.profiles.default.state.settings.desktop || {}
        T.eq([stateDesktop.launcherStyle, stateDesktop.launcherWidth], [undefined, undefined],
             "and a state's launcher style and size settings go as the state is read (RemovedLogic)")
        T.eq(five.config.profiles.default.state, fourBefore.profiles.default.state, "a profile's state stays as it was")
        T.eq([five.config.profiles.default.label, five.config.profiles.default.builtin, five.config.profiles.test.label],
             ["Default", "default", "Test"], "labels and built-in ids stay")
        T.eq([five.config.activeProfile, five.config.notch, five.config.dock, five.config.lock, five.config.adopted],
             [fourBefore.activeProfile, fourBefore.notch, fourBefore.dock, fourBefore.lock, fourBefore.adopted],
             "the profile in use, the notch, the dock, the lock screen and the markers stay")
        T.eq(Logic.sanitize({ configVersion: 5, profiles: {} }).configVersion, 5, "a sanitized layout says v5")
        const twice = Migrations.migrate(JSON.stringify(six))
        T.ok(twice.ok && !twice.changed, "a v5 file does not migrate again")
        T.eq(Logic.sanitize(twice.config), six, "and reads back as the same layout")

        // Round 21: a widget type the shell no longer has (the command widgets)
        // leaves the layout as it is read - the desktop, the bar's pills, the notch.
        const gone = Logic.sanitizeDesktop({ widgets: [
            { id: "c", type: "command1", screen: "DP-1" }, { id: "k", type: "clock", screen: "DP-1" }], groups: [] })
        T.eq(gone.widgets.map(widget => widget.type), ["clock"], "a placed command widget is dropped from the desktop")
        const zones = Logic.sanitizeZones({ left: [{ id: "p", items: [{ type: "command2" }, { type: "clock" }] },
                                                   { id: "q", items: [{ type: "command3" }] }] }, ["left"])
        T.eq(zones.left.map(pill => pill.items.map(item => item.type)), [["clock"]],
             "and from a pill, and a pill with nothing else goes too")

        T.finish("MigrationTest")
    }
}
