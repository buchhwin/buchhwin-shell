import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/overview/OverviewLogic.js" as O

ShellRoot {
    // `hyprctl -j --batch "clients; monitors; workspaces"` as Hyprland 0.56
    // answers it, titles and the monitor's maker made up.
    FileView { id: batch; path: Qt.resolvedUrl("../fixtures/hypr-batch-overview.txt").toString().replace("file://", ""); blockLoading: true }

    Component.onCompleted: {
        const monitors = [
            { id: 0, name: "eDP-1", x: 0, y: 0, width: 2880, height: 1800, scale: 1.5, transform: 0, focused: true, activeWorkspace: { id: 1 } },
            { id: 1, name: "DP-1", x: 1920, y: 0, width: 1920, height: 1080, scale: 1, transform: 1, focused: false, activeWorkspace: { id: 3 } }
        ]
        const clients = [
            { address: "0xa", title: "Brave", class: "brave-browser", at: [0, 0], size: [960, 1200], workspace: { id: 1, name: "1" }, monitor: 0, focusHistoryID: 1 },
            { address: "0xb", title: "Kitty", class: "kitty", at: [960, 600], size: [960, 600], workspace: { id: 1, name: "1" }, monitor: 0, focusHistoryID: 0 },
            { address: "0xc", title: "Notes", class: "org.kde.kate", at: [1920, 0], size: [1920, 1080], workspace: { id: 3, name: "3" }, monitor: 1, focusHistoryID: 2 },
            { address: "0xd", title: "Scratch", class: "x", at: [0, 0], size: [10, 10], workspace: { id: -98, name: "special" }, monitor: 0 },
            { address: "0xe", title: "Hidden", class: "x", at: [0, 0], size: [10, 10], workspace: { id: 1, name: "1" }, monitor: 0, hidden: true },
            { address: "0xf", title: "", class: "xwaylandvideobridge", at: [0, 0], size: [1896, 1138], workspace: { id: 1, name: "1" }, monitor: 0, focusHistoryID: 3 }
        ]
        const workspaces = [{ id: 1, name: "1", monitorID: 0 }, { id: 2, name: "2", monitorID: 0 }, { id: 3, name: "3", monitorID: 1 }]
        const model = O.build(clients, monitors, workspaces)
        T.eq(model.map(w => w.id), [1, 2, 3], "regular workspaces sorted, special skipped")
        T.eq(model[0].windows.map(w => w.title), ["Brave", "Kitty"], "hidden and helper windows skipped, most recent on top")
        T.eq([model[0].windows[1].x, model[0].windows[1].y, model[0].windows[1].width], [0.5, 0.5, 0.5], "positions relative to the logical monitor")
        T.near(model[2].aspect, 1920 / 1080, "rotated monitor aspect", 1e-9)
        T.eq([model[0].active, model[1].active, model[2].active], [true, false, true], "active workspaces per monitor")
        T.eq(model[2].monitor, "DP-1", "monitor name")
        T.eq([O.matches(model[2].windows[0], "KATE"), O.matches(model[0].windows[0], "KATE")], [true, false],
             "search matches class case-insensitively")
        T.eq(O.normalizeAddress("0xABC"), "abc", "address normalisation")
        // The title as it is now, where one is known: the batch's is from its last read.
        const brave = model[0].windows[0]
        const live = {}
        live[O.normalizeAddress(brave.address)] = "Release notes"
        T.eq([O.matches(brave, "release", live), O.matches(brave, "release"), O.matches(brave, "brave", {})], [true, false, true],
             "search reads the live title over the read one")
        // ---- what exists, as the indicator shows it -------------------------

        // A workspace with no windows left does not exist, here as in the
        // indicator.
        const holedClients = [
            { address: "0x1", title: "a", class: "a", workspace: { id: 1, name: "1" }, monitor: 0,
              at: [0, 0], size: [100, 100], mapped: true },
            { address: "0x2", title: "b", class: "b", workspace: { id: 3, name: "3" }, monitor: 0,
              at: [0, 0], size: [100, 100], mapped: true }
        ]
        const screens = [{ id: 0, name: "DP-1", x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0,
                           activeWorkspace: { id: 1 } }]
        const spaces = [{ id: 1, name: "1", monitorID: 0 }, { id: 3, name: "3", monitorID: 0 }]

        const withHole = O.build(holedClients, screens, spaces)
        T.eq(withHole.map(item => item.id), [1, 3], "the overview shows what exists, hole and all")
        T.eq(O.build([], screens, []).length, 0, "an empty desktop is nothing")

        // ---- gathered by monitor -----------------------------------------
        // One row per monitor, in the Displays page's monitor order.
        const three = [
            { id: 0, name: "DP-3", x: 0, y: 0, width: 3840, height: 2160, scale: 1.5, transform: 0, focused: false, activeWorkspace: { id: 1 } },
            { id: 1, name: "DP-1", x: 2560, y: 0, width: 3840, height: 2160, scale: 1.5, transform: 0, focused: true, activeWorkspace: { id: 11 } },
            { id: 2, name: "DP-2", x: 5120, y: 0, width: 1920, height: 1080, scale: 1, transform: 3, focused: false, activeWorkspace: { id: 21 } }
        ]
        const spread = O.build([], three,
            [{ id: 1, name: "1", monitorID: 0 }, { id: 2, name: "2", monitorID: 0 }, { id: 11, name: "11", monitorID: 1 },
             { id: 12, name: "12", monitorID: 1 }, { id: 21, name: "21", monitorID: 2 }, { id: 22, name: "22", monitorID: 2 }])
        T.eq(spread.map(w => w.monitor), ["DP-3", "DP-3", "DP-1", "DP-1", "DP-2", "DP-2"], "each on its monitor")
        T.eq(spread.map(w => w.label), ["1", "2", "1", "2", "1", "2"], "labelled as each monitor's own")

        const rows = O.groups(spread, three)
        // Left to right, whichever screen has the focus, so the order is the same at
        // every open; the focused row is drawn in the accent.
        T.eq(rows.map(row => row.monitor), ["DP-3", "DP-1", "DP-2"], "the rows are the monitors, left to right")
        T.eq(rows.map(row => row.number), [1, 2, 3], "numbered the way they stand")
        T.eq(rows.map(row => row.focused), [false, true, false], "and the focused one is marked, not moved")
        T.eq(rows.map(row => row.workspaces.map(w => w.id)), [[1, 2], [11, 12], [21, 22]], "each row its own")
        T.near(rows[2].aspect, 1920 / 1080, "a rotated screen's row gets its own shape", 1e-9)
        T.near(rows[0].aspect, 2160 / 3840, "and a landscape one gets its", 1e-9)

        // A workspace on a monitor the list does not know keeps a row rather
        // than vanishing from the overview.
        const stray = O.build([], three, [{ id: 5, name: "5", monitorID: 9 }])
        T.eq(O.groups(stray, three).length >= 1, true, "an unknown monitor still produces rows")
        T.eq(O.groups([{ id: 5, monitor: "GONE", windows: [] }], three).map(row => row.monitor),
             ["DP-3", "DP-1", "DP-2", ""], "and the homeless one is last, not lost")

        // ---- the "New workspace" card of each row --------------------------

        // Every row offers the next free number of its own block.
        T.eq(rows.map(row => row.newCard ? row.newCard.id : -1), [3, 13, 23], "each row offers its own block's next number")
        T.ok(rows.every(row => row.newCard && row.newCard.placeholder === true && row.newCard.monitor === row.monitor
                        && row.newCard.aspect === row.aspect), "shaped and placed like its row")
        // A full block offers no card (its "+" would name a workspace that exists), and the
        // homeless row offers a number no row has.
        const full = []
        for (let id = 1; id <= 10; ++id) full.push({ id: id, monitor: "DP-3", windows: [] })
        T.eq(O.groups(full.concat([{ id: 11, monitor: "DP-1", windows: [] }]), three).map(row => row.newCard ? row.newCard.id : -1),
             [-1, 12, 21], "a full block has no new card")
        T.eq(O.nextFreeIn(full, 0), 0, "and its next free number is none")
        const homeless = O.groups([{ id: 1, monitor: "DP-3", windows: [] }, { id: 5, monitor: "GONE", windows: [] }], three)
        T.eq(homeless[3].newCard.id, 2, "the homeless row's card skips the numbers other rows have")
        T.eq(O.groups(full.concat([{ id: 30, monitor: "GONE", windows: [] }]), three)[3].newCard, null,
             "and offers none when the first block is full")
        // ---- the rows' headings ------------------------------------------------

        T.eq(O.monitorTitle({ name: "DP-8", model: "DELL U2720Q" }), "DELL U2720Q", "a monitor that names its model goes by it")
        T.eq([O.monitorTitle({ name: "eDP-1", model: "0x41B5" }), O.monitorTitle({ name: "DP-1", model: "" }),
              O.monitorTitle({ name: "DP-2" }), O.monitorTitle({ name: "DP-3", model: "  " })],
             ["eDP-1", "DP-1", "DP-2", "DP-3"], "a bare product code or none is the connector")
        T.eq(O.groups(spread, three.map(m => Object.assign({ model: m.name === "DP-1" ? "Example 27Q" : "" }, m))).map(row => row.title),
             ["DP-3", "Example 27Q", "DP-2"], "each row carries its title")

        // ---- one hyprctl for the three answers ------------------------------

        const answer = O.parseBatch(batch.text(), ["clients", "monitors", "workspaces"])
        T.ok(answer !== null, "the batch answer splits into its three documents")
        if (answer) {
            T.eq([answer.clients.length, answer.monitors.length, answer.workspaces.length], [2, 1, 2], "clients, monitors, workspaces")
            T.eq(answer.monitors[0].name, "eDP-1", "in the order they were asked for")
            const built = O.build(answer.clients, answer.monitors, answer.workspaces)
            T.eq(built.map(w => w.windows.length), [1, 1], "and they build the overview as the three calls did")
        }
        T.eq(O.parseBatch(batch.text(), ["clients", "monitors"]), null, "three documents for two names is no answer")
        T.eq(O.parseBatch("[1]\n\n\n{broken", ["a", "b"]), null, "nor is a broken one")
        T.eq([O.parseBatch("", ["a"]), O.parseBatch(null, ["a"]), O.parseBatch("[]", [])], [null, null, null], "nor nothing")
        T.eq(O.parseBatch("[{\n    \"a\": 1\n}]\n\n\n{\n    \"b\": \"x y\"\n}\n", ["clients", "active"]),
             { clients: [{ a: 1 }], active: { b: "x y" } }, "two documents, as the switcher asks for them")
        T.eq(O.parseBatch("[]\n\n\n{}\n", ["clients", "active"]), { clients: [], active: {} },
             "no window focused is an empty object")
        // Refused for good only when the answer is JSON in another shape; an error or nothing
        // (Hyprland busy or reloading) is refused for that load only.
        T.eq([O.batchIsJson("[1]\n{2}"), O.batchIsJson("  {\"a\": 1}"), O.batchIsJson("Couldn't connect to the socket"),
              O.batchIsJson(""), O.batchIsJson(null)], [true, true, false, false, false], "a JSON answer in another shape")

        T.finish("OverviewTest")
    }
}
