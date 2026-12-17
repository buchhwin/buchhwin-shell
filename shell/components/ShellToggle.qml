import QtQuick
import qs.theme

// One UI switch: a soft capsule with a round knob that glides and stretches slightly when pressed.
Item {
    id: root
    property bool checked: false
    property bool enabledState: true
    property bool focusOnTab: true
    signal toggled(bool checked)

    readonly property bool down: mouse.pressed && mouse.containsMouse
    readonly property int inset: (Metrics.toggleHeight - Metrics.toggleKnob) / 2

    activeFocusOnTab: focusOnTab && enabledState
    implicitWidth: Metrics.toggleWidth
    implicitHeight: Metrics.toggleHeight
    opacity: enabledState ? 1 : Effects.disabledOpacity

    Rectangle {
        id: track
        anchors.fill: parent
        radius: Metrics.pillRadius(height)
        // Colors.accentFill stands off the card: the light teal on a light card was 1.08:1.
        color: root.checked ? (root.down ? Colors.accentFillPressed : mouse.containsMouse ? Colors.accentFillHover : Colors.accentFill)
            : mouse.containsMouse ? Colors.trackHover : Colors.track
        Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }

        Rectangle {
            id: knob
            width: Metrics.toggleKnob
            height: Metrics.toggleKnob
            // Flattened with the track, so a round knob never sits in a squarish track.
            radius: Metrics.pillRadius(width)
            anchors.verticalCenter: parent.verticalCenter
            x: root.checked ? parent.width - width - root.inset : root.inset
            color: root.checked ? Colors.knobOn : Colors.knob
            border.width: Metrics.borderWidth
            border.color: Colors.knobBorder
            scale: root.down ? Effects.knobPressScale : 1
            Behavior on x { enabled: Animations.motionEnabled; SpringMotion { kind: "fast" } }
            Behavior on scale { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }
        }
    }

    FocusRing { active: root.activeFocus; controlRadius: Metrics.pillRadius(root.height) }

    // Keys go through here too, so a disabled switch with focus cannot flip.
    function flip() { if (root.enabledState) root.toggled(!root.checked) }
    Keys.onReturnPressed: root.flip()
    Keys.onEnterPressed: root.flip()
    Keys.onSpacePressed: root.flip()

    // For a switch outside a labelled row, or a screen reader says only "check box, checked".
    property string accessibleName: ""
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.accessibleName
    Accessible.checkable: true
    Accessible.checked: root.checked
    Accessible.onToggleAction: root.flip()

    MouseArea {
        id: mouse
        anchors.fill: parent
        // One UI keeps a generous hit area around the small switch.
        anchors.margins: -Metrics.spaceSm
        hoverEnabled: true
        enabled: root.enabledState
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled(!root.checked)
    }
}
