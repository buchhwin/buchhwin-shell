import Quickshell
import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.shell.components
import "Harness.js" as T

// The drawn battery (round 20, square since round 21): the fill follows the
// level and keeps a sliver down to the lowest one, nothing at 0, never past
// the case; the bolt sits inside only while charging and widens nothing; the
// colours are the caller's.
ShellRoot {
    id: root

    FloatingWindow {
        implicitWidth: 200
        implicitHeight: 80
        BatteryCapsule { id: half; level: 0.5 }
        BatteryCapsule { id: low; y: 20; level: 0.03; fillColor: Colors.danger }
        BatteryCapsule { id: none; y: 40; level: 0 }
        BatteryCapsule { id: over; y: 60; level: 1.4; charging: true }
    }

    function fillOf(capsule) {
        const box = capsule.children.find(child => child instanceof Rectangle && child.border.width > 0)
        return box.children[0]
    }

    Component.onCompleted: {
        const caseOf = capsule => fillOf(capsule).parent
        const room = c => caseOf(c).width - fillOf(c).inset * 2
        T.near(fillOf(half).width, room(half) * 0.5, "half a battery fills half the case")
        T.eq(fillOf(low).width, fillOf(low).height, "an almost empty one is a small bar, not nothing")
        T.ok(Qt.colorEqual(fillOf(low).color, Colors.danger), "in the colour the widget hands over")
        T.eq(fillOf(none).width, 0, "an empty one has no fill")
        T.near(fillOf(over).width, room(over), "a level past 1 stops at the case")
        const boltOf = capsule => caseOf(capsule).children.find(child => child instanceof Shape)
        T.eq([boltOf(half).visible, boltOf(over).visible], [false, true], "the bolt only while charging")
        T.eq(over.implicitWidth, half.implicitWidth, "inside the case: charging widens nothing")
        T.ok(caseOf(half).radius < caseOf(half).height / 2, "rounded corners, not a pill")
        T.eq(half.implicitHeight, Metrics.batteryCapsuleHeight, "as tall as its token")
        T.finish("BatteryCapsuleTest")
    }
}
