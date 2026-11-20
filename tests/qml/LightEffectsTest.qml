import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/power/EffectsLogic.js" as E
import "../../services/power/PowerSourceLogic.js" as P

// What Focus's quieter motion runs (services/power/EffectsLogic.js); the
// lighter effects on battery went in round 23.
ShellRoot {
    Component.onCompleted: {
        T.eq([E.animationMode("full", true), E.animationMode("reduced", true), E.animationMode("off", true)],
             ["reduced", "reduced", "off"], "Full runs as Reduced, the calmer ones stay")
        T.eq([E.animationMode("full", false), E.animationMode("off", false)], ["full", "off"], "not reduced: the user's own")
        T.eq(E.animationMode("full", "yes"), "full", "only true reduces")
        T.ok(P.KEYS.indexOf("effects") < 0, "no lighter effects per power source any more")
        T.finish("LightEffectsTest")
    }
}
