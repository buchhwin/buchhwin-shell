import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/settings/SettingsNavLogic.js" as N

ShellRoot {
    Component.onCompleted: {
        T.eq(N.PAGES.length, 21, "all pages listed (round 20: five live inside others)")
        T.ok(N.PAGES.every(page => typeof page.subtitle === "string" && page.subtitle.length > 0), "every page carries its own subtitle")
        T.ok(N.PAGES.every(page => !/\.$/.test(page.subtitle)), "a subtitle is a label, not a sentence")
        T.eq(N.ungroupedPages(), [], "every page is in exactly one group")
        T.eq(new Set(N.PAGES.map(page => page.id)).size, N.PAGES.length, "page ids are unique")
        T.ok(N.GROUPS.every(group => group.pages.every(id => N.pageById(id) !== null)), "groups only name known pages")
        T.ok(["theme", "appearance", "wallpaper", "desktop", "widgets", "bar", "notifications", "calendar", "network",
              "bluetooth", "kdeConnect", "audio", "lockScreen", "power", "shortcuts", "input", "displays", "defaultApps",
              "updates", "autostart", "accounts", "about", "installed"].every(id => N.pageById(id) !== null), "page ids used by IPC and the launcher stay")

        const all = N.rows("")
        T.eq(all.filter(row => row.kind === "heading").length, N.GROUPS.length, "one heading per group")
        T.eq(all[0], { kind: "heading", key: "personalization", title: "Look" }, "first row is a heading")
        T.eq(all[1].id, "theme", "theme is the first page")
        T.eq(N.pageIds(all).length, N.PAGES.length, "no query shows every page")
        T.eq(N.pageIds(all), N.GROUPS.reduce((ids, group) => ids.concat(group.pages), []), "pages follow the group order")

        const wifi = N.rows("wifi")
        T.eq(wifi.map(row => row.kind === "heading" ? "#" + row.key : row.id), ["#connectivity", "network"], "search hides empty groups")
        T.eq(N.rows("  WiFi ").length, 2, "search ignores case and outer spaces")
        // The battery: the laptop's (Power), a phone's (KDE Connect), a headset's
        // (Bluetooth) and the automatic mode's target on battery (Profiles).
        T.eq(N.pageIds(N.rows("akku")), ["bluetooth", "kdeConnect", "power"], "keywords from different groups")
        T.eq(N.pageIds(N.rows("konten")), ["calendar"], "German keyword finds the accounts, on the calendar's page")
        T.eq(N.rows("#connectivity").length, 0, "no match gives no rows")
        T.eq(N.pageIds(N.rows("programs")), ["installed", "updates"], "group title matches its pages")
        T.eq(N.pageIds(N.rows("devices")), ["bluetooth", "kdeConnect", "displays", "audio", "input", "power"],
             "the Devices group, and the phone page with its own lists of devices")
        // Words of the pages' own sections and rows, and of their subtitles
        // (the search used to read only titles and keywords).
        const found = [["refresh rate", "displays"], ["idle", "power"], ["hotspot", "network"], ["vrr", "displays"],
                       ["natural scrolling", "input"], ["night light", "theme"], ["nachtlicht", "theme"],
                       ["dark mode", "theme"], ["text size", "theme"], ["font size", "theme"], ["bouncy", "theme"], ["dot matrix", "theme"],
                       ["scale", "displays"], ["rotation", "displays"], ["x11", "displays"], ["wireguard", "network"],
                       ["ethernet", "network"], ["tap to click", "input"], ["suspend", "power"], ["time format", "desktop"],
                       ["12 hour", "desktop"], ["fahrenheit", "calendar"], ["fullscreen", "bar"], ["fullscreen", "notifications"],
                       ["mute", "notifications"], ["border width", "theme"], ["shape", "bar"], ["pille", "bar"]]
        T.eq(found.filter(entry => N.pageIds(N.rows(entry[0])).indexOf(entry[1]) < 0).map(entry => entry[0]), [],
             "each control's own words find its page")
        T.eq(N.pageIds(N.rows("hotspot")), ["network"], "a subtitle word finds its page and no other")
        T.eq(N.GROUPS.map(group => group.title),
             ["Look", "Desktop", "Connectivity", "Devices", "Programs", "System"],
             "sidebar sections in their order")
        T.eq(N.step(all, "kdeConnect", 1), "displays", "Connectivity follows Desktop, nothing in between")
        T.eq(N.step(all, "calendar", 1), "about", "About closes the list, after the calendar and its accounts")
        T.eq(N.pageIds(N.rows("login screen")), ["lockScreen"], "the login screen is on the lock screen's page")
        T.eq(N.pageIds(N.rows("wetter")), ["calendar"], "and the weather on the calendar's")
        T.eq(N.step(all, "bar", 1), "dock", "the dock follows Bar & notch, which holds the widgets")
        T.eq(N.step(all, "dock", 1), "desktop", "and the desktop extras follow it")
        T.eq(N.pageIds(N.rows("taskleiste")), ["dock"], "German finds the dock")
        T.eq(N.pageIds(N.rows("dock")), ["dock"], "dock finds the dock")
        T.eq(N.pageIds(N.rows("dashboard")), ["calendar"], "the old group name still finds the calendar and weather page")
        // The launcher's pins are the start menu's Pinned grid too; the dock
        // keeps its own (and its Start button setting).
        T.eq(N.pageIds(N.rows("pinned")), ["dock", "desktop", "launcher"], "pinned finds the three lists of pins: the dock's, the clipboard's, the launcher's")
        T.eq(N.pageIds(N.rows("start menu")), ["dock", "launcher"], "the start menu: its button on the dock, its pins in the launcher")
        T.eq(N.pageIds(N.rows("angeheftet")), ["dock", "desktop", "launcher"], "German too")
        T.eq(N.pageIds(N.rows("anheften")), ["desktop", "launcher"], "the launcher's and the clipboard's German word for pinning")
        T.eq(N.pageIds(N.rows("alacritty")), [], "no Alacritty section any more (round 23: its transparency row went)")
        const sidebar = N.rows("")
        const firstOfDesktop = sidebar.findIndex(row => row.kind === "heading" && row.key === "desktop")
        T.eq([N.headingIndex(sidebar, "profiles"), N.headingIndex(sidebar, "shortcuts")], [firstOfDesktop, firstOfDesktop],
             "the heading over a page is its group's, for the first page and the last")
        T.eq(N.headingIndex(sidebar, "theme"), 0, "the first group's heading is the first row")
        T.eq([N.headingIndex(sidebar, "nowhere"), N.headingIndex([], "about"), N.headingIndex(N.rows("wifi"), "about")], [-1, -1, -1],
             "a page not listed has no heading")
        T.eq(N.pageIds(N.rows("lock fingerprint")), ["lockScreen"], "every word must match")
        // Page titles are sentence case, like the section titles under them,
        // and the search ignores case, so the old spelling still finds them.
        const renamed = [["lockScreen", "Lock screen", "Lock Screen"],
                         ["installed", "Apps", "APPS"], ["desktop", "Desktop extras", "Desktop Extras"],
                         ["bar", "Bar & notch", "Bar & Notch"]]
        T.eq(renamed.map(entry => N.pageById(entry[0]).title), renamed.map(entry => entry[1]), "page titles are sentence case")
        T.ok(renamed.every(entry => N.pageIds(N.rows(entry[2])).indexOf(entry[0]) >= 0), "the Title Case spelling still finds each page")
        T.eq(N.rows(undefined).length, all.length, "undefined query shows everything")

        const groups = [{ key: "a", title: "A", pages: ["x", "missing"] }, { key: "b", title: "B", pages: [] }]
        const pages = [{ id: "x", title: "X", icon: "", keywords: "" }, { id: "y", title: "Y", icon: "", keywords: "" }]
        T.eq(N.rows("", groups, pages).map(row => row.kind), ["heading", "page"], "unknown ids and empty groups are skipped")
        T.eq(N.ungroupedPages(groups, pages), ["y"], "ungrouped page is reported")

        T.eq(N.step(all, "theme", 1), "wallpaper", "down to the next page")
        T.eq(N.step(all, "lockScreen", 1), "profiles", "down skips the heading")
        T.eq(N.step(all, "wallpaper", 1), "lockScreen",
             "the lock screen, with the login screen on its page, closes the Look group")
        T.eq(N.step(all, "profiles", 1), "bar", "Bar & notch comes right after Profiles: both shipped profiles run the notch")
        T.eq(N.pageIds(N.rows("widgets")).indexOf("bar") >= 0, true, "searching for widgets finds Bar & notch, which holds them")
        T.eq([N.pageById("appearance").id, N.pageById("widgets").id, N.pageById("defaultApps").id, N.pageById("autostart").id, N.pageById("accounts").id],
             ["theme", "bar", "installed", "installed", "calendar"], "an old page id opens the page that holds it now")
        T.eq(N.step(all, "profiles", -1), "lockScreen", "up skips the heading")
        T.eq(N.step(all, "theme", -1), "theme", "up stops at the first page")
        T.eq(N.step(all, "about", 1), "about", "down stops at the last page")
        T.eq([N.step(wifi, "appearance", 1), N.step(wifi, "appearance", -1)], ["network", "network"], "hidden current page jumps into the list")
        T.eq(N.step([], "appearance", 1), "", "no rows")
        const grouped = N.rows("")
        const personalization = grouped.filter(row => row.kind === "page" && row.group === "personalization")
        T.eq([personalization[0].first, personalization[0].last], [true, false], "the first page of a group opens its card")
        T.eq([personalization[personalization.length - 1].first, personalization[personalization.length - 1].last],
             [false, true], "the last page of a group closes it")
        // The sidebar's Repeater runs over string keys: unique, the same for
        // a row whatever the query, and a narrower query only takes keys away.
        const keys = grouped.map(row => N.rowKey(row))
        T.eq(new Set(keys).size, keys.length, "every sidebar row has a key of its own")
        T.eq([keys[0], keys[1]], ["h:personalization", "p:theme"], "headings and pages are keyed apart")
        const narrowKeys = N.rows("lock").map(row => N.rowKey(row))
        T.ok(narrowKeys.every(key => keys.indexOf(key) >= 0), "a search keeps the keys of the rows it leaves")
        T.eq(narrowKeys.map(key => keys.indexOf(key)), narrowKeys.map(key => keys.indexOf(key)).slice().sort((a, b) => a - b),
             "in the same order")
        const byKey = N.rowsByKey(grouped)
        T.ok(grouped.every(row => byKey[N.rowKey(row)] === row), "each row is found by its key")
        T.eq(Object.keys(N.rowsByKey(undefined)).length, 0, "no rows, no keys")

        const single = N.rows("", [{ key: "g", title: "G", pages: ["about"] }])
        const only = single.filter(row => row.kind === "page")
        T.eq([only.length, only[0].first, only[0].last], [1, true, true], "a group with one page opens and closes the card")

        T.finish("SettingsNavTest")
    }
}
