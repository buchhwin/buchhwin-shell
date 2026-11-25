import QtQuick
import qs.theme
import "../../services/appearance/FlightLogic.js" as Flight

// The one clock between two places (round 24, the user: "damit sich alles
// rund anfühlt"): the notch strip's time, the open notch's large one and a
// panel's clock (the control center's header, the dashboard's) are the same
// clock, so going from one to the next it travels - place, size, ink and
// weight - instead of one fading out and the other in. Both real clocks are
// hidden while it flies; this is drawn in their place, on the surface that
// is on top for the move (the notch's own between its strip and its open
// look, the panel's over the notch).
//
// Only while it flies: its owners make it in a Loader for the flight, and
// no frame callback runs at rest. The owner says where the clock is
// (`source`, `target`: functions that return { x, y, size, color, weight,
// alpha } in this item's parent's coordinates, or null while a place is not
// laid out yet) and how far the move is (`progress`, 0 at the source and 1
// at the target, past 1 with a spring's overshoot); both places are asked
// again on every frame, so a clock whose card or notch is still growing is
// followed where it is.
Item {
    id: root
    property bool flying: true
    property real progress: 0
    property string text: ""
    property var source: null
    property var target: null

    // The last places the two functions gave, held when one says null.
    property var from: null
    property var to: null
    readonly property var at: Flight.between(from, to, progress)
    // Drawn at the larger end's size and scaled down from it, so the digits
    // are never blown up from a small rendering.
    readonly property real drawSize: Math.max(1, from ? from.size : 0, to ? to.size : 0)
    // One weight, or two crossing over (the notch's bold time into the
    // dashboard's light one).
    readonly property bool twoWeights: !!at && at.fromWeight !== undefined && at.fromWeight !== at.toWeight

    visible: flying && at !== null
    x: at ? at.x : 0
    y: at ? at.y : 0

    function sample() {
        const s = typeof source === "function" ? source() : null
        const t = typeof target === "function" ? target() : null
        if (s) from = s
        if (t) to = t
    }
    // Where it stands now, for a flight that turns round half-way: the new
    // one starts here, not at the place the old one left.
    function place() {
        if (!at) return null
        return { x: at.x, y: at.y, size: at.size, color: at.color, alpha: at.alpha,
                 weight: twoWeights && at.blend < 0.5 ? at.fromWeight : at.toWeight }
    }
    onFlyingChanged: if (flying) sample()
    Component.onCompleted: sample()

    // A frame is asked for on every refresh while it flies (the move is
    // the shapes', not an animation of this item), and the places are read
    // after the layouts have been polished for that frame: read before, a
    // clock just loaded into a growing notch stood at its layout's corner
    // for one frame.
    signal stepped()
    FrameAnimation {
        running: root.flying
    }
    Connections {
        target: root.flying ? root.Window.window : null
        function onAfterAnimating() { root.sample(); root.stepped() }
    }

    component Face: DigitText {
        transformOrigin: Item.TopLeft
        scale: root.at ? root.at.size / root.drawSize : 1
        text: root.text
        color: root.at && root.at.color ? Colors.withAlpha(root.at.color, root.at.color.a) : Colors.notchText
        pixelSize: root.drawSize
        bold: true
        letterSpacing: Typography.pillClockTracking
    }
    Face {
        visible: root.twoWeights
        weight: root.at && root.at.fromWeight !== undefined ? root.at.fromWeight : Typography.bold
        opacity: root.at ? root.at.alpha * (1 - root.at.blend) : 0
    }
    Face {
        weight: root.at && root.at.toWeight !== undefined ? root.at.toWeight : Typography.bold
        opacity: root.at ? root.at.alpha * (root.twoWeights ? root.at.blend : 1) : 0
    }
}
