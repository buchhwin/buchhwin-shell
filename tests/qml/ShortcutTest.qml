import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/shortcuts/ShortcutLogic.js" as S

ShellRoot {
    // `hyprctl -j binds` of the nested sessions (legacy .conf and Lua config)
    // with synthetic paths plus a few extra binds.
    FileView { id: legacy; path: Qt.resolvedUrl("../fixtures/hypr-binds-legacy.json").toString().replace("file://", ""); blockLoading: true }
    FileView { id: lua; path: Qt.resolvedUrl("../fixtures/hypr-binds-lua.json").toString().replace("file://", ""); blockLoading: true }

    function row(list, combo) { return list.find(item => item.combo === combo) || null }
    function titles(groups, id) {
        const group = groups.find(item => item.id === id)
        return group ? group.rows.map(item => item.combo + " " + item.title) : []
    }

    Component.onCompleted: {
        // Modifiers and key names
        T.eq(S.modmask(["SHIFT", "SUPER"]), 65, "modmask from names")
        T.eq(S.keyParts(76, "F5"), ["Super", "Ctrl", "Alt", "F5"], "keys in display order")
        T.eq(S.keyLabel("RETURN"), "Enter", "Return is Enter")
        T.eq(S.keyLabel("Caps_Lock"), "Caps Lock", "Caps Lock by its name, not its keysym")
        T.eq(S.keyLabel("XF86AudioRaiseVolume"), "Volume up", "known XF86 key")
        T.eq(S.keyLabel("XF86KbdLightOnOff"), "Kbd Light On Off", "other XF86 keys split")
        T.eq(S.keyLabel("mouse:272"), "Left drag", "mouse button")
        T.eq(S.keyLabel("switch:on:Lid Switch"), "Lid closed", "lid switch")
        T.eq(S.keyLabel("comma"), ",", "punctuation")
        T.eq(S.keyLabel("t"), "T", "single letters upper case")
        T.eq(S.parseBinds("not json"), [], "broken hyprctl output")

        // Legacy config: titles from dispatcher and argument
        const legacyBinds = S.parseBinds(legacy.text())
        const legacyRows = S.rows(legacyBinds)
        T.eq(legacyRows.length, 66, "submap binds skipped")
        T.eq(row(legacyRows, "Super+D").title, "Launcher", "ipc launcher")
        T.eq(row(legacyRows, "Super+D").group, "panels", "panel group")
        T.eq(row(legacyRows, "Super+B").title, "Web browser", "default browser")
        T.eq(row(legacyRows, "Super+Enter").group, "apps", "terminal group")
        T.eq(row(legacyRows, "Super+Q").title, "Close window", "killactive")
        T.eq(row(legacyRows, "Super+Left").title, "Resize window", "resizeactive")
        T.eq(row(legacyRows, "Super+3").title, "Go to workspace 3", "workspace")
        T.eq(row(legacyRows, "Super+Shift+3").title, "Move window to workspace 3", "movetoworkspacesilent")
        T.eq(row(legacyRows, "Super+Alt+Up").title, "Move focus up", "movefocus")
        T.eq(row(legacyRows, "Super+Left drag").title, "Move window", "mouse bind")
        T.eq(row(legacyRows, "Release Alt").title, "Switch to selected window", "release bind")
        T.eq(row(legacyRows, "Super+Shift+S").group, "screenshots", "screenshot group")
        T.eq([S.describeExec("quickshell --path /opt/b ipc call dock toggle").title,
              S.describeExec("quickshell --path /opt/b ipc call dock toggle").group], ["Dock", "panels"],
             "the dock's key in the conf dialect, which has no description")
        T.eq(S.describeExec("/opt/b/scripts/screenshot.sh text"), { title: "Copy text from the screen", group: "screenshots" },
             "the screenshots' text mode (Super+Alt+T in the conf dialect)")
        // The legacy `.conf` dialect carries no descriptions, so titles are read out
        // of the command - the same titles `hyprland.lua` gives the same binds.
        T.eq(S.describeExec("quickshell --path /opt/b ipc call workspaces switchTo 3 || hyprctl dispatch workspace 3"),
            { title: "Go to workspace 3", group: "workspaces" }, "a workspace switch keeps its number")
        T.eq(S.describeExec("quickshell --path /opt/b ipc call workspaces move 7 || hyprctl dispatch movetoworkspacesilent 7"),
            { title: "Move window to workspace 7", group: "workspaces" }, "and so does moving a window there")
        T.eq([S.describeExec("quickshell --path /opt/b ipc call shortcuts toggleSheet").title,
              S.describeExec("quickshell --path /opt/b ipc call wallpaperPicker toggle").title,
              S.describeExec("quickshell --path /opt/b ipc call colorPicker pick").title],
            ["All keyboard shortcuts", "Wallpaper picker", "Pick a color off the screen"],
            "and the three surfaces that had no pattern at all")
        T.eq(S.describeExec("quickshell --path /opt/b ipc call shortcuts toggleSheet").group, "panels",
            "the sheet is a panel, not Other")
        // scripts/launch-terminal.sh: the session's terminal, with or without
        // a command in it; the script's options are not the command.
        T.eq(S.describeExec("/opt/b/scripts/launch-terminal.sh"), { title: "Terminal", group: "apps" },
            "the terminal script alone opens the terminal")
        T.eq(S.describeExec("/opt/b/scripts/launch-terminal.sh -- htop"), { title: "htop in the terminal", group: "apps" },
            "a command in it is named by its program")
        T.eq(S.describeExec("/opt/b/scripts/launch-terminal.sh --hold --title 'Disk usage' --unit du-job -- /usr/bin/ncdu -x /").title,
            "ncdu in the terminal", "past --hold, --title and --unit, by the program's file name")
        T.eq(S.describeExec("'/opt/my shell/scripts/launch-terminal.sh' --hold btop").title, "btop in the terminal",
            "a quoted script path, and a command without --")
        T.eq(S.describeExec("/opt/b/scripts/launch-terminal.sh \"/opt/my tools/top\" -d 1").title, "top in the terminal",
            "a quoted program path")
        T.eq(S.describeExec("/opt/b/scripts/launch-terminal.sh --hold").title, "Terminal", "options alone: still the terminal")
        T.eq(S.describeExec("/opt/b/scripts/launch-alacritty.sh").title, "Alacritty", "the terminal's own launcher by name")
        T.eq(S.describeExec("/opt/b/scripts/launch-default.sh terminal").title, "Terminal", "Super+Enter is still the terminal")

        T.eq(row(legacyRows, "Volume up").title, "Volume up", "volume key")
        T.eq(row(legacyRows, "Mute").title, "Mute audio", "mute key")
        T.eq(row(legacyRows, "Lid closed").group, "system", "lid switch group")
        T.eq(row(legacyRows, "Super+T").title, "notify-send hello", "unknown exec shows the command")
        T.ok(row(legacyRows, "Super+T").raw, "unknown exec marked raw")
        T.eq(row(legacyRows, "Super+G").title, "togglegroup", "unknown dispatcher raw")

        const legacyGroups = S.grouped(legacyRows, "")
        T.eq(legacyGroups.map(group => group.id), ["apps", "panels", "windows", "workspaces", "screenshots", "system", "other"], "group order")
        T.eq(titles(legacyGroups, "workspaces"), ["Super+1–9 Go to workspace 1–9", "Super+Shift+1–9 Move window to workspace 1–9"], "workspace rows condensed")
        T.ok(titles(legacyGroups, "windows").indexOf("Super+Arrows Resize window") >= 0, "arrow resize condensed")
        T.ok(titles(legacyGroups, "windows").indexOf("Super+Alt+Arrows Move focus") >= 0, "arrow focus condensed")

        // Super+Ctrl+arrows arrange the windows: titled from movewindow (conf)
        // or the description (Lua), one row on the sheet either way.
        const arrange = ["LEFT", "RIGHT", "UP", "DOWN"]
        const confMoves = S.rows(arrange.map(key => ({ modmask: 68, key: key, dispatcher: "movewindow", arg: key[0].toLowerCase() })))
        T.eq(confMoves.map(item => item.title), ["Move window left", "Move window right", "Move window up", "Move window down"], "movewindow titles")
        T.eq(titles(S.grouped(confMoves, ""), "windows"), ["Super+Ctrl+Arrows Move window"], "window moves condensed")
        const luaMoves = S.rows(arrange.map(key => ({ modmask: 68, key: key, dispatcher: "__lua", arg: "", has_description: true,
                                                     description: "Move window " + key.toLowerCase() })))
        T.eq(titles(S.grouped(luaMoves, ""), "windows"), ["Super+Ctrl+Arrows Move window"], "Lua window moves condensed")
        T.eq(S.grouped(legacyRows, "screenshot").map(group => group.id), ["screenshots"], "search by title")
        T.eq(titles(S.grouped(legacyRows, "super+shift+s"), "screenshots"), ["Super+Shift+S Screenshot of the screen"], "search by combo")
        T.eq(S.grouped(legacyRows, "nothing matches this").length, 0, "empty search result")

        // Settings > Shortcuts keys its rows by these strings: one per row,
        // the same for the same row read again, and a narrower search keeps
        // the keys of the rows it still shows - so typing only takes rows
        // away.
        const allKeys = [].concat(...legacyGroups.map(group => S.rowKeys(group.rows)))
        T.eq(allKeys.length, new Set(allKeys).size, "every row has a key of its own")
        T.eq(S.rowKeys(S.grouped(S.rows(legacyBinds), "").find(group => group.id === "panels").rows),
             S.rowKeys(legacyGroups.find(group => group.id === "panels").rows), "a fresh read gives the same keys")
        const narrowed = S.grouped(legacyRows, "s")
        T.ok(narrowed.every(group => S.rowKeys(group.rows).every(key => allKeys.indexOf(key) >= 0)),
             "a narrower search keeps the keys of the rows it still shows")
        const twice = [{ group: "apps", combo: "Super+E", title: "Files" }, { group: "apps", combo: "Super+E", title: "Files" }]
        T.eq(S.rowKeys(twice), ["apps|Super+E|Files", "apps|Super+E|Files#2"], "one combination bound twice gets a count")
        T.eq(S.rowKeys(null), [], "no rows, no keys")

        // The microphone key goes through the shell, as a global shortcut or
        // an exec in the conf dialect.
        T.eq([S.describe({ dispatcher: "global", arg: "buchhwin:audio.micMute" }),
              S.describeExec("quickshell --path /opt/b ipc call audio micMute || wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle")],
             [{ title: "Mute microphone", group: "system" },
              { title: "Mute microphone", group: "system" }], "the microphone key in the conf dialect")
        T.eq([S.describe({ dispatcher: "global", arg: "buchhwin:launcher.toggle" }),
              S.describe({ dispatcher: "global", arg: "buchhwin:switcher.next" }),
              S.describe({ dispatcher: "global", arg: "buchhwin:nothing.here" })],
             [{ title: "Launcher", group: "panels" }, { title: "Next window", group: "windows" },
              { title: "global buchhwin:nothing.here", group: "other", raw: true }],
             "a panel's global shortcut is titled as its exec is, an unknown one stays raw")
        T.eq(S.describe({ dispatcher: "global", arg: "other:thing" }), { title: "global other:thing", group: "other", raw: true },
             "another program's global shortcut stays a raw line")

        // Lua config (Hyprland 0.57: `HL.Dispatcher(...)` or a function): binds carry descriptions
        const luaBinds = S.parseBinds(lua.text())
        const luaRows = S.rows(luaBinds)
        T.eq(row(luaRows, "Super+D").title, "Launcher", "Lua description")
        T.eq(row(luaRows, "Super+D").group, "panels", "Lua description group")
        T.eq(row(luaRows, "Super+Shift+3").group, "workspaces", "Lua workspace group")
        T.eq(row(luaRows, "Super+Alt+Left").group, "windows", "Lua focus group")
        T.eq(row(luaRows, "Super+Right drag").title, "Resize window", "Lua mouse bind")
        T.eq(luaRows.filter(item => item.combo === "Super+Alt+Left drag").map(item => item.title), ["Move the notch"],
             "the notch's drag is one row: its drop, a release bind on the same combo, is not a second")
        T.eq(S.rows([{ modmask: 0, key: "mouse:272", release: true, non_consuming: true, has_description: true,
                       description: "Drop the notch", dispatcher: "__lua", arg: "" }]), [],
             "a release bind that only listens is no row")
        T.eq(row(luaRows, "Super+T").title, "Lua action", "Lua bind without description")
        T.eq([S.describe({ dispatcher: "HL.Dispatcher(global)", arg: "19" }).title, S.describe({ dispatcher: "__lua", arg: "" }).title],
             ["Lua action", "Lua action"], "a dispatcher object without a description, as before 0.57's `__lua`")
        // The passthrough submap's own binds are no rows of the main map.
        T.ok(luaBinds.some(bind => bind.submap === "passthrough"), "the fixture has a bind in the passthrough submap")
        T.eq(S.rows(luaBinds).length, S.rows(luaBinds.filter(bind => !bind.submap)).length, "and it makes no row")
        const luaGroups = S.grouped(luaRows, "")
        T.eq(titles(luaGroups, "workspaces"), titles(legacyGroups, "workspaces"), "Lua and legacy workspaces match")
        T.eq(titles(luaGroups, "panels"), titles(legacyGroups, "panels"), "Lua and legacy panels match")

        // Columns for the Super+F1 sheet, packed by weight (rows plus one heading)
        // so a short group does not leave a gap beside a long one.
        const sheet = [
            { id: "apps", rows: [1, 2, 3] },
            { id: "panels", rows: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11] },
            { id: "windows", rows: [1, 2, 3, 4, 5, 6, 7, 8, 9] },
            { id: "system", rows: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14] }
        ]
        const two = S.columnise(sheet, 2)
        T.eq(two.length, 2, "two columns asked for, two returned")
        const weigh = column => column.reduce((total, group) => total + group.rows.length + 1, 0)
        T.eq(two.map(weigh), [19, 22], "two columns come out level")
        T.eq(two[0].map(group => group.id), ["apps", "system"], "and each one reads in the declared order")
        T.eq(two[1].map(group => group.id), ["panels", "windows"], "not in the order they were placed")

        // Reading order alone would leave the two columns far apart in length.
        T.eq(Math.abs(weigh(two[0]) - weigh(two[1])) <= 3, true, "the two are within three rows of each other")

        const three = S.columnise(sheet, 3)
        T.eq(three.map(weigh), [15, 12, 14], "and three are level too")

        // The length is a promise: a sheet three wide with one group in it is
        // still three columns, so the caller can lay them out without
        // checking.
        T.eq(S.columnise([{ id: "apps", rows: [1] }], 3).map(column => column.length), [1, 0, 0], "empty columns are kept")
        T.eq(S.columnise([], 2).length, 2, "and so are all of them")
        T.eq(S.columnise(null, 2).length, 2, "nothing at all is not a crash")
        T.eq(S.columnise(sheet, 0).length, 1, "asking for no columns gives one")

        // A heading costs one row, which is what stops four groups of one
        // landing in a single column beside one group of four.
        const tiny = [{ rows: [1] }, { rows: [1] }, { rows: [1] }, { rows: [1] }]
        T.eq(S.columnise(tiny, 2).map(column => column.length), [2, 2], "singles are spread, not stacked")

        T.finish("ShortcutTest")
    }
}
