import Quickshell
import QtQuick
import qs.shell.osd
import "Harness.js" as T

// What the on-screen display shows and when (shell/osd/OsdFlow.qml), driven with plain values
// in place of the services Osd.qml feeds it from: the arming at start, desktop.osd, the lock,
// a panel with the same control, the settling after a new default device, the microphone
// message's hold, and the quiet a write with its own level beside it asks for.
ShellRoot {
    id: root

    OsdFlow {
        id: flow
        armDelay: 100
        settleTime: 300
        timeout: 5000
    }

    readonly property var speakers: ({ name: "speakers" })
    readonly property var headset: ({ name: "headset" })
    readonly property var builtinMic: ({ name: "built-in mic" })

    function reset() {
        flow.showing = false
        flow.kind = ""
    }

    property int step: 0
    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            switch (root.step++) {
            case 0:
                // ---- before the services settle -----------------------------------
                flow.volumeMoved(root.speakers)
                T.eq(flow.showing, false, "the values reported at start show nothing")
                flow.showMessage("Dock on", "x")
                T.eq([flow.showing, flow.kind, flow.message], [true, "message", "Dock on"], "a message needs no arming")
                root.reset()
                break
            case 5:
                T.eq(flow.armed, true, "armed after the start's quiet")
                // ---- a key ------------------------------------------------------------
                flow.volumeMoved(root.speakers)
                T.eq([flow.showing, flow.kind], [true, "volume"], "the first sink is where it starts: a key shows the volume")
                root.reset()
                flow.brightnessMoved()
                T.eq(flow.kind, "brightness", "the brightness keys show theirs")
                root.reset()

                // ---- desktop.osd off, and the lock -------------------------------------
                flow.osdOn = false
                flow.volumeMoved(root.speakers)
                flow.showMessage("Zoom off", "x")
                T.eq(flow.showing, false, "switched off: neither a level nor a message")
                flow.osdOn = true
                flow.locked = true
                flow.volumeMoved(root.speakers)
                flow.showMessage("Zoom off", "x")
                T.eq(flow.showing, false, "under the lock: nothing")
                flow.locked = false
                flow.volumeMoved(root.speakers)
                T.eq(flow.showing, true, "unlocked: back")
                flow.locked = true
                T.eq(flow.showing, false, "one on show goes as the lock comes")
                flow.locked = false

                // ---- a panel with the same control ---------------------------------------
                flow.active = "volumePopup"
                flow.volumeMoved(root.speakers)
                T.eq(flow.showing, false, "the volume popup shows the volume itself")
                flow.brightnessMoved()
                T.eq(flow.kind, "brightness", "but not the brightness")
                root.reset()
                flow.active = ""

                // ---- quiet writes ------------------------------------------------------------
                flow.audioQuietUntil = Date.now() + 10000
                flow.volumeMoved(root.speakers)
                flow.micMoved(root.builtinMic)
                T.eq(flow.showing, false, "Settings → Audio's slider and mute: neither the volume nor the microphone")
                flow.audioQuietUntil = 0
                flow.brightnessQuietUntil = Date.now() + 10000
                flow.brightnessMoved()
                T.eq(flow.showing, false, "the idle dim's own change shows nothing")
                flow.brightnessQuietUntil = 0

                // ---- a new default device --------------------------------------------------
                flow.volumeMoved(root.headset)
                T.eq(flow.showing, false, "headphones taking over: their volume is not news")
                flow.volumeMoved(root.headset)
                T.eq(flow.showing, false, "nor while they settle")
                break
            case 20:
                flow.volumeMoved(root.headset)
                T.eq([flow.showing, flow.kind], [true, "volume"], "settled: a key shows again")
                root.reset()

                // ---- the microphone key's message ------------------------------------------
                flow.microphonesSet(true, 2, 2)
                T.eq([flow.kind, flow.message], ["message", "All microphones muted"], "the press says what it did")
                flow.micMoved(root.builtinMic)
                T.eq(flow.kind, "message", "the default input's own mute after it does not replace it")
                root.reset()
                flow.microphonesSet(false, 1, 2)
                T.eq(flow.showing, false, "one microphone back: no message")
                flow.micMoved(root.builtinMic)
                T.eq(flow.kind, "mic", "and the plain display shows, the hold ended")
                T.finish("OsdFlowTest")
                root.step = 1000
                break
            }
        }
    }
}
