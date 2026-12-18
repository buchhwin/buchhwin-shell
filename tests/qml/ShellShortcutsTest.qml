import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/shortcuts/ShellShortcuts.js" as S

ShellRoot {
    Component.onCompleted: {
        T.eq([S.nameOf("launcher toggle"), S.nameOf(" recording  toggle region "), S.nameOf("workspaces switchTo 3")],
             ["launcher.toggle", "recording.toggle.region", "workspaces.switchTo.3"], "an action as a shortcut name")
        T.eq(S.parse("workspaces.switchTo.3"), { target: "workspaces", fn: "switchTo", args: [3] }, "a number is an int argument")
        T.eq(S.parse("recording.toggle.region"), { target: "recording", fn: "toggle", args: ["region"] }, "a word stays a word")
        T.eq([S.parse("launcher"), S.parse("")], [null, null], "a name without a function is none")
        T.eq([S.onRelease("switcher.confirm"), S.onRelease("switcher.next")], [true, false], "only the confirm acts on release")
        T.eq([S.runsOn("launcher.toggle", true), S.runsOn("launcher.toggle", false),
              S.runsOn("switcher.confirm", true), S.runsOn("switcher.confirm", false)],
             [true, false, false, true], "a key acts on press, the confirm on release")
        T.eq(S.names().length, 57, "36 shell actions, 3 swipes and 2 x 9 workspace keys")
        // No start menu action: no key, no IPC.
        T.ok(S.names().every(name => name.indexOf("startMenu.") !== 0), "no start menu action")
        T.ok(S.names().indexOf("brightness.up") >= 0 && S.names().indexOf("brightness.down") >= 0, "the brightness keys")
        T.ok(["audio.up", "audio.down", "audio.mute", "audio.micMute"].every(name => S.names().indexOf(name) >= 0), "the volume keys")
        T.ok(["media.toggle", "media.next", "media.previous"].every(name => S.names().indexOf(name) >= 0),
             "the media keys, for the player the shell shows")
        T.ok(["gestures.overview", "gestures.launcher", "gestures.closePanel"].every(name => S.names().indexOf(name) >= 0
                 && S.runsOn(name, true) && S.runsOn(name, false)), "the swipes, on either event")
        T.ok(S.names().indexOf("power.lidClosed") < 0, "the lid switches stay on exec")
        T.eq(S.names().filter((name, i, all) => all.indexOf(name) !== i), [], "no name twice")
        T.ok(S.names().indexOf("audio.talk") < 0, "no push to talk")
        T.finish("ShellShortcutsTest")
    }
}
