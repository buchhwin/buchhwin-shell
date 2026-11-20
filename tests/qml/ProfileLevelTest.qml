import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../config/migrations/Migrations.js" as Migrations
import "../../services/LayoutLogic.js" as L
import "../../services/profile/ProfileLogic.js" as P

// The profile level: one desktop per profile (round 20; until then a profile
// held five modes).
//
// The first half of this file is the migration's acceptance test from v2,
// which goes through v3 (five modes of one profile) to v4 in one pass: **the
// desktop the user was in must come out unchanged.** Every field of the mode
// in use has to come out the other side identical - which is not something a
// nested session can show, because a layout that is subtly wrong still draws.
// v3 to v4 on its own is MigrationTest's.
ShellRoot {
    FileView {
        id: v2
        path: Qt.resolvedUrl("../fixtures/layout-v2-modes.json").toString().replace("file://", "")
        blockLoading: true
    }

    Component.onCompleted: {
        const source = JSON.parse(v2.text())
        const result = Migrations.migrate(v2.text())
        T.ok(result.ok && result.changed && !result.readOnly, "a v2 layout migrates and is not read-only")
        T.eq([result.from, result.to], [2, 4], "from v2 to v4, every step in one pass")
        const config = L.sanitize(result.config)

        // ---- the desktop in use comes through -------------------------------
        T.eq(config.activeProfile, "default", "everything the user had becomes the Default profile")
        T.ok(config.activeMode === undefined, "and there is no mode in use any more")
        T.eq(L.profileNames(config), ["default"], "one profile, until the user makes another")
        T.eq(L.profileLabel(config, "default"), "Default", "with a name they can read")
        T.ok(config.profiles.default.modes === undefined, "its desktop at the top of the profile, not in modes")

        // Field by field against the v2 file's entry in use (`laptop`, what
        // activeProfile meant), because "nothing changed" is a claim about
        // every field, not about the ones a screenshot would show. Its
        // widgets were behind the notch, and stay hidden there.
        const before = source.profiles.laptop
        const after = L.desktopOf(config, "default")
        T.eq(after.widgets, before.widgets.map(widget => Object.assign({}, widget, { visible: false })),
             "every widget survives, hidden as the notch hid it")
        T.eq(after.groups, before.groups.map(group => Object.assign({}, group, { visible: false })), "and every group")
        T.eq(after.screens, before.screens, "and the screens it knows")
        T.eq(after.bar, before.bar, "and the whole bar, zone for zone")
        T.eq(after.quick, before.quick, "and the quick panel")
        T.eq(after.dashboard, before.dashboard, "and the dashboard")
        T.eq(after.desktopMode, "notch", "`mode` becomes `desktopMode` with the same value")

        // The three things that were never in a profile stay where they were.
        T.eq(config.notch, source.notch, "the notch is global and is not touched")
        T.eq(config.lock, source.lock, "nor the lock screen")
        T.eq(config.adopted, source.adopted, "nor the markers that say a one-shot migration has run")

        // A profile not in the file reads as an empty desktop rather than as
        // nothing: every caller gets a whole object.
        const untouched = L.desktopOf(config, "ghost")
        T.eq([untouched.widgets, untouched.groups, untouched.screens], [[], [], []],
             "a profile that is not there reads as empty")
        T.eq(untouched.desktopMode, "notch", "and shows the template's notch")
        T.ok(untouched.bar !== undefined && untouched.quick !== undefined,
             "with a bar and a quick panel, not holes")

        // Twice is once: migrating an already-migrated file is a no-op.
        const again = Migrations.migrate(JSON.stringify(result.config))
        T.ok(again.ok && !again.changed, "a v4 file does not migrate again")
        T.eq(L.sanitize(again.config), config, "and reads back as exactly the same layout")

        // ---- the profile level ----------------------------------------------
        // A new profile starts from the template, not from the profile in use.
        // That is what "copies from the factory state, not from Default" means
        // in the file: a new profile cannot inherit anything the user did to
        // Default.
        const template = { desktopMode: "pills", bar: { left: [], center: [{ id: "pill-9", items: [{ type: "clock" }] }], right: [] } }
        const added = L.addProfile(config, "Studio", template)
        T.eq(added.name, "studio", "a profile's id comes from its name")
        T.eq(L.profileLabel(added.config, "studio"), "Studio", "and the name is kept as it was typed")
        const fresh = L.desktopOf(added.config, "studio")
        T.eq([fresh.widgets, fresh.groups, fresh.screens, fresh.desktopMode], [[], [], [], "pills"],
             "a new profile starts from the template, not from Default")
        T.eq(fresh.bar.center[0].items[0].type, "clock", "with the template's bar")
        T.eq(L.desktopOf(L.addProfile(config, "Bare", null).config, "bare").desktopMode, "notch",
             "and without a template read yet, the notch")
        T.eq(L.desktopOf(added.config, "default").widgets, after.widgets, "and takes nothing away from the profile it was made in")
        T.eq(added.config.activeProfile, "default", "adding one does not switch to it")

        const twice = L.addProfile(added.config, "Studio", template)
        T.eq(twice.name, "studio-2", "two profiles may carry the same name")
        T.eq(L.addProfile(config, "  ", template).name, "profile", "and a name with nothing in it still gives an id")

        // Duplicate is the other case: this profile as it stands.
        const copied = L.duplicateProfile(config, "default", "Copy")
        T.eq(L.desktopOf(copied.config, "copy").widgets, after.widgets, "a duplicate carries the desktop it was copied from")
        T.eq(L.desktopOf(copied.config, "copy").bar, after.bar, "the bar as well")
        T.ok(L.duplicateProfile(config, "ghost", "X").name === "", "and a profile that is not there copies to nothing")

        // Rename, remove, reset.
        T.eq(L.profileLabel(L.renameProfile(added.config, "studio", "Desk"), "studio"), "Desk", "a profile can be renamed")
        T.eq(L.profileNames(L.removeProfile(added.config, "studio")), ["default"], "and removed")
        T.eq(L.profileNames(L.removeProfile(config, "default")), ["default"],
             "but never the last one - there has to be a profile to be in")
        const switched = L.sanitize(Object.assign(JSON.parse(JSON.stringify(added.config)), { activeProfile: "studio" }))
        T.eq(L.removeProfile(switched, "studio").activeProfile, "default",
             "removing the profile you are in lands you in another")

        // Reset puts the template's desktop back; ensureScreens makes its
        // widgets per screen as each is met.
        const reset = L.desktopOf(L.resetProfile(config, "default", null, template), "default")
        T.eq([reset.widgets, reset.groups, reset.screens, reset.desktopMode], [[], [], [], "pills"],
             "resetting a profile puts its desktop back to the factory state")
        T.eq(L.resetProfile(config, "default", null, template).profiles.default.label, "Default", "and keeps its name")

        // ---- a layout file with nothing in it --------------------------------
        const empty = L.sanitize({})
        T.eq(L.profileNames(empty), ["default"], "an empty layout still has a profile")
        T.eq(L.desktopOf(empty, "default").desktopMode, "notch", "showing the notch")
        const stray = L.sanitize({ activeProfile: "ghost", profiles: { real: {} } })
        T.eq(stray.activeProfile, "real", "an active profile that does not exist is corrected, not believed")
        T.ok(L.sanitize({ activeMode: "work", profiles: { default: {} } }).activeMode === undefined,
             "and a mode in use from an old file is not carried along")
        T.ok(L.sanitize({ profiles: { a: { modes: { work: {} } } } }).profiles.a.modes === undefined,
             "nor a profile's modes")

        // ---- which settings a profile keeps -----------------------------------
        // What the modes owned is an ordinary profile setting now; the
        // machine's settings are still nobody's but the machine's.
        T.ok(P.isProfileSetting("appearance.blurStrength") && P.isProfileSetting("appearance.gapsIn")
             && P.isProfileSetting("appearance.animationPreset"), "the blur, the gaps and the animation style are the profile's")
        T.ok(P.isProfileSetting("appearance.accent") && P.isProfileSetting("appearance.theme"),
             "as the theme and the accent are")
        T.ok(!P.isProfileSetting("weather.lat") && !P.isProfileSetting("power.lidAction") && !P.isProfileSetting(""),
             "the machine's are not, nor is no setting at all")

        // A desktop keeps no appearance of its own any more: what a stored
        // mode block carried is dropped by the sanitizer.
        const dirty = L.sanitize({ profiles: { default: { appearance: { blurStrength: 0.8 }, dnd: true } } })
        T.ok(dirty.profiles.default.appearance === undefined && dirty.profiles.default.dnd === undefined,
             "a profile keeps no appearance block and no Do Not Disturb choice of its own")

        T.finish("ProfileLevelTest")
    }
}
