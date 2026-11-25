import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// A fresh install as install.sh left it until round 24: no settings.json and
// a layout.json with nothing in it but `{"configVersion": 1, "monitors": {}}`.
// That file was taken for a layout of the user's, migrated into a Default
// with desktopMode "none", and the first login on a fresh Fedora had no bar,
// no notch and none of the shipped Default (round 24's VM). It is a first
// start: the shipped Default, exactly, as with no file at all.
ShellRoot {
    id: root
    property int waits: 0

    // In place before LayoutService is first touched, so its first read
    // meets the installer's file.
    Process {
        id: seed
        running: true
        command: ["sh", "-c", "mkdir -p -- \"$1\" && printf '{\\n  \"configVersion\": 1,\\n  \"monitors\": {}\\n}\\n' > \"$1/layout.json\"",
                  "sh", Paths.configDir]
        onExited: code => {
            T.eq(code, 0, "the installer's layout.json is in place")
            settled.start()
        }
    }

    Timer {
        id: settled
        interval: 20
        repeat: true
        onTriggered: {
            root.waits += 1
            const there = LayoutService.loaded && SettingsService.loaded && LayoutService.stateSettled
                && !LayoutService.builtinApplying.length
            if (!there && root.waits < 250) return
            stop()
            T.ok(there, "the layout, the settings and the profile in use are settled")
            T.eq(LayoutService.layoutWasEmpty, true, "the installer's file is no layout of the user's")
            T.eq(LayoutService.readOnly, false, "and nothing to be careful about")
            const home = LayoutService.activeProfile
            T.eq(home, "default", "the first start is in Default")
            T.eq(LayoutService.builtinOf(home), "default", "adopted as the shipped one")
            const shipped = LayoutService.builtinProfiles["default"]
            const desktop = L.desktopOf(LayoutService.config, home)
            T.ok(shipped !== undefined, "the shipped Default was read")
            if (shipped !== undefined) {
                T.eq([desktop.desktopMode, desktop.bar, desktop.quick],
                     [shipped.desktop.desktopMode, shipped.desktop.bar, shipped.desktop.quick],
                     "with the shipped desktop")
                T.eq(SettingsService.value("appearance.accent"), shipped.settings.appearance.accent,
                     "and its shipped setup")
            }
            T.eq(desktop.desktopMode, "notch", "the notch, not \"none\"")
            T.finish("FreshInstallTest")
        }
    }
}
