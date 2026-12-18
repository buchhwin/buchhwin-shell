import QtQuick
import qs.theme
import qs.shell.components

// A round colour swatch: a Tab stop that Return or Space chooses, named in a tooltip and to a screen reader.
Rectangle {
    id: root
    property color fill: "transparent"
    property string label: ""
    property bool selected: false
    property string mark: ""
    property color markColor: Colors.textOn(root.fill)
    // A hairline always: some panel colours vanish on the panel without one.
    property bool outlined: false
    signal activated()

    readonly property bool hovered: mouse.containsMouse
    width: Metrics.controlHeight
    height: width
    radius: width / 2
    color: root.fill
    border.width: root.selected ? Metrics.focusBorderWidth + 1
        : root.outlined ? (root.hovered ? Metrics.focusBorderWidth : Metrics.borderWidth)
        : root.hovered ? Metrics.borderWidth : 0
    border.color: root.selected ? (root.outlined ? Colors.accentLine : Colors.text)
        : root.outlined && root.hovered ? Colors.text : Colors.borderStrong
    scale: mouse.pressed ? Effects.pressScale : 1
    Behavior on scale { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }

    activeFocusOnTab: true
    Keys.onReturnPressed: root.choose()
    Keys.onEnterPressed: root.choose()
    Keys.onSpacePressed: root.choose()
    Accessible.role: Accessible.Button
    Accessible.name: root.label
    Accessible.checkable: true
    Accessible.checked: root.selected
    Accessible.onPressAction: root.choose()
    FocusRing { active: root.activeFocus; controlRadius: root.radius }

    ShellIcon {
        anchors.centerIn: parent
        visible: root.selected || root.mark.length > 0
        glyph: root.selected ? Icons.check : root.mark
        size: Metrics.iconSm
        color: root.markColor
    }

    function choose() {
        tip.release()
        root.activated()
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.choose()
        onEntered: tip.arm()
        onExited: tip.release()
    }

    ToolTipHost {
        id: tip
        anchorItem: root
        text: root.label
    }
}
