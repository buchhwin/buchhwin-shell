import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// A fresh install as install.sh left it until round 24: no settings.json and
// a layout.json with nothing in it but `{"configVersion": 1, "monitors": {}}`.
// That file was taken for a layout of the user's, and the first login on a
// fresh Fedora had no bar, no notch and none of the shipped setup (round 24's
// VM). It is a first start: the shipped setup, exactly, as with no file at
// all - the shipped tiles, cards, notch, dock and lock screen, and the
// settings a first start sets (LayoutLogic.FIRST_START_SETTINGS).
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
            const there = LayoutService.loaded && SettingsService.loaded && LayoutService.freshDecided
                && SettingsService.value("dock.enabled") === true
            if (!there && root.waits < 250) return
            stop()
            T.ok(there, "the layout and the settings are in, and the first start decided")
            T.eq(LayoutService.layoutWasEmpty, true, "the installer's file is no layout of the user's")
            T.eq(LayoutService.readOnly, false, "and nothing to be careful about")
            T.eq(LayoutService.freshLayout, true, "a first start")
            const config = LayoutService.config
            T.eq([L.quickTypes(config.quick), config.quick.quick.map(pill => [pill.items[0].w, pill.items[0].h])],
                 [["wifi", "dnd", "bluetooth", "battery", "audio", "brightness", "media"],
                  [[1, 2], [1, 2], [1, 2], [1, 2], [2, 2], [2, 2], [2, 2]]], "the shipped tiles, at their sizes")
            T.eq([L.dashboardTypes(config.dashboard), config.dashboard.dashboard.map(pill => pill.items[0].h)],
                 [["calendar", "notes", "events"], [5, 3, 2]], "the shipped cards")
            T.eq([L.notchItems(config.notch, "collapsed").map(item => item.type), config.dock.pins,
                  L.lockTypes(config.lock), config.lock.lock.map(pill => [pill.items[0].w, pill.items[0].h])],
                 [["clock"], ["@files", "@terminal", "@browser"], ["clock", "date"], [[2, 5], [2, 1]]],
                 "the shipped notch, dock and lock screen")
            T.eq(Object.keys(L.FIRST_START_SETTINGS).filter(path => SettingsService.value(path) !== L.FIRST_START_SETTINGS[path]),
                 [], "and the shipped setup's settings")
            T.eq(config.configVersion, 5, "a v5 layout")
            T.finish("FreshInstallTest")
        }
    }
}
