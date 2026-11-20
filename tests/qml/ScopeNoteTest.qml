import Quickshell
import QtQuick
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../shell/settings/pages"
import "../../services/settings/ScopeLogic.js" as S

// Where a setting is kept, said where it is changed: the note a section or a
// row shows for its `scope`, read from GLOBAL_SETTINGS.
ShellRoot {
    id: root

    Item {
        id: host
        width: 600
        height: 800
        Column {
            width: parent.width
            SettingsSection { id: machine; width: 600; title: "Lid"; scope: "power" }
            SettingsSection { id: plain; width: 600; title: "Look" }
            SettingsSection { id: profileOwned; width: 600; title: "Search"; scope: "launcher.searchUrl" }
            SettingsSection { id: explained; width: 600; title: "Low battery"; scope: "power"; hint: "Warnings while running on battery" }
            SettingRow { id: row; width: 600; label: "Speed"; hint: "Pointer speed"; scope: "input.sensitivity" }
            SettingRow { id: blurRow; width: 600; label: "Blur"; scope: "appearance.blurStrength" }
            SettingsSection { id: gapsSection; width: 600; title: "Gaps"; scope: "appearance.gapsIn" }
        }
    }

    function note(section) {
        const found = []
        function walk(item) {
            if (item.path !== undefined && item.role === "caption") found.push(item)
            for (const child of item.children) walk(child)
        }
        walk(section)
        return found.length === 1 ? found[0] : null
    }

    Component.onCompleted: {
        // The note for one setting.
        T.eq(S.note("appearance.blurStrength"), "", "the blur is the profile's like any look (the modes are gone)")
        T.eq(S.note("power.lidAction"), "The same in every profile", "a machine setting")
        T.eq(S.note("lock.fingerprint"), "The same in every profile", "fingerprint unlock is the machine's")
        T.eq(S.note("dock.screens"), "", "the dock's screens are a profile's (round 21)")
        T.eq(S.note("dock.enabled"), "", "the rest of the dock is the profile's, which goes without saying")
        T.eq(S.note("notch.size"), "", "the notch's size step is a profile's (round 22)")
        T.eq([S.note("display.colorFilterOn"), S.note("display.ddc")], ["", "The same in every profile"],
             "the colour filter is a profile's (round 22), DDC still the machine's")
        T.eq([S.note("input.tapToClick"), S.note("input.repeatRate"), S.note("weather.lat")],
             ["The same in every profile", "", "The same in every profile"],
             "the touchpad is the machine's, the keys' repeat a profile's; a group covers its leaves")
        T.eq(S.note(""), "", "no path, no note")

        // A section says it in its title's "i", after its own hint, and only
        // when it has one - never as a line of small print of its own.
        T.eq(machine.hintText, "The same in every profile", "a section with a machine scope says so")
        T.eq(root.note(machine), null, "in the bubble, not as a line under the title")
        T.eq(plain.hintText, "", "a section without a scope says nothing")
        T.eq(profileOwned.hintText, "", "nor does one whose setting belongs to the profile")
        T.eq(explained.hintText, "Warnings while running on battery\n\nThe same in every profile", "the section's own hint first")
        T.eq(row.hintText, "Pointer speed\n\nThe same in every profile", "a row says its setting's scope in its own bubble")
        // What the modes owned says nothing now: it is the profile's
        // (LayoutService.scopeNote).
        T.eq([blurRow.hintText, gapsSection.hintText, LayoutService.scopeNote("power"), LayoutService.scopeNote("")],
             ["", "", "The same in every profile", ""], "a row and a section of a former mode setting say nothing")

        T.finish("ScopeNoteTest")
    }
}
