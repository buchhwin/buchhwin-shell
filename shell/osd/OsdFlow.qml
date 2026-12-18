import Quickshell
import QtQuick
import qs.theme
import "OsdLogic.js" as Logic
import "../../services/audio/MicLogic.js" as MicLogic

// What the on-screen display shows and when, for shell/osd/Osd.qml, which draws it and feeds
// this from the services: the arming at start, desktop.osd, the lock, the panel that already
// shows a control, the settling after a new default device, the microphone message's hold and
// the quiet a write from a control with its own level asks for. Plain values in, so a test
// can drive it (OsdFlowTest).
Scope {
    id: flow

    // ---- what Osd hands in ----------------------------------------------------
    property bool osdOn: true                // desktop.osd
    property bool locked: false              // LockStateService.locked
    property string active: ""               // PanelService.active
    property var quickTypes: []              // LayoutService.quickTypes
    property string page: ""               // AudioService.controlCenterPage
    property real audioQuietUntil: 0         // AudioService.quietUntil
    property real brightnessQuietUntil: 0    // BrightnessService.quietUntil
    property int timeout: Metrics.osdTimeout
    property int armDelay: Animations.startupQuiet
    property int settleTime: Animations.sinkSettle

    // ---- what it shows ----------------------------------------------------------
    property string kind: ""           // volume | mic | brightness | message
    property string message: ""
    property string messageIcon: ""
    property bool showing: false
    property bool armed: false

    function show(nextKind) {
        if (!armed || !osdOn || locked) return
        if (Logic.suppressed(nextKind, active, quickTypes, page)) return
        kind = nextKind
        showing = true
        hideTimer.restart()
    }

    // A message is the answer to something the user just pressed, so it shows
    // even while a panel is open and without waiting for the arming timer.
    function showMessage(text, glyph) {
        if (!osdOn || locked) return
        message = text
        messageIcon = glyph
        kind = "message"
        showing = true
        hideTimer.restart()
    }

    Timer {
        id: hideTimer
        interval: flow.timeout
        onTriggered: flow.showing = false
    }
    // Under the session lock nobody sees it: a volume key or a message shows
    // nothing there, and one on show goes as the lock comes.
    onLockedChanged: {
        if (!locked) return
        hideTimer.stop()
        showing = false
    }
    // Ignore the initial values reported while services start.
    Timer { interval: flow.armDelay; running: true; onTriggered: flow.armed = true }

    // A new output (headphones over Bluetooth, a dock) comes with its own volume, and the
    // jump to it is not something the user did: two seconds of quiet after the default sink
    // changes, so the OSD only answers a key. The sink is compared rather than its own
    // signal waited for: which of "sink" and "volume" is notified first is not promised.
    // The same for the input: a headset unplugged leaves no source or another microphone,
    // whose mute state differs.
    Timer { id: sinkSettling; interval: flow.settleTime }
    Timer { id: sourceSettling; interval: flow.settleTime }
    property var lastSink: null
    property bool sinkSeen: false
    property var lastSource: null
    property bool sourceSeen: false
    function volumeMoved(sink) {
        if (sink !== lastSink) {
            const changed = Logic.deviceChanged(lastSink, sink, sinkSeen)
            lastSink = sink
            sinkSeen = sinkSeen || sink !== null
            if (changed) { sinkSettling.restart(); return }
        }
        // Settings → Audio's slider and mute show the level beside them (AudioService.quietUntil).
        if (!sinkSettling.running && Date.now() >= audioQuietUntil) show("volume")
    }
    function micMoved(source) {
        if (source !== lastSource) {
            const changed = Logic.deviceChanged(lastSource, source, sourceSeen)
            lastSource = source
            sourceSeen = sourceSeen || source !== null
            if (changed) { sourceSettling.restart(); return }
        }
        // The microphone key's own message ("All microphones muted") is
        // what the press said; the default input's mute arriving a moment
        // later must not replace it with the plain display.
        if (Date.now() < micMessageUntil) return
        if (!sourceSettling.running && Date.now() >= audioQuietUntil) show("mic")
    }
    property real micMessageUntil: 0
    function microphonesSet(muted, changed, total) {
        const text = MicLogic.message(muted, changed, total)
        micMessageUntil = MicLogic.messageHold(text, Date.now(), timeout)
        if (text.length) showMessage(text, muted ? "󰍭" : "󰍬")
    }
    // Changes the shell made itself (the idle dim) skip it (BrightnessService.quietUntil).
    function brightnessMoved() {
        if (Date.now() >= brightnessQuietUntil) show("brightness")
    }
}
