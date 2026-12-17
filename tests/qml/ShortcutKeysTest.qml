import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/shortcuts/ShortcutLogic.js" as L

// Hints that name a key (ShortcutService.keyHint): the combination as
// hypr/hyprland.lua writes it, in the words the sheet uses.
ShellRoot {
    Component.onCompleted: {
        const spaced = { "SUPER + K": "Super + K", "SUPER + M": "Super + M", "SUPER + V": "Super + V",
                         "SUPER + SHIFT + D": "Super + Shift + D",
                         "SUPER + CTRL + R": "Super + Ctrl + R" }
        const compact = { "SUPER + L": "Super+L", "SUPER + SHIFT + C": "Super+Shift+C",
                          "SUPER + B": "Super+B", "SUPER + E": "Super+E", "SUPER + RETURN": "Super+Enter",
                          "SUPER + F1": "Super+F1", "SUPER + I": "Super+I", "SUPER + 3": "Super+3" }
        for (const combo of Object.keys(spaced)) T.eq(L.comboLabel(combo), spaced[combo], "hint for " + combo)
        for (const combo of Object.keys(compact)) T.eq(L.comboLabel(combo, true), compact[combo], "compact hint for " + combo)
        T.eq([L.comboParts("SUPER + D"), L.comboParts("SUPER + ALT + P"), L.comboParts("SUPER + F1")],
             [["Super", "D"], ["Super", "Alt", "P"], ["Super", "F1"]], "key chips")
        T.eq(L.comboLabel("SHIFT + SUPER + PERIOD", true), "Super+Shift+.", "modifiers in display order, keys by their sheet names")
        T.eq([L.comboLabel(""), L.comboParts("SUPER + ")], ["", []], "no key, no hint")

        // Every combination a hint asks for is one hyprland.lua binds.
        const text = config.text()
        for (const combo of Object.keys(spaced).concat(Object.keys(compact)).concat(["SUPER + D", "SUPER + O"]))
            T.ok(text.indexOf('keyFor("' + combo + '")') >= 0, combo + " is a built-in shortcut")

        T.finish("ShortcutKeysTest")
    }

    FileView { id: config; path: Qt.resolvedUrl("../../hypr/hyprland.lua").toString().replace("file://", ""); blockLoading: true }
}
