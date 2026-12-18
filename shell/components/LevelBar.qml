import QtQuick
import qs.theme

// A level shown, not set: the slider's capsule (ShellSlider) without the handle. The fill keeps its
// round start down to the lowest level.
Item {
    id: root
    property real level: 0
    property color fillColor: Colors.accentFill
    // Not named `compact`: a caller's own `compact` read in this item's bindings would find this one.
    property bool slim: false
    implicitWidth: Metrics.sliderWidth
    implicitHeight: slim ? Metrics.sliderTrackCompact : Metrics.sliderTrack

    Rectangle {
        anchors.fill: parent
        radius: Metrics.pillRadius(height)
        color: Colors.track
        Rectangle {
            id: fill
            readonly property real share: Math.max(0, Math.min(1, root.level))
            width: share > 0 ? Math.max(parent.height, parent.width * share) : 0
            height: parent.height
            radius: parent.radius
            color: root.fillColor
        }
    }
}
