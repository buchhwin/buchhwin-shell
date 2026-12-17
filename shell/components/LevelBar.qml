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
    // The thick bar with its glyph inside (ShellSlider's `large`), for the battery beside the sliders.
    property bool large: false
    property string glyph: ""
    implicitWidth: Metrics.sliderWidth
    implicitHeight: large ? Metrics.sliderTrackLarge : slim ? Metrics.sliderTrackCompact : Metrics.sliderTrack

    Rectangle {
        anchors.fill: parent
        radius: Metrics.pillRadius(height)
        color: Colors.track
        Rectangle {
            id: fill
            readonly property real share: Math.max(0, Math.min(1, root.level))
            width: share > 0 || root.glyph.length > 0 ? Math.max(parent.height, parent.width * share) : 0
            height: parent.height
            radius: parent.radius
            color: root.fillColor
        }
        ShellIcon {
            visible: root.glyph.length > 0
            x: (parent.height - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            glyph: root.glyph
            size: Metrics.iconSm
            color: Colors.labelOn(fill.color)
        }
    }
}
