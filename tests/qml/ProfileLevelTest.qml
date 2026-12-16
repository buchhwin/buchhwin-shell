import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../config/migrations/Migrations.js" as Migrations
import "../../services/LayoutLogic.js" as L
import "../../services/profile/ProfileLogic.js" as P

// The profile level: one desktop per profile, on a v5 layout
// (tests/fixtures/layout-v5.json).
ShellRoot {
    FileView {
        id: v5
        path: Qt.resolvedUrl("../fixtures/layout-v5.json").toString().replace("file://", "")
        blockLoading: true
    }

    Component.onCompleted: {
        const result = Migrations.migrate(v5.text())
        T.ok(result.ok && !result.changed && !result.readOnly, "a v5 layout is read as it is")
        const config = L.sanitize(result.config)
        T.eq(L.profileNames(config), ["default"], "one profile")
        const after = L.desktopOf(config, "default")

        // A profile not in the file reads as an empty desktop rather than as
        // nothing: every caller gets a whole object.
        const untouched = L.desktopOf(config, "ghost")
        T.ok(untouched.quick !== undefined && untouched.dashboard !== undefined,
             "a profile that is not there reads as a quick panel and a dashboard, not holes")

        // ---- the profile level ----------------------------------------------
        // A new profile starts from the factory desktop, not from the profile in use.
        // That is what "copies from the factory state, not from Default" means
        // in the file: a new profile cannot inherit anything the user did to
        // Default.
        const added = L.addProfile(config, "Studio")
        T.eq(added.name, "studio", "a profile's id comes from its name")
        T.eq(L.profileLabel(added.config, "studio"), "Studio", "and the name is kept as it was typed")
        const fresh = L.desktopOf(added.config, "studio")
        T.eq([fresh.quick, fresh.dashboard], [L.defaultQuick(), L.defaultDashboard()],
             "a new profile starts from the factory desktop, not from Default")
        T.eq(L.desktopOf(added.config, "default").quick, after.quick, "and takes nothing away from the profile it was made in")
        T.eq(added.config.activeProfile, "default", "adding one does not switch to it")

        const twice = L.addProfile(added.config, "Studio")
        T.eq(twice.name, "studio-2", "two profiles may carry the same name")
        T.eq(L.addProfile(config, "  ").name, "profile", "and a name with nothing in it still gives an id")

        // Duplicate is the other case: this profile as it stands.
        const copied = L.duplicateProfile(config, "default", "Copy")
        T.eq(L.desktopOf(copied.config, "copy").quick, after.quick, "a duplicate carries the desktop it was copied from")
        T.eq(L.desktopOf(copied.config, "copy").dashboard, after.dashboard, "the dashboard as well")
        T.ok(L.duplicateProfile(config, "ghost", "X").name === "", "and a profile that is not there copies to nothing")

        // Rename, remove, reset.
        T.eq(L.profileLabel(L.renameProfile(added.config, "studio", "Desk"), "studio"), "Desk", "a profile can be renamed")
        T.eq(L.profileNames(L.removeProfile(added.config, "studio")), ["default"], "and removed")
        T.eq(L.profileNames(L.removeProfile(config, "default")), ["default"],
             "but never the last one - there has to be a profile to be in")
        const switched = L.sanitize(Object.assign(JSON.parse(JSON.stringify(added.config)), { activeProfile: "studio" }))
        T.eq(L.removeProfile(switched, "studio").activeProfile, "default",
             "removing the profile you are in lands you in another")

        // Reset puts the factory desktop back.
        const reset = L.desktopOf(L.resetProfile(config, "default", null), "default")
        T.eq([reset.quick, reset.dashboard], [L.defaultQuick(), L.defaultDashboard()],
             "resetting a profile puts its desktop back to the factory state")
        T.eq(L.resetProfile(config, "default", null).profiles.default.label, "Default", "and keeps its name")

        // ---- a layout file with nothing in it --------------------------------
        const empty = L.sanitize({})
        T.eq(L.profileNames(empty), ["default"], "an empty layout still has a profile")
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
