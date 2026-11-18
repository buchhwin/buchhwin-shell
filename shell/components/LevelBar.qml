import QtQuick
import qs.theme

// A level shown, not set: the slider's capsule (ShellSlider) without the hand
// on it - the battery on the control center and in its popup (round 20: the
// battery had a 5 px line of its own beside 24 px sliders). The fill keeps
// its round start down to the lowest level, as the slider's does.
Item {
    id: root
    property real level: 0
    property color fillColor: Colors.accentFill
    property bool compact: false
    implicitWidth: Metrics.sliderWidth
    implicitHeight: compact ? Metrics.sliderTrackCompact : Metrics.sliderTrack

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Colors.track
        Rectangle {
            readonly property real share: Math.max(0, Math.min(1, root.level))
            width: share > 0 ? Math.max(parent.height, parent.width * share) : 0
            height: parent.height
            radius: parent.radius
            color: root.fillColor
        }
    }
}
