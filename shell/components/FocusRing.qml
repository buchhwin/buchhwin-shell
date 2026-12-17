import QtQuick
import qs.theme

// One UI focus ring, visible on dark, light and translucent surfaces. Built only while the control
// has focus: rings were a tenth of the shell's objects at start. The Loader is synchronous, so the
// ring is there in the frame focus arrives.
Item {
    id: root
    property bool active: false
    property real controlRadius: 0

    readonly property int inset: Metrics.focusRingGap + Metrics.focusRingWidth
    anchors.fill: parent
    anchors.margins: -inset
    visible: active
    z: 1

    Loader {
        anchors.fill: parent
        active: root.active
        sourceComponent: Rectangle {
            radius: root.controlRadius + root.inset
            color: "transparent"
            border.width: Metrics.focusRingWidth
            border.color: Colors.focusHalo

            Rectangle {
                anchors.fill: parent
                anchors.margins: Metrics.focusRingWidth
                radius: root.controlRadius + Metrics.focusRingGap
                color: "transparent"
                border.width: Metrics.borderWidth
                border.color: Colors.focusRing
            }
        }
    }
}
