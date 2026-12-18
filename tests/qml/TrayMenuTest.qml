import Quickshell
import QtQuick
import "Harness.js" as T
import "../../shell/components/TrayMenuLogic.js" as Menu

// A tray menu's labels: the mnemonic marker of DBusMenu goes, a doubled
// underscore is the underscore it stands for. Its submenu stack: an entry with
// children opens under its label, Back pops a level and at the top is done, a
// leaf is triggered and done, a greyed entry or a separator does nothing.
ShellRoot {
    Component.onCompleted: {
        T.eq(Menu.label("_Open"), "Open", "the mnemonic marker goes")
        T.eq(Menu.label("Save _As"), "Save As", "inside the label too")
        T.eq(Menu.label("Save__As"), "Save_As", "two underscores are one")
        T.eq(Menu.label("snake__case_name"), "snake_casename", "and a marker beside them still goes")
        T.eq(Menu.label("a _ b"), "a _ b", "an underscore before a space is a character")
        T.eq(Menu.label("trailing_"), "trailing_", "and so is one at the end")
        T.eq(Menu.label("____"), "__", "a run of four is two")
        T.eq(Menu.label(undefined), "", "no text, no label")

        const sub = { text: "_Recent", hasChildren: true, enabled: true, isSeparator: false }
        const leaf = { text: "_Quit", hasChildren: false, enabled: true, isSeparator: false }
        let move = Menu.choose([], sub)
        T.eq(move.stack.length, 1, "a submenu opens on the stack")
        T.eq(move.stack[0].handle, sub, "with its entry as the handle")
        T.eq(move.stack[0].text, "Recent", "under its label")
        T.ok(!move.trigger && !move.done, "and the menu stays")
        const deeper = Menu.choose(move.stack, { text: "More", hasChildren: true, enabled: true })
        T.eq(deeper.stack.length, 2, "a submenu in a submenu goes one deeper")
        move = Menu.choose(move.stack, leaf)
        T.ok(move.trigger && move.done, "a leaf is triggered and the menu is done")
        T.eq(move.stack.length, 1, "without a change to the stack")
        move = Menu.choose([], { text: "Previous", hasChildren: false, enabled: false })
        T.ok(!move.trigger && !move.done && move.stack.length === 0, "a greyed entry does nothing")
        move = Menu.choose([], { text: "More", hasChildren: true, enabled: false })
        T.eq(move.stack.length, 0, "nor a greyed submenu")
        move = Menu.choose([], { isSeparator: true, enabled: true })
        T.ok(!move.trigger && !move.done, "nor a separator")
        let back = Menu.back(deeper.stack)
        T.ok(!back.done && back.stack.length === 1 && back.stack[0].text === "Recent", "Back pops one level")
        back = Menu.back(back.stack)
        T.ok(!back.done && back.stack.length === 0, "and the next one to the top")
        T.ok(Menu.back([]).done, "Back at the top is done")
        T.finish("TrayMenuTest")
    }
}
