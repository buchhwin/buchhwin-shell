import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/audio/MicLogic.js" as M

// The microphone key mutes every microphone
// (services/audio/MicLogic.js).
ShellRoot {
    Component.onCompleted: {
        const mic = (name, muted) => ({ name: name, muted: muted })

        // A headset (the default) and the laptop's microphone, which an app opened:
        // the key mutes both, not the headset alone.
        let step = M.plan([mic("headset", false), mic("internal", false)], "headset", [])
        T.eq(step, { mute: true, changes: [{ name: "headset", muted: true }, { name: "internal", muted: true }],
                     remember: ["headset", "internal"] }, "both live: both go")
        step = M.plan([mic("headset", true), mic("internal", true)], "headset", step.remember)
        T.eq(step, { mute: false, changes: [{ name: "headset", muted: false }, { name: "internal", muted: false }],
                     remember: [] }, "pressed again: the two it muted come back")

        // The default muted by hand, the other live: the key still mutes,
        // and never turns on one that was muted before it.
        step = M.plan([mic("headset", true), mic("internal", false)], "headset", [])
        T.eq([step.mute, step.changes, step.remember], [true, [{ name: "internal", muted: true }], ["internal"]],
             "any live microphone: the press mutes")
        step = M.plan([mic("headset", true), mic("internal", true)], "headset", step.remember)
        T.eq(step.changes, [{ name: "headset", muted: false }, { name: "internal", muted: false }],
             "back: the one it muted and the default, which is the one meant for talking")
        step = M.plan([mic("headset", true), mic("internal", true), mic("usb", true)], "headset", ["internal"])
        T.eq(step.changes.map(change => change.name), ["headset", "internal"], "a microphone muted before stays muted")

        // A microphone whose state is not known yet counts as live.
        T.eq(M.plan([mic("headset", true), { name: "internal" }], "headset", []).mute, true, "unknown is live")
        // A remembered one that is gone, nameless entries, nothing at all.
        T.eq(M.plan([mic("headset", true)], "headset", ["unplugged"]).changes, [{ name: "headset", muted: false }],
             "a remembered microphone that is gone is skipped")
        T.eq(M.plan([null, { name: "" }, mic("a", false)], "a", null).changes, [{ name: "a", muted: true }], "nameless ones skipped")
        T.eq(M.plan([], "", []), { mute: false, changes: [], remember: [] }, "no microphones")

        // What the OSD says: the plain microphone display with one; with
        // more, that every one is off, or how many came back.
        T.eq([M.message(true, 0, 1), M.message(true, 0, 2), M.message(true, 0, 3)],
             ["", "All microphones muted", "All microphones muted"], "muted")
        T.eq([M.message(false, 1, 2), M.message(false, 2, 2), M.message(false, 3, 3)],
             ["", "2 microphones on", "3 microphones on"], "back on")
        // The OSD holds a press's message over the default input's mute
        // arriving after it; a press with none lets the plain display through,
        // even right after "All microphones muted".
        T.eq([M.messageHold("All microphones muted", 1000, 1400), M.messageHold("", 1000, 1400), M.messageHold(undefined, 1000, 1400)],
             [2400, 0, 0], "how long a message holds the microphone's display back")

        // What counts as a microphone in use.
        T.eq([M.isMonitorCapture({ "stream.capture.sink": "true" }), M.isMonitorCapture({ "stream.capture.sink": true }),
              M.isMonitorCapture({ "target.object": "alsa_output.pci.analog-stereo.monitor" }),
              M.isMonitorCapture({ "node.target": "test_null_sink.monitor" })],
             [true, true, true, true], "a recording of an output is no microphone")
        T.eq([M.isMonitorCapture({ "stream.capture.sink": "false", "target.object": "alsa_input.usb-headset" }),
              M.isMonitorCapture({}), M.isMonitorCapture(undefined), M.isMonitorCapture({ "target.object": "monitorish" })],
             [false, false, false, false], "a microphone, and a stream not bound yet, are")
        T.finish("MicKeyTest")
    }
}
