import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// A layout.json that is there but cannot be read is not a fresh layout. Here
// it is a directory in the file's place, which root cannot read either (a
// mode-000 file would be read by a test run as root). LayoutService comes up
// read-only and says why, takes no edit and writes nothing over it; once the
// file can be read, the watch reads it and the layout is editable again. One
// that turns unreadable later (a pipe in its place, as a mode or owner change
// would) is refused the same way, and its text read again ends it.
ShellRoot {
    id: root
    property int tries: 0

    // In place before LayoutService is first touched, so its first read
    // meets the directory.
    Process {
        id: seed
        running: true
        command: ["mkdir", "-p", "--", Paths.configDir + "/layout.json"]
        onExited: unreadable.start()
    }

    Timer {
        id: unreadable
        interval: 50
        repeat: true
        onTriggered: {
            root.tries += 1
            if (!LayoutService.loaded && root.tries < 100) return
            stop()
            T.eq(LayoutService.loaded, true, "the service gives up on the file and runs")
            T.eq(LayoutService.readOnly, true, "read-only, as a file from a newer version is")
            T.ok(LayoutService.readOnlyReason.indexOf("layout.json cannot be read") === 0,
                 "and says why (" + LayoutService.readOnlyReason + ")")
            T.eq(LayoutService.layoutWasEmpty, false, "a file that is there is not a missing one")
            T.eq(LayoutService.dockPin("firefox.desktop"), false, "an edit is refused")
            T.eq(LayoutService.pendingText, "", "and nothing is queued for the file")
            untouched.start()
        }
    }

    // Given time for a write that should not come.
    Timer {
        id: untouched
        interval: 300
        onTriggered: stillDirectory.running = true
    }
    Process {
        id: stillDirectory
        command: ["test", "-d", Paths.configDir + "/layout.json"]
        onExited: code => {
            T.eq(code, 0, "what could not be read is still there as it was")
            readable.running = true
        }
    }

    // The user puts it right: a file again, written from outside by an editor
    // that empties it first. That empty read is no layout to take: the service
    // stays read-only, and the one-shots write nothing over the fix.
    Process {
        id: readable
        command: ["sh", "-c", "rmdir -- \"$1\" && : > \"$1\"", "sh", Paths.configDir + "/layout.json"]
        // Read for certain, as the watch would, not only if the watch was quick.
        onExited: { LayoutService.reread(); emptied.start() }
    }
    Timer {
        id: emptied
        interval: 300
        onTriggered: {
            T.eq([LayoutService.readOnly, LayoutService.pendingText], [true, ""], "an emptied file keeps the layout read-only, nothing queued")
            filled.running = true
        }
    }
    Process {
        id: filled
        command: ["sh", "-c", "printf '%s\\n' \"$2\" > \"$1\"", "sh",
                  Paths.configDir + "/layout.json", JSON.stringify(L.sanitize({}))]
        onExited: { root.tries = 0; reread.start() }
    }
    Timer {
        id: reread
        interval: 100
        repeat: true
        onTriggered: {
            root.tries += 1
            if (LayoutService.readOnly && root.tries < 50) return
            stop()
            T.eq([LayoutService.readOnly, LayoutService.readOnlyReason], [false, ""],
                 "the watch reads the file once it can be read, and the layout can be changed again")
            T.eq(LayoutService.dockPin("firefox.desktop"), true, "an edit after that is taken")
            root.tries = 0
            written.start()
        }
    }

    // The edit's write lands, then the file turns unreadable.
    property string heldText: ""
    Timer {
        id: written
        interval: 100
        repeat: true
        onTriggered: {
            root.tries += 1
            if (LayoutService.fileText.indexOf("firefox") < 0 && root.tries < 50) return
            stop()
            root.heldText = LayoutService.fileText
            piped.running = true
        }
    }
    Process {
        id: piped
        command: ["sh", "-c", "rm -- \"$1\" && mkfifo -- \"$1\"", "sh", Paths.configDir + "/layout.json"]
        onExited: { root.tries = 0; refused.start() }
    }
    Timer {
        id: refused
        interval: 100
        repeat: true
        onTriggered: {
            root.tries += 1
            if (!LayoutService.readOnly && root.tries < 50) return
            stop()
            T.eq(LayoutService.readOnly, true, "a file unreadable after the first read is refused too")
            T.ok(LayoutService.readOnlyReason.indexOf("layout.json cannot be read") === 0,
                 "and says why (" + LayoutService.readOnlyReason + ")")
            T.ok(JSON.stringify(LayoutService.dockLayout).indexOf("firefox") >= 0, "the layout held stays")
            T.eq(LayoutService.dockUnpin("firefox.desktop"), false, "an edit is refused")
            T.eq(LayoutService.pendingText, "", "and nothing is queued for the file")
            restored.running = true
        }
    }
    // Put right with the very text it held, in one rename as an editor or the shell's own
    // atomic write does: a printf straight into the watched file could be read half written
    // (invalid JSON) under load, and that read rightly refuses writes again.
    Process {
        id: restored
        command: ["sh", "-c", "rm -- \"$1\" && printf '%s' \"$2\" > \"$1.tmp\" && mv -- \"$1.tmp\" \"$1\"", "sh",
                  Paths.configDir + "/layout.json", root.heldText]
        onExited: { root.tries = 0; readAgain.start() }
    }
    Timer {
        id: readAgain
        interval: 100
        repeat: true
        onTriggered: {
            root.tries += 1
            if (LayoutService.readOnly && root.tries < 50) return
            stop()
            T.eq([LayoutService.readOnly, LayoutService.readOnlyReason], [false, ""],
                 "read again with the text it held, the layout can be changed again")
            T.finish("LayoutUnreadable")
        }
    }
}
