.pragma library

// Settings > Installed (services/InstalledService.qml, shell/settings/pages/
// InstalledPage.qml): what the page says about a program and the command
// that removes one. The list itself comes from scripts/installed-apps.py:
// every program with a launcher entry, where it came from (`source`:
// pacman, aur, rpm, flatpak, web, other), the package or Flatpak id behind
// it, its version and size, and what else needs the package. Pure
// functions, unit tested (tests/qml/InstalledTest.qml).

// The uninstall runs as a user service of this name (launch-terminal.sh
// --unit), like the Updates page's upgrade: not a child of the shell, so a
// reload leaves pacman alone, and a shell started meanwhile can watch it.
var UNIT = "buchhwin-uninstall"

// What pacman and Flatpak allow as names: nothing else reaches a command.
var PACKAGE_NAME = /^[A-Za-z0-9@_+][A-Za-z0-9@._+-]*$/
var FLATPAK_ID = /^[A-Za-z0-9_][A-Za-z0-9_.-]*$/

// The browsers that write web apps, as their rows name them.
var BROWSER_NAMES = {
    "brave": "Brave", "brave-browser": "Brave", "brave-browser-stable": "Brave",
    "google-chrome": "Google Chrome", "google-chrome-stable": "Google Chrome",
    "chromium": "Chromium", "chromium-browser": "Chromium", "firefoxpwa": "Firefox"
}

// `package` is a reserved word to Qt 6.9's parser in QML files, so the
// field is read here and nowhere in QML.
function packageOf(app) {
    return String((app || {})["package"] || "")
}

function sourceOf(app) {
    return String((app || {}).source || "other")
}

// The tool that removes a package on this system (DistroService.packageTool:
// pacman, dnf, zypper or ""), and whether a source is a package of it.
function packaged(app) {
    const source = sourceOf(app)
    return source === "pacman" || source === "aur" || source === "rpm"
}

// "81 MiB", "1.1 GiB", "12 KiB"; "" for no size. Binary units, as pacman
// writes them (a Flatpak's decimal megabytes are turned into bytes first).
function sizeText(bytes) {
    const size = Number(bytes) || 0
    if (size <= 0) return ""
    const gib = 1024 * 1024 * 1024
    if (size >= gib) return (Math.round(size / gib * 10) / 10).toFixed(1) + " GiB"
    if (size >= 1024 * 1024) return Math.round(size / (1024 * 1024)) + " MiB"
    return Math.max(1, Math.round(size / 1024)) + " KiB"
}

// Where a program came from, in a word: "pacman", "AUR", the rpm tool's
// name, "Flatpak (system)", "Web app", "Shortcut", "Other".
function sourceLabel(app, tool) {
    const source = sourceOf(app)
    if (source === "pacman") return "pacman"
    if (source === "aur") return "AUR"
    if (source === "rpm") return tool === "dnf" || tool === "zypper" ? tool : "rpm"
    if (source === "flatpak") return "Flatpak" + (app.installation ? " (" + app.installation + ")" : "")
    if (source === "web") return "Web app"
    return app && app.shortcut && packageOf(app).length ? "Shortcut" : "Other"
}

// The row's second line: the source, the package it means, the version and
// the size, with dots between. A web app names its browser; a shortcut of
// the user's own names the program it runs; a program no package owns says
// so.
function subtitle(app, tool) {
    const source = sourceOf(app)
    const name = packageOf(app)
    if (source === "web")
        return "Web app" + (BROWSER_NAMES[name] ? " in " + BROWSER_NAMES[name] : "")
    if (source === "other")
        return app && app.shortcut && name.length ? "Shortcut · runs " + name : "Not from a package"
    const parts = [sourceLabel(app, tool)]
    if (name.length && name.toLowerCase() !== String(app.name || "").toLowerCase()) parts.push(name)
    if (app.version) parts.push(String(app.version))
    const size = sizeText(app.size)
    if (size.length) parts.push(size)
    return parts.join(" · ")
}

// What else needs the package, for the armed row: pacman refuses to remove
// a package another one depends on, and this says so before the terminal
// does. Five names, then "and N more".
function requiredByText(app) {
    const list = (app && Array.isArray(app.requiredBy) ? app.requiredBy : []).map(name => String(name)).filter(name => name.length)
    if (!list.length) return ""
    const shown = list.slice(0, 5)
    const rest = list.length - shown.length
    if (rest > 0) return "Needed by " + shown.join(", ") + " and " + rest + " more"
    if (shown.length === 1) return "Needed by " + shown[0]
    return "Needed by " + shown.slice(0, -1).join(", ") + " and " + shown[shown.length - 1]
}

// Whether the page can remove a program: a package with the tool that
// removes it, a Flatpak, or a web app (the helper deletes its entry).
function removable(app, tool) {
    const source = sourceOf(app)
    if (source === "web") return !app.console
    if (source === "flatpak") return FLATPAK_ID.test(packageOf(app))
    if (!packaged(app) || !PACKAGE_NAME.test(packageOf(app))) return false
    if (source === "rpm") return tool === "dnf" || tool === "zypper"
    return tool === "pacman"
}

// The words of the uninstall, without the terminal around them; null when
// there is nothing the page can run.
function removeWords(app, tool) {
    if (!removable(app, tool)) return null
    const source = sourceOf(app)
    const name = packageOf(app)
    if (source === "flatpak")
        return ["flatpak", "uninstall", app.installation === "user" ? "--user" : "--system", "-y", name]
    if (source === "web") return null
    if (tool === "pacman") return ["sudo", "pacman", "-Rns", name]
    return ["sudo", tool, "remove", name]
}

// The whole command for TerminalJob: the session's terminal
// (scripts/launch-terminal.sh) under a title that says what goes, kept open
// only when the command failed, as the Updates page's upgrade runs. A web
// app has no command here: scripts/installed-apps.py --remove-web deletes
// its entry.
function removeCommand(terminalScript, tool, app) {
    const words = removeWords(app, tool)
    if (!words) return null
    return [terminalScript, "--unit", UNIT, "--hold-on-error", "--title", "Uninstall " + String(app.name || packageOf(app)), "--"].concat(words)
}

// What the uninstall button's tip says: the command it runs, or why there
// is none.
function removeTip(app, tool) {
    const source = sourceOf(app)
    if (source === "web") return "Deletes the launcher entry; the site stays in the browser"
    const words = removeWords(app, tool)
    if (words) return "Runs " + words.join(" ") + " in a terminal window"
    if (source === "other" && app && app.shortcut && packageOf(app).length)
        return "A shortcut of yours that runs " + packageOf(app) + "; the program stays"
    if (source === "other") return "Not from a package: it goes the way it came"
    if (packaged(app)) return "Needs " + (source === "rpm" ? "dnf or zypper" : "pacman") + " to remove it"
    return "Cannot be removed from here"
}

// By name, case and accents aside, then by id, so two entries of one name
// keep their order. Compared by hand, not with localeCompare: Qt's ignores
// its options and falls back to the bytes under the C locale (CI), where
// every capital came before "bluez".
function sortKey(text) {
    return String(text || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
}
function compareText(a, b) {
    return a < b ? -1 : a > b ? 1 : 0
}
function sortApps(apps) {
    return (Array.isArray(apps) ? apps.slice() : []).sort((a, b) =>
        compareText(sortKey(a.name), sortKey(b.name)) || compareText(String(a.id || ""), String(b.id || "")))
}

// The rows a query leaves: every word of it in the name, the package or the
// source's label. Console programs only when asked for.
function filterApps(apps, query, console, tool) {
    const words = String(query || "").toLowerCase().split(/\s+/).filter(word => word.length > 0)
    return (Array.isArray(apps) ? apps : []).filter(app => {
        if (!app || (app.console && !console)) return false
        if (!words.length) return true
        const haystack = (String(app.name || "") + " " + packageOf(app) + " " + sourceLabel(app, tool)).toLowerCase()
        return words.every(word => haystack.indexOf(word) >= 0)
    })
}

// How many of each source: { pacman, aur, rpm, flatpak, web, other, console }.
function counts(apps) {
    const result = { pacman: 0, aur: 0, rpm: 0, flatpak: 0, web: 0, other: 0, console: 0 }
    for (const app of Array.isArray(apps) ? apps : []) {
        if (!app) continue
        const source = sourceOf(app)
        result[result[source] === undefined ? "other" : source] += 1
        if (app.console) result.console += 1
    }
    return result
}

// The page's first line: "77 programs: 51 from pacman, 10 from the AUR, 8
// Flatpaks, 3 web apps and 5 others".
function summary(apps, tool) {
    const total = (Array.isArray(apps) ? apps : []).filter(app => app).length
    if (!total) return "No programs found"
    const tally = counts(apps)
    const parts = []
    if (tally.pacman) parts.push(tally.pacman + " from pacman")
    if (tally.aur) parts.push(tally.aur + " from the AUR")
    if (tally.rpm) parts.push(tally.rpm + " from " + (tool === "dnf" || tool === "zypper" ? tool : "rpm"))
    if (tally.flatpak) parts.push(tally.flatpak + (tally.flatpak === 1 ? " Flatpak" : " Flatpaks"))
    if (tally.web) parts.push(tally.web + (tally.web === 1 ? " web app" : " web apps"))
    if (tally.other) parts.push(tally.other + (tally.other === 1 ? " other" : " others"))
    const head = total + (total === 1 ? " program" : " programs")
    if (!parts.length) return head
    const list = parts.length === 1 ? parts[0] : parts.slice(0, -1).join(", ") + " and " + parts[parts.length - 1]
    return head + ": " + list
}

// The helper's answer, taken apart safely: { apps, tools, error }.
function parseListing(text) {
    const result = { apps: [], tools: {}, error: "" }
    let data = null
    try { data = JSON.parse(String(text || "")) } catch (error) { data = null }
    if (!data || typeof data !== "object") {
        result.error = "The installed programs could not be read"
        return result
    }
    if (data.error) result.error = String(data.error)
    if (Array.isArray(data.apps)) result.apps = sortApps(data.apps.filter(app => app && typeof app === "object" && String(app.id || "").length))
    if (data.tools && typeof data.tools === "object") result.tools = data.tools
    return result
}

// The apps by id, for rows that have only their id.
function byId(apps) {
    const map = {}
    for (const app of Array.isArray(apps) ? apps : []) if (app && app.id) map[app.id] = app
    return map
}
