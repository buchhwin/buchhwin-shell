import QtQuick
import qs.theme
import "../../services/appearance/FlightLogic.js" as Flight

// One clock travelling between the notch strip, the open notch and a panel header while both real
// clocks are hidden. Made in a Loader only for the flight; `source` and `target` are asked again
// every frame so a still-growing card or notch is followed.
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
    // Drawn at the larger end's size and scaled down, so digits are never blown up.
    readonly property real drawSize: Math.max(1, from ? from.size : 0, to ? to.size : 0)
    // Two weights cross over (the notch's bold time into the dashboard's light one).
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
    // A flight that turns round half-way starts from here, not from where the old one left.
    function place() {
        if (!at) return null
        return { x: at.x, y: at.y, size: at.size, color: at.color, alpha: at.alpha,
                 weight: twoWeights && at.blend < 0.5 ? at.fromWeight : at.toWeight }
    }
    onFlyingChanged: if (flying) sample()
    Component.onCompleted: sample()

    // Places are read after the layouts are polished for the frame; read before, a freshly loaded
    // clock stood at its layout's corner for one frame.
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
