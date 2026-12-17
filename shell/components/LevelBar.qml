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
    // The thinner capsule. Not named `compact`: a caller's own `compact`
    // read in this item's bindings (`visible: compact`) found this one, and
    // the control center's battery showed both of its bars.
    property bool slim: false
    // The control center's thick bar with its glyph inside (ShellSlider's
    // `large` and `glyph`), for the battery tile beside the sliders.
    property bool large: false
    property string glyph: ""
    implicitWidth: Metrics.sliderWidth
    implicitHeight: large ? Metrics.sliderTrackLarge : slim ? Metrics.sliderTrackCompact : Metrics.sliderTrack

    Rectangle {
        anchors.fill: parent
        // The controls' roundness (Metrics.pillRadius), as the sliders' (round 22).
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
