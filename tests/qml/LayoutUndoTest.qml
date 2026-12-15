import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// What LayoutService.undo puts back besides the dock a step holds - pure, so
// it runs without the service: the settings the step's own change took
// along. Until round 26 the stack held every edit of the layout editor, and
// this test asked which place a step undid, how the profiles' states came
// back and what a step of one desktop brought back; the dock's steps are all
// that is left.
ShellRoot {
    Component.onCompleted: {
        // A dock preset's step carries the dock.* options it changed, and
        // whether the dock was on. Undone, the layout came back and the
        // taskbar's options stayed: the old dock stretched along the whole
        // edge with a reserved zone.
        const presetStep = { dock: {}, settings: { "dock.visibility": "intellihide", "dock.span": "fit", "dock.iconSize": 48,
                                                   "dock.margin": 8, "dock.enabled": false } }
        T.eq(L.undoSettings(presetStep),
             { "dock.visibility": "intellihide", "dock.span": "fit", "dock.iconSize": 48, "dock.margin": 8, "dock.enabled": false },
             "a preset undone: the dock's options, the dock off again")
        T.eq(L.undoSettings({ dock: {} }), {}, "a pin's step: nothing - Settings > Dock since is not taken back")
        T.eq(L.undoSettings({ settings: { "dock.span": null } }), {}, "nothing for a value that is not there")
        T.eq(L.undoSettings(null), {}, "no step, nothing")

        T.finish("LayoutUndoTest")
    }
}
