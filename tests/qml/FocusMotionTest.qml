import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/appearance/FocusMotionLogic.js" as E

// What Focus's quieter motion runs (services/appearance/FocusMotionLogic.js).
ShellRoot {
    Component.onCompleted: {
        T.eq([E.animationMode("full", true), E.animationMode("reduced", true), E.animationMode("off", true)],
             ["reduced", "reduced", "off"], "Full runs as Reduced, the calmer ones stay")
        T.eq([E.animationMode("full", false), E.animationMode("off", false)], ["full", "off"], "not reduced: the user's own")
        T.eq(E.animationMode("full", "yes"), "full", "only true reduces")
        T.finish("FocusMotionTest")
    }
}
