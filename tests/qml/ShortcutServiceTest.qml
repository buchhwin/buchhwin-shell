import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T

// What the Super+F1 sheet and Settings > Shortcuts wait on and are keyed by (the sheet is a
// layer panel and cannot be built offscreen; ShortcutsPageTest builds the page):
// - `loading` holds only while hyprctl is asked: a read that brings no binds (here hyprctl
//   reaches no compositor) ends it, so neither says "Loading …" for good;
// - the same answer again leaves `binds` alone, so no list built from them is built again.
ShellRoot {
    id: root
    Component.onCompleted: {
        ShortcutService.refresh()
        T.eq(ShortcutService.loading, true, "loading while hyprctl is asked")
        T.waitUntil(root, () => !ShortcutService.loading, 5000, done => {
            T.ok(done, "a read that brought nothing still ends the wait")
            T.eq(ShortcutService.binds, [], "and there are no binds")
            root.sameAnswer()
        })
    }

    function sameAnswer() {
        const binds = ShortcutService.binds
        ShortcutService.refresh()
        T.waitUntil(root, () => !ShortcutService.loading, 5000, done => {
            T.ok(done, "a second read ends too")
            T.ok(ShortcutService.binds === binds, "the same answer again leaves the binds as they were")
            T.finish("ShortcutServiceTest")
        })
    }

}
