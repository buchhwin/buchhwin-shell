import Quickshell
import QtQuick
import "Harness.js" as T
import "../../shell/osd/OsdLogic.js" as O

// When the on-screen display keeps quiet (shell/osd/OsdLogic.js): per kind
// for the panel that is open, and a settling time after the default device
// changes.
ShellRoot {
    Component.onCompleted: {
        // ---- a panel that shows the same control ----------------------------
        const tiles = ["wifi", "brightness", "battery", "audio"]
        T.eq(O.suppressed("volume", "volumePopup", tiles), true, "the volume popup has the volume")
        T.eq(O.suppressed("mic", "volumePopup", tiles), true, "and the microphone switch")
        T.eq(O.suppressed("brightness", "volumePopup", tiles), false, "but no brightness: the keys show it")
        T.eq(O.suppressed("volume", "controlCenter", tiles), true, "the control center with an audio tile has the volume")
        T.eq(O.suppressed("brightness", "controlCenter", tiles), true, "and with a brightness tile the brightness")
        T.eq(O.suppressed("mic", "controlCenter", tiles), false, "no microphone tile: the mic key shows")
        T.eq(O.suppressed("volume", "controlCenter", ["wifi"]), false, "a control center without the audio tile")
        T.eq(O.suppressed("brightness", "controlCenter", ["wifi"]), false, "nor the brightness one")
        T.eq(O.suppressed("volume", "controlCenter", undefined), false, "no tiles known")
        T.eq(O.suppressed("volume", "", tiles), false, "no panel open")
        T.eq(O.suppressed("volume", "launcher", tiles), false, "a panel without the control")
        T.eq(O.suppressed("volume", "controlCenter", tiles, ""), true, "the overview is where the tiles are")
        T.eq(O.suppressed("mic", "controlCenter", ["wifi"], "audio"), true, "the control center's audio page has the microphone")
        T.eq(O.suppressed("volume", "controlCenter", ["wifi"], "audio"), true, "and the volume, without an audio tile")
        T.eq(O.suppressed("brightness", "controlCenter", ["wifi"], "audio"), false, "but not the brightness")
        T.eq(O.suppressed("brightness", "controlCenter", tiles, "audio"), false, "nor with a brightness tile behind the page")
        T.eq(["volume", "brightness", "mic"].map(kind => O.suppressed(kind, "controlCenter", tiles, "network")),
             [false, false, false], "another page hides the tiles: every key shows its OSD")
        T.eq(O.suppressed("mic", "launcher", tiles, "audio"), false, "the page counts only while the control center is the panel")

        // ---- a default device that changes ---------------------------------
        const headset = { name: "headset" }
        const builtin = { name: "built-in" }
        T.eq(O.deviceChanged(null, builtin, false), false, "the first device the shell meets is where it starts")
        T.eq(O.deviceChanged(builtin, headset, true), true, "a headset taking over is not the user's doing")
        T.eq(O.deviceChanged(headset, null, true), true, "nor one unplugged with nothing in its place")
        T.eq(O.deviceChanged(null, builtin, true), true, "nor the device that comes back after it")
        T.eq(O.deviceChanged(builtin, builtin, true), false, "the same device is no change")

        // ---- how far from the screen's sides ---------------------------------
        T.eq(O.sideMargin(null, 1920, 16), 16, "no origin: the screen margin")
        T.eq(O.sideMargin({ x: 900, y: 0, width: 120, height: 30 }, 1920, 16), 16, "out of the middle: the margin")
        T.eq(O.sideMargin({ x: 1700, y: 0, width: 40, height: 30 }, 1920, 16), 16, "near a side: the margin")
        T.eq(O.sideMargin({ x: 8, y: 0, width: 300, height: 34 }, 1920, 16), 8, "a notch closer to the edge than the margin")
        T.eq(O.sideMargin({ x: -4, y: 0, width: 40, height: 30 }, 1920, 16), 0, "never less than 0")

        T.finish("OsdTest")
    }
}
