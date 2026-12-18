import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/launcher/ConvertLogic.js" as C

// LauncherService with its sources wired in: "$ command" is a prefix of its
// own (not a mode), a plain query asks every source without a TypeError while
// no compositor is there, and "= 10 km to mi" reaches qalc and comes back as a
// row once typing settles, with qalc's settings in the shell's cache folder
// (the sandbox's here). Without qalc the last part is skipped and named so.
ShellRoot {
    id: root

    Component.onCompleted: {
        T.eq(LauncherService.modeFor("$ htop").id, "run", "$ is the run prefix")
        T.ok(LauncherService.modes.every(mode => mode.id !== "run"), "and no mode of the switch")
        T.eq(LauncherService.modeFor("htop").id, "apps", "without it, apps as before")
        T.eq([LauncherService.modeFor("$100 to eur").id, LauncherService.modeFor("$ 100 to eur").id,
              LauncherService.modeFor("$7z x a.zip").id], ["apps", "run", "run"],
             "a dollar amount to convert is no command; a space or anything else after the $ is")
        const run = LauncherService.results("$ htop")
        T.eq(run.map(entry => [entry.kind, entry.key, entry.title]), [["run", "run", "Run htop"]], "one row for the command")
        T.ok(typeof run[0].alternate === "function", "with a terminal as the alternate")
        T.eq(LauncherService.results("$"), [], "nothing typed after it: no row")
        T.eq(JSON.parse(LauncherService.describe("$ make")), [{ kind: "run", key: "run", title: "Run make",
             subtitle: "Enter runs it · Ctrl+Enter in a terminal" }], "the IPC view of it")
        // Every source of the plain search, with nothing to find.
        T.ok(Array.isArray(LauncherService.results("zzqx")), "a plain query asks every source")
        T.eq(LauncherService.results("= 12 * (3 + 4)").map(entry => entry.title), ["84"], "the calculator as before")
        T.eq(LauncherService.results("= 10 km to mi"), [], "a conversion is not there at once")
        LauncherService.checkQalc()
        // qalc's first start in an empty cache, the typing debounce and the parse take
        // their time under the suite's parallel load: polled, not one fixed wait.
        T.waitUntil(root, () => LauncherService.qalcMissing || LauncherService.results("= 10 km to mi").length === 1,
                    8000, () => root.checkConversion())
    }

    function checkConversion() {
        if (LauncherService.qalcMissing) {
            T.skip("LauncherRunTest", "qalc conversions (qalc not installed; package libqalculate)")
        } else {
            const rows = LauncherService.results("= 10 km to mi")
            T.eq(rows.map(entry => [entry.kind, entry.key, entry.title]), [["calculator", "convert", "6.21371 mi"]],
                 "qalc's answer, once the typing has settled, rounded to read")
            T.ok(rows.length === 1 && rows[0].subtitle.indexOf("10 kilometers") === 0, "read as it was meant")
            T.ok(rows.length === 1 && rows[0].subtitle.indexOf("6.213711922 mi") > 0, "the full answer in the second line")
            T.eq(LauncherService.results("10 km to mi")[0].key, "convert", "and first in the plain search")
        }
        LauncherService.windowList = []
        LauncherService.fileQuery = "rechnung"
        LauncherService.fileResults = [{ kind: "file", key: "file:/x", title: "x" }]
        LauncherService.launcherClosed()
        T.eq(LauncherService.convertAnswers, {}, "closing the launcher forgets the answers")
        T.eq(LauncherService.recentPath, "", "and lets the recent files go")
        T.eq([LauncherService.windowList, LauncherService.fileQuery, LauncherService.fileResults, LauncherService.fileSearching],
             [null, "", [], false], "the windows taken for the search and the file query too, so the same query searches again")
        if (LauncherService.qalcMissing) {
            T.finish("LauncherRunTest")
            return
        }
        // A run the close overtakes: its answer comes for no one.
        LauncherService.queueConversion(C.parse("20 C in F"))
        LauncherService.startConversion()
        LauncherService.launcherClosed()
        overtaken.start()
    }

    // convertKill's 3 s: by then the overtaken run has answered or was stopped,
    // so an answer it still wrote would be there.
    Timer {
        id: overtaken
        interval: 3300
        onTriggered: {
            T.eq(LauncherService.convertAnswers, {}, "a run still going at the close leaves no answer behind")
            T.finish("LauncherRunTest")
        }
    }
}
