.pragma library

// The launcher's file search ("/" mode) over plocate's index: what it asks
// and what it keeps of the answer. Unit tested (tests/qml/LauncherTest.qml).

// How many matches plocate hands over, and how many rows the launcher shows.
var LIMIT = 5000
var SHOWN = 50

// The home folder is a pattern of its own: plocate ANDs its patterns from the index, while `-l` stops
// at the limit over the whole database, so with the query alone /usr, /opt and hidden folders used the
// limit up. Hidden folders still count against it and come first (path order, "." before letters),
// hence 5000 (about 0.5 MB, no slower); a regex skipping them would scan the whole database. `paths`
// leaves them out.
function command(home, query) {
    return ["plocate", "-i", "-l", String(LIMIT), "--", String(home) + "/", String(query)]
}

// The paths worth a row: under the home folder, nothing hidden on the way.
function paths(text, home, limit) {
    const prefix = String(home) + "/"
    return String(text || "").split("\n")
        .filter(path => path.startsWith(prefix) && !path.slice(prefix.length).split("/").some(part => !part.length || part.startsWith(".")))
        .slice(0, limit === undefined ? SHOWN : limit)
}

// Whether the index holds paths under the home folder (`plocate -c`, which
// exits 1 and prints 0 when there are none): 1 or 0, -1 when it did not answer.
// Counting stops at the first (-l 1); the whole count read the whole index.
function indexCommand(home) {
    return ["plocate", "-c", "-l", "1", "--", String(home) + "/"]
}

function count(text) {
    const value = String(text || "").trim()
    return /^\d+$/.test(value) ? Number(value) : -1
}
