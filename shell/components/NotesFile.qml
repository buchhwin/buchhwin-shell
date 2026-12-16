import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "../../services/dashboard/NotesLogic.js" as Logic

// The notes file behind a text field (round 26: the dashboard's notes card
// and the open notch's Notes page show the same note): one plain text file
// in the state directory (notes.txt, the user's alone), saved a moment after
// the typing stops and at once on `save()` - a card's dashboard closing, a
// page turned away. `load()` reads it, the first time by switching
// `preload` on (a FileView that never read does nothing on reload(),
// pitfall 34) and later again unless the field still holds typing of its
// own, which is newer - so a note changed elsewhere meanwhile is the one
// shown. NotesLogic has the rules.
Scope {
    id: root
    // The field it fills and saves: a TextEdit or anything with `text`.
    required property Item editor
    // What the file held at the last read or write, newline and all.
    property string savedText: ""
    property bool read: false
    // A file that is there and cannot be read is not written over.
    property bool unreadable: false

    function save() {
        saveTimer.stop()
        if (unreadable || !Logic.needsSave(editor.text, savedText, read)) return
        savedText = Logic.toFile(editor.text)
        file.setText(savedText)
    }
    function load() {
        if (unreadable) return
        if (!read) file.preload = true
        else if (!Logic.needsSave(editor.text, savedText, read)) file.reload()
    }

    Connections {
        target: root.editor
        function onTextChanged() { if (root.read) saveTimer.restart() }
    }
    Timer { id: saveTimer; interval: Logic.SAVE_DELAY_MS; onTriggered: root.save() }

    FileView {
        id: file
        path: Paths.stateDir + "/notes.txt"
        preload: false
        atomicWrites: true
        printErrors: false
        onLoaded: {
            const text = file.text()
            if (Logic.takesRead(root.editor.text, root.savedText, root.read)) {
                root.savedText = text
                if (root.editor.text !== Logic.fromFile(text)) root.editor.text = Logic.fromFile(text)
            }
            root.read = true
        }
        // Not there yet is an empty note; anything else is a file that is
        // there and is left alone (pitfall 132).
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) root.read = true
            else root.unreadable = true
        }
        onSaved: Quickshell.execDetached(["chmod", "600", "--", file.path])
    }
}
