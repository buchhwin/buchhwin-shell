pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "shortcuts/ShortcutLogic.js" as Logic

// Settings > Shortcuts and the Super+F1 sheet: every key binding of the
// running compositor (`hyprctl -j binds`), read-only. Shortcuts are set in
// hypr/hyprland.lua.
Singleton {
    id: root

    property var binds: []
    property bool loading: false

    readonly property var rows: Logic.rows(binds)

    // A key a hint names, as hyprland.lua writes it ("SUPER + K"): "Super + K",
    // or "Super+K" compact.
    function keyHint(combo, compact) { return Logic.comboLabel(combo, compact === true) }
    function keyHintParts(combo) { return Logic.comboParts(combo) }
    function grouped(query) { return Logic.grouped(rows, query) }
    function rowKeys(list) { return Logic.rowKeys(list) }
    // The sheet's columns, packed by weight rather than laid out in a grid -
    // see `columnise` for why a grid leaves gaps.
    function columnise(list, count) { return Logic.columnise(list, count) }

    function refresh() {
        if (bindsProc.running) { refreshAgain.running = true; return }
        loading = true
        bindsProc.running = true
    }

    Process {
        id: bindsProc
        stderr: ErrorLog { label: "ShortcutService.bindsProc" }
        command: ["hyprctl", "-j", "binds"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.binds = Logic.parseBinds(text)
                root.loading = false
            }
        }
    }
    Timer { id: refreshAgain; interval: 100; onTriggered: root.refresh() }

    Connections {
        target: HyprlandService
        function onConfigReloaded() { root.refresh() }
    }
}
