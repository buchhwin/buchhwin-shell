import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T

// A settings.json that does not parse at the first read is copied aside to
// settings.json.bad before the first change is written over it. Here the copy
// cannot be made (a directory of that name holding one named settings.json,
// which cp cannot replace, for root too): the change stays live, but the
// unparsed file, the only copy, is not written over.
ShellRoot {
    id: root
    property int tries: 0
    readonly property string broken: "{ \"appearance\": { \"theme\": \"light\" "

    // In place before SettingsService is first touched.
    Process {
        id: seed
        running: true
        command: ["sh", "-c", "mkdir -p -- \"$1/settings.json.bad/settings.json\" && printf '%s' \"$2\" > \"$1/settings.json\"",
                  "sh", Paths.configDir, root.broken]
        onExited: start.start()
    }

    Timer {
        id: start
        interval: 50
        repeat: true
        onTriggered: {
            root.tries += 1
            if (!SettingsService.loaded && root.tries < 100) return
            stop()
            T.eq([SettingsService.loaded, SettingsService.defaultsOnly], [true, true], "the unparsed file leaves the defaults")
            T.eq(SettingsService.set("wallpaper.intervalMinutes", 7), true, "a change is taken")
            T.eq(SettingsService.value("wallpaper.intervalMinutes"), 7, "and is live")
            settle.start()
        }
    }

    // Given time for the copy to fail and for a write that should not come.
    Timer {
        id: settle
        interval: 800
        onTriggered: {
            T.eq([SettingsService.readOnly, SettingsService.readOnlyReason], [true, SettingsService.noBackup],
                 "without its copy the file is not written over")
            T.eq(SettingsService.pendingText, "", "and nothing is queued for it")
            file.reload()
            T.eq(file.text(), root.broken, "the unparsed file is still the user's")
            T.finish("SettingsBackup")
        }
    }

    FileView {
        id: file
        path: Paths.configDir + "/settings.json"
        blockLoading: true
        printErrors: false
    }
}
