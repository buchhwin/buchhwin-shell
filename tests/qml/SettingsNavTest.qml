import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/settings/SettingsNavLogic.js" as N

ShellRoot {
    Component.onCompleted: {
        T.eq(N.PAGES.length, 20, "all pages listed (round 20: five live inside others; round 26: the phone page gone)")
        T.ok(N.PAGES.every(page => typeof page.subtitle === "string" && page.subtitle.length > 0), "every page carries its own subtitle")
        T.ok(N.PAGES.every(page => !/\.$/.test(page.subtitle)), "a subtitle is a label, not a sentence")
        T.eq(N.uncategorizedPages(), [], "every page is in exactly one category")
        T.eq(new Set(N.PAGES.map(page => page.id)).size, N.PAGES.length, "page ids are unique")
        T.ok(N.CATEGORIES.every(category => category.pages.every(id => N.pageById(id) !== null)), "categories only name known pages")
        T.ok(["theme", "appearance", "wallpaper", "desktop", "bar", "notifications", "calendar", "network",
              "bluetooth", "audio", "lockScreen", "power", "shortcuts", "input", "displays", "defaultApps",
              "updates", "autostart", "about", "installed"].every(id => N.pageById(id) !== null), "page ids used by IPC and the launcher stay")

        // Round 27: eight categories without headings, in the user's order.
        T.eq(N.CATEGORIES.map(category => category.id),
             ["appearance", "desktop", "notifications", "connections", "devices", "power", "apps", "system"], "the categories in their order")
        T.eq(N.CATEGORIES.map(category => category.title),
             ["Appearance", "Desktop", "Notifications", "Connections", "Devices", "Power & lock", "Apps & keys", "System"], "and their titles")
        T.eq(N.CATEGORIES.map(category => category.pages.join(" ")),
             ["theme wallpaper", "bar dock launcher desktop", "notifications calendar", "network bluetooth",
              "displays audio input", "power lockScreen", "installed shortcuts", "updates profiles about"], "each with its pages in order")
        T.ok(N.CATEGORIES.every(category => typeof category.icon === "string" && category.icon.length > 0), "every category has a glyph")
        T.ok(N.CATEGORIES.every(category => category.pages.length > 1), "every category holds more than one page (each page block has its title)")
        T.eq(new Set(N.CATEGORIES.map(category => category.id)).size, N.CATEGORIES.length, "category ids are unique")

        const all = N.rows("")
        T.eq(all.map(row => row.id), N.CATEGORIES.map(category => category.id), "no query lists every category")
        T.eq(all[0], { id: "appearance", title: "Appearance", icon: N.CATEGORIES[0].icon }, "a row is a category's id, title and glyph")
        T.eq(N.rows(undefined).length, all.length, "undefined query lists everything")

        // The category a page is in, and what a name asked for opens.
        T.eq(["theme", "wallpaper", "dock", "calendar", "bluetooth", "input", "lockScreen", "shortcuts", "about"].map(id => N.categoryOf(id).id),
             ["appearance", "appearance", "desktop", "notifications", "connections", "devices", "power", "apps", "system"], "each page's category")
        T.eq([N.categoryOf("defaultApps").id, N.categoryOf("appearance").id], ["apps", "appearance"], "an old page id finds the category of the page that holds it")
        T.eq([N.categoryOf("nowhere"), N.categoryOf("connections")], [null, null], "a name that is no page has no category")
        T.eq([N.categoryById("devices").title, N.categoryById("theme")], ["Devices", null], "categories by their own ids only")
        T.eq(N.resolve("input"), { category: "devices", page: "input" }, "a page opens its category, at the page")
        T.eq(N.resolve("autostart"), { category: "apps", page: "installed" }, "an old id opens the category of its host page")
        T.eq(N.resolve("connections"), { category: "connections", page: "" }, "a category's id opens it at its top")
        T.eq([N.resolve("desktop"), N.resolve("power"), N.resolve("notifications")],
             [{ category: "desktop", page: "desktop" }, { category: "power", page: "power" }, { category: "notifications", page: "notifications" }],
             "a name that is a page and a category opens the page, in the category of that name")
        T.eq(N.resolve("appearance"), { category: "appearance", page: "theme" }, "Theme's old id is the Appearance category's first page")
        T.eq([N.resolve("foo"), N.resolve(""), N.resolve(undefined)], [null, null, null], "an unknown name opens nothing")

        // The search: a category is listed when any of its pages matches.
        T.eq(N.rows("wifi").map(row => row.id), ["connections"], "search hides the categories without a match")
        T.eq(N.matchingPages(N.categoryById("connections"), "wifi"), ["network"], "and says which of its pages matched")
        T.eq(N.rows("  WiFi ").length, 1, "search ignores case and outer spaces")
        // The battery: the laptop's (Power) and a headset's (Bluetooth).
        T.eq(N.rows("akku").map(row => row.id), ["connections", "power"], "keywords from different categories")
        T.eq(N.rows("konten").length, 0, "the accounts are gone (round 26), and their words with them")
        T.eq(N.rows("#connectivity").length, 0, "no match gives no rows")
        T.eq(N.matchingPages(N.categoryById("apps"), "keys"), ["installed", "shortcuts"], "a category's title matches its pages")
        T.eq(N.matchingPages(N.categoryById("power"), "lock fingerprint"), ["lockScreen"], "every word must match")
        T.eq(N.matchingPages(N.categoryById("system"), ""), ["updates", "profiles", "about"], "an empty query matches every page")
        T.eq(N.matchingPages(null, "x"), [], "no category, no pages")
        // Words of the pages' own sections and rows, and of their subtitles
        // (the search used to read only titles and keywords).
        const found = [["refresh rate", "displays"], ["idle", "power"], ["hotspot", "network"], ["vrr", "displays"],
                       ["natural scrolling", "input"], ["night light", "theme"], ["nachtlicht", "theme"],
                       ["dark mode", "theme"], ["text size", "theme"], ["font size", "theme"], ["bouncy", "theme"], ["dot matrix", "theme"],
                       ["scale", "displays"], ["rotation", "displays"], ["x11", "displays"], ["wireguard", "network"],
                       ["ethernet", "network"], ["tap to click", "input"], ["suspend", "power"], ["time format", "desktop"],
                       ["12 hour", "desktop"], ["fahrenheit", "calendar"], ["fullscreen", "bar"], ["fullscreen", "notifications"],
                       ["mute", "notifications"], ["border width", "theme"], ["shape", "bar"], ["pille", "bar"]]
        const pagesFound = query => [].concat(...N.CATEGORIES.map(category => N.matchingPages(category, query)))
        T.eq(found.filter(entry => pagesFound(entry[0]).indexOf(entry[1]) < 0).map(entry => entry[0]), [],
             "each control's own words find its page")
        T.eq(pagesFound("hotspot"), ["network"], "a subtitle word finds its page and no other")
        T.eq(pagesFound("sddm"), [], "the login screen's section is gone (round 26)")
        T.eq(pagesFound("wetter"), ["calendar"], "and the weather on the calendar's")
        T.eq(pagesFound("taskleiste"), ["dock"], "German finds the dock")
        T.eq(pagesFound("dock"), ["dock"], "dock finds the dock")
        T.eq(pagesFound("dashboard"), ["calendar"], "the old group name still finds the calendar and weather page")
        // The launcher's pins are the start menu's Pinned grid too; the dock
        // keeps its own (and its Taskbar preset brings the start button).
        T.eq(pagesFound("pinned"), ["dock", "launcher", "desktop"], "pinned finds the three lists of pins: the dock's, the launcher's, the clipboard's")
        T.eq(pagesFound("start menu"), ["dock", "launcher"], "the start menu: its button on the dock, its pins in the launcher")
        T.eq(pagesFound("angeheftet"), ["dock", "launcher", "desktop"], "German too")
        T.eq(pagesFound("anheften"), ["launcher", "desktop"], "the launcher's and the clipboard's German word for pinning")
        T.eq(pagesFound("alacritty"), [], "no Alacritty section any more (round 23: its transparency row went)")
        // Page titles are sentence case, like the section titles under them,
        // and the search ignores case, so the old spelling still finds them.
        const renamed = [["lockScreen", "Lock screen", "Lock Screen"],
                         ["installed", "Apps", "APPS"], ["desktop", "Desktop extras", "Desktop Extras"],
                         ["bar", "Bar & notch", "Bar & Notch"]]
        T.eq(renamed.map(entry => N.pageById(entry[0]).title), renamed.map(entry => entry[1]), "page titles are sentence case")
        T.ok(renamed.every(entry => pagesFound(entry[2]).indexOf(entry[0]) >= 0), "the Title Case spelling still finds each page")

        const categories = [{ id: "a", title: "A", icon: "", pages: ["x", "missing"] }, { id: "b", title: "B", icon: "", pages: [] }]
        const pages = [{ id: "x", title: "X", icon: "", keywords: "" }, { id: "y", title: "Y", icon: "", keywords: "" }]
        T.eq(N.rows("", categories, pages).map(row => row.id), ["a"], "unknown ids and empty categories are skipped")
        T.eq(N.uncategorizedPages(categories, pages), ["y"], "a page in no category is reported")
        T.eq(N.uncategorizedPages(categories.concat([{ id: "c", title: "C", icon: "", pages: ["x", "y"] }]), pages), ["x"],
             "and one in two categories")

        // Up and Down walk the listed categories.
        T.eq(N.step(all, "appearance", 1), "desktop", "down to the next category")
        T.eq(N.step(all, "connections", 1), "devices", "Devices follow Connections")
        T.eq(N.step(all, "desktop", -1), "appearance", "up to the one before")
        T.eq(N.step(all, "appearance", -1), "appearance", "up stops at the first category")
        T.eq(N.step(all, "system", 1), "system", "down stops at the last")
        const wifi = N.rows("wifi")
        T.eq([N.step(wifi, "appearance", 1), N.step(wifi, "appearance", -1)], ["connections", "connections"], "a hidden current category jumps into the list")
        T.eq(N.step([], "appearance", 1), "", "no rows")
        T.eq([N.pageById("appearance").id, N.pageById("defaultApps").id, N.pageById("autostart").id],
             ["theme", "installed", "installed"], "an old page id opens the page that holds it now")
        // Round 26: the phone and the accounts went, and their page ids with them.
        T.eq([N.pageById("kdeConnect"), N.pageById("accounts")], [null, null], "no page answers to their old ids")
        // Round 26: the desktop widgets went, and their page id with them.
        T.eq(N.pageById("widgets"), null, "no page answers to the desktop widgets' old id")

        // The sidebar's Repeater runs over the ids: unique, the same for a
        // row whatever the query, and a narrower query only takes ids away.
        const ids = all.map(row => row.id)
        const narrow = N.rows("lock").map(row => row.id)
        T.ok(narrow.length > 0 && narrow.every(id => ids.indexOf(id) >= 0), "a search keeps the ids of the rows it leaves")
        T.eq(narrow.map(id => ids.indexOf(id)), narrow.map(id => ids.indexOf(id)).slice().sort((a, b) => a - b), "in the same order")
        const byId = N.rowsById(all)
        T.ok(all.every(row => byId[row.id] === row), "each row is found by its id")
        T.eq(Object.keys(N.rowsById(undefined)).length, 0, "no rows, no ids")

        T.finish("SettingsNavTest")
    }
}
