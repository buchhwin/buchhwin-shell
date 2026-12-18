import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/power/LidLogic.js" as Lid

// What IdleService does with the lid beyond its own switch: a dock coming or
// going with the lid shut, an undock while the screens are off for idleness,
// and a wake with the lid still shut.
ShellRoot {
    function state(extra) {
        return Object.assign({ lidShut: true, docked: false, onBattery: false, screenOff: false }, extra || {})
    }

    Component.onCompleted: {
        T.eq([Lid.dockChange(false, true, false), Lid.dockChange(false, false, false), Lid.dockChange(false, false, true)],
             ["", "", ""], "with the lid open a dock changes nothing")
        T.eq([Lid.dockChange(true, true, false), Lid.dockChange(true, true, true)], ["panel", "panel"],
             "docked with the lid shut: the panel goes off, screens on or off")
        T.eq(Lid.dockChange(true, false, false), "apply", "undocked with the lid shut: the lid action")
        T.eq(Lid.dockChange(true, false, true), "wait",
             "undocked while the screens are off for idleness: a dock may drop its screens then, so it waits")

        // The wait ends with the charger gone too, or with the screens back and no dock.
        T.eq([Lid.undockSettles("battery", state({ onBattery: true, screenOff: true })),
              Lid.undockSettles("battery", state({ onBattery: false, screenOff: true }))],
             [true, false], "the charger gone too says the laptop left; still on it says nothing")
        T.eq([Lid.undockSettles("screens", state()), Lid.undockSettles("screens", state({ screenOff: true }))],
             [true, false], "screens back on and still no dock says it too")
        T.eq([Lid.undockSettles("battery", state({ onBattery: true, docked: true })),
              Lid.undockSettles("screens", state({ docked: true })),
              Lid.undockSettles("battery", state({ onBattery: true, lidShut: false })),
              Lid.undockSettles("screens", state({ lidShut: false })),
              Lid.undockSettles("", state({ onBattery: true })), Lid.undockSettles("screens", undefined)],
             [false, false, false, false, false, false], "docked again or the lid opened: nothing applies")

        // A wake with the lid still shut sleeps again; anything else stays awake.
        T.eq(Lid.resumeSleeps(true, true, { suspend: true }), true, "shut before and after a wake, with Sleep as the lid action")
        T.eq([Lid.resumeSleeps(true, false, { suspend: true }), Lid.resumeSleeps(false, true, { suspend: true }),
              Lid.resumeSleeps(true, true, { suspend: false, lock: true }), Lid.resumeSleeps(true, true, null),
              Lid.resumeSleeps(true, undefined, { suspend: true })],
             [false, false, false, false, false],
             "opened, not shut when it slept, a lid action without Sleep (or at a desk), or UPower unread: no sleep")
        T.finish("LidTest")
    }
}
