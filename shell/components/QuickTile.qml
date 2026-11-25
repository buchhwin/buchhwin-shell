import QtQuick
import QtQuick.Layouts
import qs.theme

// Control-center tile: a switch as a pill (round 24, after the user's
// reference). The filled circle around the glyph is the state - the accent
// when on, a quiet circle when off - and the whole tile is the switch. A tile
// with a page of its own (`showChevron`) has a small chevron at its end that
// opens it; a right-click or Return does too.
//
// Three forms, one per shape of the cell it was given (`shape`, from
// FitLogic; the surface hands it over):
//
//   icon     a single row - the circle alone
//   stacked  four rows or more in one column - the circle above the title,
//            which is what height without width is good for
//   row      everything else: the circle, the title, the line under it
ShellCard {
    id: root
    property string icon: ""
    property string title: ""
    // Only what the glyph cannot say (a network's name, a device, an "until");
    // never "On" or "Off", which the circle shows.
    property string subtitle: ""
    property bool checked: false
    // A tile that is no switch (`false`): the click is `activated`.
    property bool showToggle: true
    property bool showChevron: false
    // The chevron leads to another page of this panel; leavesPanel says it
    // opens Settings instead, which is a different promise.
    property bool leavesPanel: false
    property bool available: true
    // Opt-in keyboard focus, like ShellButton and ShellToggle: only surfaces
    // where arrow keys do not already navigate switch it on.
    property bool focusOnTab: false
    signal toggled(bool checked)
    signal activated()
    signal detailsRequested()

    // The shape of the cell, as FitLogic names it. A tile used outside a
    // surface the user sizes keeps the row.
    property string shape: "small"
    readonly property bool iconOnly: shape === "icon"
    readonly property bool stacked: shape === "tall"

    readonly property bool down: tileMouse.pressed && tileMouse.containsMouse
    readonly property bool lit: root.checked && root.available
    // The page behind the tile, where there is room for its chevron.
    readonly property bool chevronShown: root.showChevron && !root.iconOnly

    function press() {
        if (!root.available) return
        if (root.showToggle) root.toggled(!root.checked)
        else root.activated()
    }
    function openDetails() {
        if (root.available && root.showChevron) root.detailsRequested()
    }

    activeFocusOnTab: focusOnTab && available
    // Every way in asks `available`, like ShellToggle's `enabledState`: a tile
    // that loses its device while it has the focus must not act on a key.
    Keys.onSpacePressed: root.press()
    Keys.onReturnPressed: root.showChevron ? root.openDetails() : root.press()
    Keys.onEnterPressed: root.showChevron ? root.openDetails() : root.press()
    Accessible.role: root.showToggle ? Accessible.CheckBox : Accessible.Button
    Accessible.name: root.title
    Accessible.description: root.subtitle
    Accessible.checkable: root.showToggle
    Accessible.checked: root.checked
    Accessible.onToggleAction: root.press()
    Accessible.onPressAction: root.press()
    FocusRing { active: root.activeFocus; controlRadius: root.radius }

    interactive: true
    hovered: tileMouse.containsMouse
    pressed: down
    radius: Metrics.tileRadius
    implicitHeight: Metrics.tileHeight
    opacity: available ? 1 : Effects.disabledOpacity

    // A dimmed tile neither lights up nor answers: without the device there
    // is nothing to switch, and a hover would promise otherwise.
    MouseArea {
        id: tileMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.available
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => mouse.button === Qt.RightButton ? root.openDetails() : root.press()
    }

    // The state: filled with the accent while on, a quiet circle while off.
    component StateCircle: Rectangle {
        property real diameter: Metrics.tileCircle
        implicitWidth: diameter
        implicitHeight: diameter
        width: diameter
        height: diameter
        radius: diameter / 2
        color: root.lit ? Colors.accentFill : Colors.surface2
        Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
        ShellIcon {
            anchors.centerIn: parent
            glyph: root.icon
            size: Math.min(Metrics.iconMd, parent.diameter / 2)
            color: root.lit ? Colors.accentFillText : Colors.text
        }
    }

    // ---- icon: the circle alone -----------------------------------------
    StateCircle {
        anchors.centerIn: parent
        visible: root.iconOnly
        diameter: Math.min(Metrics.tileCircle, root.height - Metrics.spaceXs * 2, root.width - Metrics.spaceXs * 2)
    }

    // ---- stacked: the circle over the title -----------------------------
    ColumnLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Metrics.spaceMd
        anchors.rightMargin: Metrics.spaceMd
        visible: root.stacked
        spacing: Metrics.spaceSm

        StateCircle { Layout.alignment: Qt.AlignHCenter }
        ShellText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.title
            font.weight: Typography.semibold
        }
        ShellText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.subtitle
            role: "small"
            muted: true
            visible: text.length > 0
        }
        ShellButton {
            focusOnTab: false
            Layout.alignment: Qt.AlignHCenter
            visible: root.chevronShown
            icon: Icons.forward
            variant: "ghost"; compact: true; iconSize: Metrics.iconXs
            toolTip: root.leavesPanel ? "Settings" : root.title
            onClicked: root.openDetails()
        }
    }

    // ---- row: the circle, the title, the line under it ------------------
    RowLayout {
        visible: !root.iconOnly && !root.stacked
        // Centred in the cell rather than stretched across it, and the circle
        // as far from the pill's top, bottom and left edge alike: concentric
        // with its round end.
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: (Math.min(root.height, Metrics.tileHeight) - circle.diameter) / 2
        anchors.rightMargin: root.chevronShown ? Metrics.spaceSm : Metrics.spaceLg
        spacing: Metrics.spaceMd

        StateCircle {
            id: circle
            diameter: Math.min(Metrics.tileCircle, root.height - Metrics.spaceXs * 2)
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            ShellText { Layout.fillWidth: true; text: root.title; font.weight: Typography.semibold }
            ShellText { Layout.fillWidth: true; text: root.subtitle; role: "small"; muted: true; visible: text.length > 0 }
        }
        ShellButton {
            focusOnTab: false
            visible: root.chevronShown
            icon: Icons.forward
            variant: "ghost"; compact: true; iconSize: Metrics.iconXs
            toolTip: root.leavesPanel ? "Settings" : root.title
            onClicked: root.openDetails()
        }
    }
}
