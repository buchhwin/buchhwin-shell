import QtQuick
import qs.theme
import qs.shell.components

// A round button on the open notch's pages: a glyph or a few digits on the
// notch's own grey, lighter under the pointer; `solid` is the page's one
// main button, filled with the notch's accent (Colors.notchAccent) and its
// glyph in the ink on it (play, start).
//
// A plain MouseArea, on purpose: a press held and moved past the notch's
// drag threshold is the notch being moved (Notch.qml's DragHandler takes the
// grab from it, and this one hears no click), and a click without a move is
// this button's alone - the notch does not move.
Item {
    id: root
    property string glyph: ""
    property string text: ""
    property bool large: false
    property bool solid: false
    property bool enabledState: true
    // What a screen reader says it does (no words on the page).
    property string name: ""
    signal clicked()

    readonly property bool hovered: mouse.containsMouse
    implicitHeight: large ? Metrics.notchPageButtonLarge : Metrics.notchPageButton
    implicitWidth: Math.max(implicitHeight, digits.implicitWidth + Metrics.spaceMd * 2)
    opacity: enabledState ? 1 : Effects.disabledOpacity

    Accessible.role: Accessible.Button
    Accessible.name: name
    Accessible.onPressAction: if (enabledState) clicked()

    Rectangle {
        id: face
        anchors.fill: parent
        radius: height / 2
        color: root.solid ? Colors.notchAccent : mouse.containsMouse ? Colors.notchTrack : Colors.notchButton
        opacity: mouse.pressed ? Effects.mutedOpacity : 1
        Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
    }
    ShellIcon {
        anchors.centerIn: parent
        visible: root.glyph.length > 0
        glyph: root.glyph
        size: root.large ? Metrics.iconLg : Metrics.iconMd
        color: root.solid ? Colors.notchAccentText : Colors.notchText
    }
    ShellText {
        id: digits
        anchors.centerIn: parent
        visible: root.text.length > 0
        text: root.text
        role: "small"
        font.weight: Typography.semibold
        font.features: { "tnum": 1 }
        color: root.solid ? Colors.notchAccentText : Colors.notchText
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.enabledState
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
