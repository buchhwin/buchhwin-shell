import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/installed/InstalledLogic.js" as L

ShellRoot {
    Component.onCompleted: {
        const kitty = { id: "kitty", name: "kitty", source: "pacman", "package": "kitty", version: "0.50.0-1", size: 85280686, requiredBy: [], web: false, console: false, shortcut: false }
        const brave = { id: "brave-browser", name: "Brave", source: "aur", "package": "brave-bin", version: "1:1.99.57-1", size: 504197284, requiredBy: [], web: false, console: false, shortcut: false }
        const spotify = { id: "com.spotify.Client", name: "Spotify", source: "flatpak", "package": "com.spotify.Client", version: "1.2.95", size: 14100000, installation: "system", requiredBy: [], web: false, console: false, shortcut: false }
        const userApp = { id: "org.user.App", name: "User App", source: "flatpak", "package": "org.user.App", version: "2.0", size: 0, installation: "user", requiredBy: [], web: false, console: false, shortcut: false }
        const outlook = { id: "brave-abc-Default", name: "Outlook (PWA)", source: "web", "package": "brave", version: "", size: 0, requiredBy: [], web: true, console: false, shortcut: true }
        const citrix = { id: "Citrix Pooltest", name: "Pooltest", source: "other", "package": "icaclient", version: "26.04-1", size: 761507348, requiredBy: [], web: false, console: false, shortcut: true }
        const appImage = { id: "foo", name: "Foo", source: "other", "package": "", version: "", size: 0, requiredBy: [], web: false, console: false, shortcut: true }
        const htop = { id: "pkg:htop", name: "htop", source: "pacman", "package": "htop", version: "3.4.1-1", size: 480000, requiredBy: [], web: false, console: true, shortcut: false }
        const python = { id: "pkg:python", name: "python", source: "pacman", "package": "python", version: "3.14.10-1", size: 100 * 1024 * 1024,
                         requiredBy: ["a", "b", "c", "d", "e", "f", "g"], web: false, console: true, shortcut: false }
        const bluez = { id: "pkg:bluez", name: "bluez", source: "pacman", "package": "bluez", version: "5.84-1", size: 5 * 1024 * 1024, requiredBy: ["bluez-qt"], web: false, console: true, shortcut: false }
        const zed = { id: "zed", name: "Zed", source: "rpm", "package": "zed", version: "0.1-1", size: 2 * 1024 * 1024 * 1024, requiredBy: [], web: false, console: false, shortcut: false }

        // ---- the uninstall command ----------------------------------------
        T.eq(L.removeCommand("/s/launch-terminal.sh", "pacman", kitty),
             ["/s/launch-terminal.sh", "--unit", "buchhwin-uninstall", "--hold-on-error", "--title", "Uninstall kitty", "--", "sudo", "pacman", "-Rns", "kitty"],
             "a pacman package goes with sudo pacman -Rns in the session's terminal")
        T.eq(L.removeCommand("/s/launch-terminal.sh", "pacman", brave).slice(7), ["sudo", "pacman", "-Rns", "brave-bin"],
             "an AUR package is a pacman package too, by its package name")
        T.eq(L.removeCommand("/s/launch-terminal.sh", "pacman", spotify).slice(5),
             ["Uninstall Spotify", "--", "flatpak", "uninstall", "--system", "-y", "com.spotify.Client"], "a system Flatpak")
        T.eq(L.removeCommand("/s/launch-terminal.sh", "", userApp).slice(7), ["flatpak", "uninstall", "--user", "-y", "org.user.App"],
             "a user Flatpak, whatever the package tool")
        T.eq(L.removeCommand("/s/launch-terminal.sh", "dnf", zed).slice(7), ["sudo", "dnf", "remove", "zed"], "an rpm on Fedora")
        T.eq(L.removeCommand("/s/launch-terminal.sh", "zypper", zed).slice(7), ["sudo", "zypper", "remove", "zed"], "an rpm on openSUSE")
        T.eq([L.removeCommand("/s/launch-terminal.sh", "pacman", zed), L.removeCommand("/s/launch-terminal.sh", "dnf", kitty), L.removeCommand("/s/launch-terminal.sh", "", kitty)],
             [null, null, null], "a package of another system's tool has no command")
        T.eq(L.removeCommand("/s/launch-terminal.sh", "pacman", outlook), null, "a web app has no terminal command: the helper deletes its entry")
        T.eq([L.removeCommand("/s/launch-terminal.sh", "pacman", citrix), L.removeCommand("/s/launch-terminal.sh", "pacman", appImage)], [null, null],
             "a shortcut of the user's own and a program of no package have none")
        T.eq(L.removeCommand("/s/launch-terminal.sh", "pacman", { name: "x", source: "pacman", "package": "evil; rm -rf" }), null, "a name pacman would not take is refused")
        T.eq(L.removeCommand("/s/launch-terminal.sh", "pacman", { name: "x", source: "flatpak", "package": "bad id" }), null, "and so is a Flatpak id with a space")
        T.eq(L.removeCommand("/s/launch-terminal.sh", "pacman", htop), ["/s/launch-terminal.sh", "--unit", "buchhwin-uninstall", "--hold-on-error", "--title", "Uninstall htop", "--", "sudo", "pacman", "-Rns", "htop"],
             "a console program is a package like any other")
        T.eq([L.removable(kitty, "pacman"), L.removable(outlook, "pacman"), L.removable(spotify, ""), L.removable(citrix, "pacman"), L.removable(zed, "pacman"), L.removable(zed, "dnf")],
             [true, true, true, false, false, true], "what the page can remove")

        // ---- what a row says ----------------------------------------------
        T.eq(L.sizeText(85280686), "81 MiB", "size in MiB, as pacman writes it")
        T.eq([L.sizeText(480000), L.sizeText(2 * 1024 * 1024 * 1024), L.sizeText(1.15 * 1024 * 1024 * 1024), L.sizeText(0), L.sizeText(undefined), L.sizeText(10)],
             ["469 KiB", "2.0 GiB", "1.2 GiB", "", "", "1 KiB"], "KiB and GiB, nothing for no size")
        T.eq(L.subtitle(kitty, "pacman"), "pacman · 0.50.0-1 · 81 MiB", "a pacman package: source, version, size (the package is the name)")
        T.eq(L.subtitle(brave, "pacman"), "AUR · brave-bin · 1:1.99.57-1 · 481 MiB", "an AUR package names its package when it differs from the name")
        T.eq(L.subtitle(spotify, "pacman"), "Flatpak (system) · com.spotify.Client · 1.2.95 · 13 MiB", "a Flatpak names its installation and id")
        T.eq(L.subtitle(userApp, ""), "Flatpak (user) · org.user.App · 2.0", "no size, no dot for it")
        T.eq(L.subtitle(outlook, "pacman"), "Web app in Brave", "a web app names its browser")
        T.eq(L.subtitle({ name: "x", source: "web", "package": "" }, ""), "Web app", "or not, when the browser is not known")
        T.eq(L.subtitle(citrix, "pacman"), "Shortcut · runs icaclient", "a shortcut of the user's own names the program it runs")
        T.eq(L.subtitle(appImage, "pacman"), "Not from a package", "a program no package owns")
        T.eq([L.subtitle(zed, "dnf"), L.subtitle(zed, "zypper"), L.subtitle(zed, "")], ["dnf · 0.1-1 · 2.0 GiB", "zypper · 0.1-1 · 2.0 GiB", "rpm · 0.1-1 · 2.0 GiB"],
             "an rpm goes by its tool's name")
        T.eq([L.sourceLabel(kitty, "pacman"), L.sourceLabel(brave, ""), L.sourceLabel(spotify, ""), L.sourceLabel(outlook, ""), L.sourceLabel(citrix, ""), L.sourceLabel(appImage, "")],
             ["pacman", "AUR", "Flatpak (system)", "Web app", "Shortcut", "Other"], "source labels")

        T.eq(L.requiredByText(kitty), "", "nothing needs kitty: no line")
        T.eq(L.requiredByText(bluez), "Needed by bluez-qt", "one package")
        T.eq(L.requiredByText({ requiredBy: ["a", "b"] }), "Needed by a and b", "two")
        T.eq(L.requiredByText({ requiredBy: ["a", "b", "c"] }), "Needed by a, b and c", "three")
        T.eq(L.requiredByText(python), "Needed by a, b, c, d, e and 2 more", "five named, the rest counted")
        T.eq([L.requiredByText(null), L.requiredByText({ requiredBy: "x" }), L.requiredByText({})], ["", "", ""], "no list, no line")

        T.eq(L.removeTip(kitty, "pacman"), "Runs sudo pacman -Rns kitty in a terminal window", "the tip names the command")
        T.eq(L.removeTip(spotify, ""), "Runs flatpak uninstall --system -y com.spotify.Client in a terminal window", "for a Flatpak too")
        T.eq(L.removeTip(outlook, ""), "Deletes the launcher entry; the site stays in the browser", "a web app's tip says what goes")
        T.eq(L.removeTip(citrix, "pacman"), "A shortcut of yours that runs icaclient; the program stays", "a shortcut's tip says why not")
        T.eq(L.removeTip(appImage, "pacman"), "Not from a package: it goes the way it came", "an unowned program's")
        T.eq([L.removeTip(kitty, ""), L.removeTip(zed, "pacman")], ["Needs pacman to remove it", "Needs dnf or zypper to remove it"], "a package of a tool that is not here")

        // ---- order, filter, counts ------------------------------------------
        const all = [python, zed, kitty, outlook, brave, spotify, htop, citrix, appImage, userApp, bluez]
        T.eq(L.sortApps(all).map(app => app.name), ["bluez", "Brave", "Foo", "htop", "kitty", "Outlook (PWA)", "Pooltest", "python", "Spotify", "User App", "Zed"],
             "by name, case aside")
        T.eq(L.sortApps([{ id: "b", name: "Same" }, { id: "a", name: "Same" }]).map(app => app.id), ["a", "b"], "two of a name: by id")
        T.eq(L.sortApps(null), [], "no list, no rows")
        T.eq(L.filterApps(all, "", false).map(app => app.id), ["zed", "kitty", "brave-abc-Default", "brave-browser", "com.spotify.Client", "Citrix Pooltest", "foo", "org.user.App"],
             "without the console programs by default, in the order given")
        T.eq(L.filterApps(all, "", true).length, 11, "with them when asked")
        T.eq(L.filterApps(all, "bra", false).map(app => app.name), ["Outlook (PWA)", "Brave"], "a word of the name or the package (brave: the web app's browser, brave-bin)")
        T.eq(L.filterApps(all, "FLATPAK user", false, "pacman").map(app => app.name), ["User App"], "every word, case aside, the source's label among them")
        T.eq(L.filterApps(all, "aur", false, "pacman").map(app => app.name), ["Brave"], "the AUR by its label")
        T.eq(L.filterApps(all, "htop", false).length, 0, "a console program stays hidden until asked for")
        T.eq(L.filterApps(all, "htop", true).map(app => app.id), ["pkg:htop"], "and is found when shown")
        T.eq(L.filterApps(null, "x", true), [], "no list")

        T.eq(L.counts(L.filterApps(all, "", false)), { pacman: 1, aur: 1, rpm: 1, flatpak: 2, web: 1, other: 2, console: 0 }, "counts by source")
        T.eq(L.summary(L.filterApps(all, "", false), "pacman"), "8 programs: 1 from pacman, 1 from the AUR, 1 from rpm, 2 Flatpaks, 1 web app and 2 others", "the header line")
        T.eq(L.summary([kitty, brave, htop], "pacman"), "3 programs: 2 from pacman and 1 from the AUR", "two parts joined with and; console programs count with their source")
        T.eq(L.summary([kitty], "pacman"), "1 program: 1 from pacman", "one program")
        T.eq(L.summary([zed], "dnf"), "1 program: 1 from dnf", "rpm by its tool")
        T.eq(L.summary([], "pacman"), "No programs found", "none")
        T.eq(L.summary([{ id: "x", name: "x", source: "weird" }], ""), "1 program: 1 other", "an unknown source counts as other")

        // ---- the helper's answer ---------------------------------------------
        const parsed = L.parseListing('{"apps": [{"id": "b", "name": "B"}, {"id": "a", "name": "a"}, {"name": "no id"}, null], "tools": {"pacman": true}, "cached": true}')
        T.eq([parsed.error, parsed.apps.map(app => app.id), parsed.tools.pacman], ["", ["a", "b"], true], "sorted, entries without an id dropped")
        T.eq(L.parseListing("not json").error, "The installed programs could not be read", "garbage is an error, not a crash")
        T.eq(L.parseListing('{"error": "pacman is busy"}').error, "pacman is busy", "the helper's own error")
        T.eq(L.parseListing("").apps, [], "nothing is nothing")
        T.eq(L.byId([kitty, brave])["brave-browser"].name, "Brave", "rows find their app by id")
        T.eq(L.byId(null), {}, "no list, no map")
        T.eq([L.packageOf(brave), L.packageOf(null), L.packageOf({})], ["brave-bin", "", ""], "the package field, read without naming it in QML")

        T.finish("InstalledTest")
    }
}
