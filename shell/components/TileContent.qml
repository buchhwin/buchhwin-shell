import QtQuick
import QtQuick.Layouts
import qs.theme

// The inside of a row, a tile and a chip, so the three line up: glyph slot, gap, title over a
// muted second line.
RowLayout {
    id: root
    property string icon: ""
    property string iconSource: ""
    property string title: ""
    property string subtitle: ""
    property color iconColor: Colors.mutedText
    property color titleColor: Colors.text
    // On a highlight the frame hands in Colors.mutedOnSoft, which keeps 4.5:1 on the tint.
    property color subtitleColor: Colors.mutedText
    // A chip one grid row tall has no room for a second line; half of one is worse than none.
    property bool singleLine: false

    spacing: Metrics.spaceMd

    Image {
        visible: root.iconSource.length > 0
        Layout.preferredWidth: Metrics.iconLg
        Layout.preferredHeight: Metrics.iconLg
        source: root.iconSource
        sourceSize.width: Metrics.iconLg * 2
        sourceSize.height: Metrics.iconLg * 2
        fillMode: Image.PreserveAspectFit
        // Quickshell serves image://icon asynchronously; loaded synchronously, the first All apps view
        // decoded every icon inside the frame. The slot keeps its size, so the row does not move.
        asynchronous: true
    }
    ShellIcon {
        visible: root.icon.length > 0 && root.iconSource.length === 0
        Layout.preferredWidth: Metrics.iconLg
        glyph: root.icon
        size: Metrics.iconMd
        color: root.iconColor
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        ShellText { Layout.fillWidth: true; text: root.title; color: root.titleColor }
        ShellText { Layout.fillWidth: true; text: root.subtitle; role: "small"; color: root.subtitleColor; visible: text.length > 0 && !root.singleLine }
    }
}
