import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/settings/DockPageLogic.js" as D
import "../../services/LayoutLogic.js" as L

// Settings > Dock's logic (services/settings/DockPageLogic.js): the pin
// list's rows.
ShellRoot {
    Component.onCompleted: {
        // ---- the pin list ------------------------------------------------------
        T.eq(D.pinRow("org.kde.dolphin", { name: "Dolphin", icon: "system-file-manager" }, true),
             { pin: "org.kde.dolphin", name: "Dolphin", subtitle: "", icon: "system-file-manager", settings: false, missing: false },
             "an installed app by its name and icon")
        const gone = D.pinRow("brave-abc-Default", null, true)
        T.eq([gone.name, gone.subtitle, gone.missing], ["brave-abc-Default", "Not installed", true],
             "an app that is gone: by its id, and said so - the dock draws nothing for it")
        T.eq(D.pinRow("@terminal", { name: "Alacritty", icon: "Alacritty" }, true).subtitle, "Default terminal", "a default by the app it is now")
        const unread = D.pinRow("@browser", null, false)
        T.eq([unread.name, unread.subtitle, unread.missing], ["Browser", "Default browser", false],
             "a default not looked up yet is not missing")
        const unset = D.pinRow("@files", null, true)
        T.eq([unset.subtitle, unset.missing], ["Default file manager - none found", true], "a default with no app")
        T.eq([D.pinRow("@settings", null, false).name, D.pinRow("@settings", null, false).settings], ["Settings", true],
             "the shell's Settings")
        T.eq([D.stepTarget(0, -1, 4), D.stepTarget(0, 1, 4), D.stepTarget(3, 1, 4), D.stepTarget(2, -1, 4), D.stepTarget(5, 1, 4)],
             [-1, 1, -1, 1, -1], "earlier and later stop at the ends")
        // dockPinAt takes the pin out and puts it back at the index, so the
        // step target is where it ends up.
        const pinned = { left: [], center: [], right: [], pins: ["a", "b", "c", "d"] }
        T.eq(L.dockPinAt(pinned, "c", D.stepTarget(2, -1, 4)).pins, ["a", "c", "b", "d"], "earlier swaps with the one before")
        T.eq(L.dockPinAt(pinned, "b", D.stepTarget(1, 1, 4)).pins, ["a", "c", "b", "d"], "later with the one after")

        T.finish("SettingsDockTest")
    }
}
