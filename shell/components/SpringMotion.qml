import QtQuick
import qs.theme

// A spring for a Behavior on something that moves; the Behavior carries the motion guard:
//   Behavior on x { enabled: Animations.motionEnabled; SpringMotion { kind: "fast" } }
// Not for opacity or colour, nor for anything a timer waits on: a spring has no duration.
SpringAnimation {
    property string kind: "standard"
    // A quarter pixel suits positions; a 0-1 value (a slider's ratio) needs a finer one.
    property real precision: params.epsilon
    readonly property var params: Animations.spring(kind)
    spring: params.spring
    damping: params.damping
    mass: params.mass
    epsilon: precision
}
