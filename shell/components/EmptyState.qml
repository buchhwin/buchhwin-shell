import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.theme

// The one way a surface says it has nothing to show. Messages have no full stop: they are labels.
ColumnLayout {
    id: root
    property string icon: ""
    property string title: ""
    property string description: ""
    // A row fits a card inside a page; the column centres in an empty panel.
    property bool row: false
    default property alias action: actionSlot.data
    // Waiting states show Icons.busy, which turns (Full motion only, only while on screen) so a long
    // scan does not read as frozen.
    property bool busy: icon === Icons.busy
    readonly property bool spinning: busy && Animations.motionEnabled && visible
        && Window.visibility !== Window.Hidden
    onSpinningChanged: if (!spinning) mark.rotation = 0

    spacing: Metrics.spaceSm

    GridLayout {
        Layout.fillWidth: true
        Layout.alignment: root.row ? Qt.AlignLeft : Qt.AlignHCenter
        columns: root.row ? 2 : 1
        columnSpacing: Metrics.spaceMd
        rowSpacing: Metrics.spaceSm

        ShellIcon {
            id: mark
            Layout.alignment: root.row ? Qt.AlignTop : Qt.AlignHCenter
            visible: root.icon.length > 0
            glyph: root.spinning ? Icons.refresh : root.icon
            size: root.row ? Metrics.iconLg : Metrics.iconXl
            color: Colors.subtleText
            RotationAnimation on rotation {
                running: root.spinning
                from: 0
                to: 360
                loops: Animation.Infinite
                duration: Animations.spinner
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            ShellText {
                Layout.fillWidth: true
                Layout.alignment: root.row ? Qt.AlignLeft : Qt.AlignHCenter
                horizontalAlignment: root.row ? Text.AlignLeft : Text.AlignHCenter
                // A dim glyph alone is an empty state too.
                visible: text.length > 0
                text: root.title
                role: root.row ? "bodyLarge" : "body"
                muted: !root.row
                wrapMode: Text.Wrap
            }
            ShellText {
                Layout.fillWidth: true
                Layout.alignment: root.row ? Qt.AlignLeft : Qt.AlignHCenter
                horizontalAlignment: root.row ? Text.AlignLeft : Text.AlignHCenter
                visible: text.length > 0
                text: root.description
                role: "small"
                muted: true
                wrapMode: Text.Wrap
            }
        }
    }
    RowLayout {
        id: actionSlot
        Layout.alignment: root.row ? Qt.AlignLeft : Qt.AlignHCenter
        visible: children.length > 0
        spacing: Metrics.spaceSm
    }
}
