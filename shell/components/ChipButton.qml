import QtQuick
import QtQuick.Layouts
import qs.theme

// Compact status chip used in the control-center bottom row.
ShellCard {
    id: root
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool active: false
    property bool showChevron: false
    // See QuickTile: Settings is not another page of this panel.
    property bool leavesPanel: false
    // Opt-in, so a row of chips does not add a dozen tab stops to an arrow-key panel.
    property bool focusOnTab: false
    // One grid row tall: no second line or chevron; two lines cut in half is not a chip.
    property bool compact: false
    // Disabled chips ignore every way in: mouse, keys and screen reader.
    property bool enabledState: true
    // A switching chip (Settings' chip rows) is a checked check box to a screen reader; otherwise a
    // button, since the control center's chips open a page and `active` only lights them.
    property bool toggle: false
    signal clicked()

    readonly property bool down: chipMouse.pressed && chipMouse.containsMouse
    function activate() { if (root.enabledState) root.clicked() }

    activeFocusOnTab: focusOnTab && enabledState
    Keys.onSpacePressed: root.activate()
    Keys.onReturnPressed: root.activate()
    Keys.onEnterPressed: root.activate()
    Accessible.role: root.toggle ? Accessible.CheckBox : Accessible.Button
    Accessible.name: root.title
    Accessible.checkable: root.toggle
    Accessible.checked: root.toggle && root.active
    Accessible.onPressAction: root.activate()
    Accessible.onToggleAction: if (root.toggle) root.activate()
    FocusRing { active: root.activeFocus; controlRadius: root.radius }

    interactive: true
    hovered: chipMouse.containsMouse && root.enabledState
    pressed: down && root.enabledState
    opacity: enabledState ? 1 : Effects.disabledOpacity
    highlighted: active
    radius: Metrics.radiusCard
    implicitHeight: root.compact ? Metrics.controlHeightSm : Metrics.tileHeight - Metrics.spaceSm
    // A chip without a glyph gets the same air on both sides: TileContent leaves an empty glyph out.
    readonly property bool wordOnly: root.icon.length === 0
    implicitWidth: chipRow.implicitWidth + (root.wordOnly ? Metrics.spaceXl : Metrics.spaceLg) * 2

    RowLayout {
        id: chipRow
        anchors.fill: parent
        anchors.leftMargin: root.wordOnly ? Metrics.spaceXl : root.compact ? Metrics.spaceMd : Metrics.spaceLg
        anchors.rightMargin: root.wordOnly ? Metrics.spaceXl : Metrics.spaceMd
        spacing: Metrics.spaceSm
        // Active, the chip is the accent tint, so it takes the inks made for it (the blue title was 3.4:1).
        TileContent {
            Layout.fillWidth: true
            icon: root.icon
            title: root.title
            subtitle: root.subtitle
            singleLine: root.compact
            iconColor: root.active ? Colors.accentOnSoft : Colors.mutedText
            titleColor: root.active ? Colors.accentOnSoft : Colors.text
            subtitleColor: root.active ? Colors.mutedOnSoft : Colors.mutedText
        }
    }

    MouseArea {
        id: chipMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabledState
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activate()
    }
}
