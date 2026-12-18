import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "../../services/dashboard/NotesLogic.js" as Logic

// One plain notes file shared by the dashboard card and the notch's Notes page, saved shortly after
// typing stops. The first `load()` switches `preload` on (a FileView that never read ignores reload());
// later loads skip a field still holding newer typing. NotesLogic has the rules.
Scope {
    id: root
    // A TextEdit or anything with `text`.
    required property Item editor
    // What the file held at the last read or write, newline and all.
    property string savedText: ""
    property bool read: false
    // A file that is there but unreadable is not written over.
    property bool unreadable: false
    // Made the user's alone once, at this view's first save: an atomic write keeps the mode of
    // the file it replaces, so only the one that makes it (or a file left at another mode) needs
    // the chmod, not every save after a typing pause.
    property bool madePrivate: false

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
        // Missing is an empty note; any other failure leaves the file alone.
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) root.read = true
            else root.unreadable = true
        }
        onSaved: if (!root.madePrivate) {
            root.madePrivate = true
            Quickshell.execDetached(["chmod", "600", "--", file.path])
        }
    }
}
