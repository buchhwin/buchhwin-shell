import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services

// The top line of every panel and dialog, so a title is the same size and place everywhere.
RowLayout {
    id: root
    property string icon: ""
    property color iconColor: Colors.accentForeground
    // The popups' form: a round tile that fills with Colors.accentFill while `iconActive`, because the
    // icon is also the state there; the same fill as a switch that is on beside it.
    property bool iconTile: false
    property bool iconActive: false
    // The tile shows the drawn battery instead of `icon`.
    property bool iconIsBattery: false
    property string title: ""
    property string subtitle: ""
    // "pageTitle" for a panel with its own page area, "headline" for a one-page panel, "title" for a dialog.
    property string role: "headline"
    property bool showBack: false
    // A popup's subtitle is a live status: eliding keeps the card's height steady.
    property bool wrap: true
    // The opening key as caps ("SUPER + K"), asked of ShortcutService so a rebound key shows where it is now.
    property string shortcut: ""
    default property alias actions: actionSlot.data
    // Replaces the title when the first line is not a name (the control center's time).
    property alias leading: leadSlot.data
    property bool showLeading: leadSlot.children.length > 0
    signal backPressed()

    spacing: Metrics.spaceSm
    // As tall as a row of buttons either way: panels hand over to each other, and titles must line up.
    Layout.minimumHeight: Metrics.controlHeight

    ShellIcon {
        visible: root.icon.length > 0 && !root.iconTile
        glyph: root.icon
        size: Metrics.iconLg
        color: root.iconColor
    }
    Rectangle {
        visible: root.icon.length > 0 && root.iconTile
        Layout.preferredWidth: Metrics.popupIconTile
        Layout.preferredHeight: Metrics.popupIconTile
        radius: width / 2
        color: root.iconActive ? Colors.accentFill : Colors.surface2
        Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
        ShellIcon {
            visible: !root.iconIsBattery
            anchors.centerIn: parent
            glyph: root.icon
            size: Metrics.iconMd
            color: root.iconActive ? Colors.accentFillText : Colors.text
        }
        // The tile already says charging, so the capsule takes the tile's ink.
        BatteryIcon {
            visible: root.iconIsBattery
            anchors.centerIn: parent
            size: Metrics.iconMd
            stateColors: false
            color: root.iconActive ? Colors.accentFillText : Colors.text
            outlineColor: root.iconActive ? Colors.accentFillText : Colors.mutedText
        }
    }
    ShellButton {
        focusOnTab: false
        toolTip: "Back"
        visible: root.showBack
        icon: Icons.back
        variant: "ghost"
        compact: true
        onClicked: root.backPressed()
    }
    RowLayout {
        id: leadSlot
        visible: root.showLeading
        spacing: Metrics.spaceSm
    }
    // Keeps the title's width while leading items replace it: a layout grows no wider than its content.
    Item {
        Layout.fillWidth: true
        visible: root.showLeading
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: !root.showLeading
        spacing: Metrics.spaceXxs
        ShellText {
            // A dialog's title can be an event's, as long as its author made it.
            Layout.fillWidth: true
            text: root.title
            role: root.role
            wrapMode: root.wrap ? Text.Wrap : Text.NoWrap
        }
        ShellText {
            // A wide interface font would otherwise run long subtitles past the card.
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.subtitle
            muted: true
            wrapMode: root.wrap ? Text.Wrap : Text.NoWrap
        }
    }
    RowLayout {
        id: actionSlot
        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        visible: children.length > 0
        spacing: Metrics.spaceXs
    }
    // After the actions, not among them: it is not clickable. Caps are lower than buttons, so no extra height.
    KeyChips {
        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        visible: keys.length > 0
        keys: root.shortcut.length > 0 ? ShortcutService.keyHintParts(root.shortcut) : []
    }
}
