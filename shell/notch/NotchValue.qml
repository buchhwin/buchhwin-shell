import QtQuick
import qs.theme

// One animated size of the notch shape. Full follows `to` with a spring (a
// little overshoot like the Dynamic Island, scaled by the speed setting),
// Reduced with a plain ease, Off jumps. The value never springs below
// `minimum` (the collapsed size), so collapsing settles without bobbing.
QtObject {
    id: root
    property real to: 0
    property real minimum: 0
    property real spring: to
    property real eased: to
    // At once to `to`: the notch opening underneath a panel that goes back
    // into it (Notch.returning) is already its whole shape.
    property bool instant: false
    readonly property real value: Math.max(minimum, Animations.motionEnabled ? spring : Animations.enabled ? eased : to)

    Behavior on spring {
        enabled: Animations.motionEnabled && !root.instant
        SpringAnimation {
            spring: Animations.notchSpring
            damping: Animations.notchDamping
            mass: Animations.notchMass
            epsilon: Animations.notchEpsilon
        }
    }
    Behavior on eased {
        enabled: Animations.enabled && !Animations.motionEnabled && !root.instant
        NumberAnimation { duration: Animations.notchMorph; easing.type: Animations.easing }
    }
}
