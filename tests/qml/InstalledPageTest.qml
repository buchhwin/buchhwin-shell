import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../shell/settings/pages"

// Settings > Installed with a list handed to the service, in a window that
// is never shown, so PageActivity never starts the helper: no pacman, no
// Flatpak. The rows, their second line, the filter, the console switch and
// what an armed Uninstall says.
ShellRoot {
    id: root

    FloatingWindow {
        id: win
        implicitWidth: 900
        implicitHeight: 1400
        visible: false
        Loader { id: loader; width: 860; active: false; sourceComponent: InstalledPage {} }
    }

    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i], pred, out)
        return out
    }
    function rows() { return walk(loader.item, item => item.app !== undefined && item.subtitle !== undefined && item.modelData !== undefined, []) }
    function buttons(under, text) { return walk(under, item => item.confirmText !== undefined && item.text === text, []) }
    function toggle() { return walk(loader.item, item => item.toggled !== undefined && item.checked !== undefined, [])[0] || null }
    function field() { return walk(loader.item, item => item.placeholder !== undefined && item.text !== undefined && item.edited !== undefined, [])[0] || null }

    readonly property var apps: [
        { id: "kitty", name: "kitty", source: "pacman", "package": "kitty", version: "0.50.0-1", size: 85280686, requiredBy: ["kitty-terminfo"], web: false, console: false, shortcut: false, icon: "" },
        { id: "brave-browser", name: "Brave", source: "aur", "package": "brave-bin", version: "1:1.99.57-1", size: 504197284, requiredBy: [], web: false, console: false, shortcut: false, icon: "" },
        { id: "brave-abc-Default", name: "Outlook (PWA)", source: "web", "package": "brave", version: "", size: 0, requiredBy: [], web: true, console: false, shortcut: true, icon: "" },
        { id: "pkg:htop", name: "htop", source: "pacman", "package": "htop", version: "3.4.1-1", size: 480000, requiredBy: [], web: false, console: true, shortcut: false, icon: "" }
    ]

    Timer {
        interval: 50; running: true
        onTriggered: {
            InstalledService.apps = root.apps
            InstalledService.tools = { pacman: true, flatpak: true, rpm: false }
            InstalledService.known = true
            loader.active = true
            check.start()
        }
    }
    Timer {
        id: check; interval: 100
        onTriggered: {
            T.ok(!InstalledService.loading, "the page never asked the helper: its window is not shown")
            const page = loader.item
            T.eq(page.visibleIds, ["kitty", "brave-browser", "brave-abc-Default"], "the rows in the service's order, console programs off")
            const shown = root.rows()
            T.eq(shown.map(row => row.title), ["kitty", "Brave", "Outlook (PWA)"], "one row per program")
            const kitty = shown[0]
            T.ok(kitty.subtitle.indexOf("pacman") === 0 && kitty.subtitle.indexOf("81 MiB") > 0, "the second line says the source and the size: " + kitty.subtitle)
            T.eq(shown[2].subtitle, "Web app in Brave", "a web app names its browser")
            const uninstall = root.buttons(kitty, "Uninstall")[0]
            T.ok(uninstall !== undefined, "every row has an Uninstall")
            T.eq(uninstall.confirmText, "Uninstall?", "which asks with its verb")
            T.ok(!uninstall.enabledState, "and is off outside the real session")
            uninstall.armed = true
            T.eq(kitty.subtitle, "Needed by kitty-terminfo", "an armed row says what else needs the package")
            uninstall.armed = false
            T.ok(kitty.subtitle.indexOf("pacman") === 0, "and goes back to its source")

            root.toggle().toggled(true)
            T.eq(page.visibleIds, ["kitty", "brave-browser", "brave-abc-Default", "pkg:htop"], "the console switch adds the console programs")
            T.eq(root.rows().length, 4, "with a row each")
            T.eq(root.buttons(root.rows()[3], "Open").filter(button => button.visible).length, 0, "a console program has no launcher entry to open")

            root.field().text = "bra"
            T.eq(page.visibleIds, ["brave-browser", "brave-abc-Default"], "the filter leaves the names and packages that match")
            T.eq(root.rows().map(row => row.title), ["Brave", "Outlook (PWA)"], "and the rows follow")
            root.field().text = "nothing like this"
            T.eq(root.rows().length, 0, "no match, no rows")
            // An app menu's Uninstall … opens the page with the app's name
            // (SettingsPanel hands it to filterBy): in the field, seen.
            page.filterBy("Kitty")
            T.eq([root.field().text, page.visibleIds], ["Kitty", ["kitty"]], "a filter from outside is the field's text")
            page.filterBy(undefined)
            T.eq(root.field().text, "", "and nothing clears it")

            InstalledService.apps = []
            InstalledService.known = true
            T.eq(root.rows().length, 0, "an empty list has no rows")
            T.finish("InstalledPageTest")
        }
    }
}
