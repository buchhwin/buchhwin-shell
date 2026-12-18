import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import qs.shell.components
import "Harness.js" as T
import "../../services/dashboard/NotesLogic.js" as Logic

// The notes file's read and save rules. A file that is there but cannot be read (here a
// directory in its place, which root cannot read either) is never written over, typed into
// or saved. A missing file is an empty note: typing saves it after the pause, as the user's
// alone (0600). A second reader takes what is there, and a load() while its field holds
// unsaved typing keeps the typing.
ShellRoot {
    id: root
    readonly property string path: Paths.stateDir + "/notes.txt"
    property int step: 0
    property int waits: 0
    property var notes: null
    property var editor: null
    property var other: null
    property var otherEditor: null

    Component { id: editorMaker; TextEdit {} }
    Component { id: notesMaker; NotesFile {} }
    function make(into) {
        const editor = editorMaker.createObject(root.box)
        return { editor: editor, notes: notesMaker.createObject(root, { editor: editor }) }
    }
    property Item box: Item {}

    Process {
        id: sh
        property string out: ""
        property bool done: false
        stdout: StdioCollector { onStreamFinished: sh.out = text.trim() }
        onExited: done = true
    }
    function run(script) {
        sh.done = false
        sh.out = ""
        sh.command = ["sh", "-c", script, "sh", root.path]
        sh.running = true
    }

    Component.onCompleted: run('mkdir -p -- "$1"')
    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            if (++root.waits > 200) { T.ok(false, "step " + root.step + " timed out"); T.finish("NotesFileTest"); running = false; return }
            switch (root.step) {
            case 0: {
                if (!sh.done) return
                const made = root.make()
                root.notes = made.notes
                root.editor = made.editor
                root.notes.load()
                break
            }
            case 1:
                if (!root.notes.unreadable) return
                T.ok(!root.notes.read, "a file that cannot be read is not read")
                root.editor.text = "over it"
                root.notes.save()
                root.waits = 0
                break
            case 2:
                // Given time for a write that should not come.
                if (root.waits < Math.ceil(Logic.SAVE_DELAY_MS / 50) + 4) return
                run('test -d "$1" && echo dir')
                break
            case 3:
                if (!sh.done) return
                T.eq(sh.out, "dir", "and nothing is written over it, typed or saved")
                root.notes.destroy()
                root.editor.destroy()
                run('rmdir -- "$1"')
                break
            case 4: {
                if (!sh.done) return
                const made = root.make()
                root.notes = made.notes
                root.editor = made.editor
                root.notes.load()
                break
            }
            case 5:
                if (!root.notes.read) return
                T.ok(!root.notes.unreadable, "a missing file is an empty note, not an unreadable one")
                T.eq(root.editor.text, "", "with nothing in it")
                root.editor.text = "first line"
                root.waits = 0
                break
            case 6:
                if (root.notes.savedText !== "first line\n") return
                root.waits = 0
                break
            case 7:
                // The chmod runs on its own after the save.
                if (root.waits % 4 !== 1) return
                run('cat -- "$1"; stat -c %a -- "$1"')
                break
            case 8:
                if (!sh.done) return
                if (sh.out !== "first line\n600" && root.waits < 60) { root.step = 7; return }
                T.eq(sh.out, "first line\n600", "the pause saved the typing, as the user's alone")
                const made = root.make()
                root.other = made.notes
                root.otherEditor = made.editor
                root.other.load()
                break
            case 9:
                if (!root.other.read) return
                T.eq(root.otherEditor.text, "first line", "a second reader takes what is there, without the newline")
                root.otherEditor.text = "still typing"
                run('printf "from outside\\n" > "$1"')
                break
            case 10:
                if (!sh.done) return
                root.other.load()
                root.waits = 0
                break
            case 11:
                if (root.waits < 6) return
                T.eq(root.otherEditor.text, "still typing", "a load over unsaved typing keeps the typing")
                root.notes.load()
                root.waits = 0
                break
            case 12:
                if (root.editor.text !== "from outside" && root.waits < 40) return
                T.eq(root.editor.text, "from outside", "a field with nothing unsaved takes the file again")
                T.finish("NotesFileTest")
                running = false
                return
            }
            root.step += 1
        }
    }
}
