import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/notch/ChecklistLogic.js" as Checklist
import "../../shell/notch"

// The open notch's Timer and Notes pages built offline, with a stand-in notch, in the
// runner's sandboxed state directory. The timer's field starts what it says (minutes, or
// m:ss), ends empty and refuses what is no time; the checklist is never written over when
// its file is there but unreadable, and its first save makes the file the user's alone.
ShellRoot {
    id: root
    readonly property string listPath: Paths.stateDir + "/checklist.json"
    readonly property var stand: ({ contentShown: true })
    property int step: 0
    property int waited: 0

    FloatingWindow {
        implicitWidth: 700
        implicitHeight: 400
        visible: true
        Loader { id: timerPage; active: false; width: 640; height: 300; sourceComponent: NotchPageTimer { notch: root.stand } }
        Loader { id: notesPage; active: false; width: 640; height: 300; sourceComponent: NotchPageNotes { notch: root.stand } }
    }

    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i], pred, out)
        return out
    }

    Process {
        id: shell
        property string output: ""
        stdout: StdioCollector { onStreamFinished: shell.output = text }
        onExited: tick.start()
    }
    function run(script) {
        tick.stop()
        shell.output = ""
        shell.command = ["sh", "-c", script, "sh", root.listPath]
        shell.running = true
    }

    Timer { id: tick; interval: 50; repeat: true; running: true; onTriggered: root.advance() }
    function waitFor(ready, what) {
        if (ready) { waited = 0; return true }
        waited += 1
        if (waited > 80) { T.ok(false, "timed out waiting for " + what); tick.stop(); T.finish("NotchPagesTest") }
        return false
    }

    function advance() {
        if (step === 0) {
            if (!waitFor(SettingsService.loaded && TimerService.loaded, "the settings and the timer")) return
            TimerService.stop()
            timerPage.active = true
            const page = timerPage.item
            const field = walk(page, item => item.hasOwnProperty("validator") && item.hasOwnProperty("echoMode"), [])[0]
            T.ok(field !== undefined, "the timer's field")
            field.forceActiveFocus()
            T.eq(page.typing, true, "the field has the keys: the page is typing")
            field.text = "7:30"
            page.takeField()
            T.eq([TimerService.running, TimerService.total, page.typing], [true, 450, false],
                 "m:ss starts that long, and the field gives the keys back")
            field.forceActiveFocus()
            field.text = "25"
            page.takeField()
            T.eq(TimerService.total, 1500, "minutes alone, in place of the running one")
            field.forceActiveFocus()
            field.text = "9:75"
            page.takeField()
            T.eq([TimerService.total, page.typing], [1500, true], "what is no time is refused and starts nothing; the field stays")
            field.text = ""
            page.takeField()
            T.eq([TimerService.total, page.typing], [1500, false], "an empty field just ends")
            TimerService.stop()
            timerPage.active = false
            // A checklist file that is there but cannot be read.
            step = 1
            run("rm -f \"$1\" && mkdir -p \"${1%/*}\" && printf '{\"items\":[{\"text\":\"kept\",\"done\":false}]}\\n' > \"$1\" && chmod 000 \"$1\"")
        } else if (step === 1) {
            step = 2
            notesPage.active = true
        } else if (step === 2) {
            const page = notesPage.item
            if (!waitFor(page.listUnreadable || page.listRead, "the checklist's read")) return
            T.eq([page.listUnreadable, page.listRead], [true, false], "an unreadable file is not taken for an empty list")
            page.keep(Checklist.added(page.items, "Milk"))
            T.eq(page.items, [], "and nothing is kept over it")
            notesPage.active = false
            step = 3
            run("chmod 600 \"$1\" && cat \"$1\" && rm -f \"$1\"")
        } else if (step === 3) {
            T.ok(shell.output.indexOf("kept") >= 0, "the file is as it was")
            step = 4
            notesPage.active = true
        } else if (step === 4) {
            const page = notesPage.item
            if (!waitFor(page.listRead, "the read of no file")) return
            T.eq([page.listUnreadable, page.items], [false, []], "no file yet: an empty list")
            page.keep(Checklist.added(page.items, "Milk"))
            T.eq(page.items.map(item => item.text), ["Milk"], "an item")
            step = 5
        } else if (step === 5) {
            if (!waitFor(notesPage.item.listPrivate, "the first save")) return
            step = 6
            // The chmod is detached: a moment for it.
            run("sleep 0.3; stat -c %a \"$1\"; cat \"$1\"")
        } else if (step === 6) {
            const lines = shell.output.trim().split("\n")
            T.eq(lines[0], "600", "the file made by the first save is the user's alone")
            T.ok(lines.slice(1).join("\n").indexOf("Milk") >= 0, "and holds the item")
            notesPage.active = false
            tick.stop()
            T.finish("NotchPagesTest")
        }
    }
}
