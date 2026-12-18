import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// One app in the audio widget: its icon and its level, no name and no figure (the name is
// the icon's tooltip). An app with several streams (Citrix) is one row that sets them all
// (AudioService.appGroups); the icon mutes the app, and shows the mute glyph while it is.
RowLayout {
    id: root
    // The app's name: the row's key in AudioService.appGroups, so its streams are
    // looked up again as they come and go under it.
    required property string appKey
    readonly property var nodes: {
        const group = AudioService.appGroups.find(entry => entry.key === root.appKey)
        return group ? group.nodes : []
    }
    readonly property var first: nodes.length ? nodes[0] : null
    readonly property bool muted: first !== null && first.audio !== null && first.audio.muted
    spacing: Metrics.spaceXs

    Item {
        id: iconSlot
        Layout.preferredWidth: Metrics.controlHeightSm
        Layout.preferredHeight: Metrics.controlHeightSm
        readonly property string iconName: AudioService.streamIcon(root.first)
        Image {
            id: appIcon
            anchors.centerIn: parent
            width: Metrics.iconMd
            height: Metrics.iconMd
            source: iconSlot.iconName.length ? Quickshell.iconPath(iconSlot.iconName, true) : ""
            sourceSize.width: Metrics.iconMd * 2
            sourceSize.height: Metrics.iconMd * 2
            visible: !root.muted && status === Image.Ready
        }
        // An app without an icon (Citrix's audio engine, pw-cat) gets the generic one;
        // a muted app the mute glyph.
        ShellIcon {
            anchors.centerIn: parent
            visible: root.muted || appIcon.status !== Image.Ready
            glyph: root.muted ? AudioService.volumeIcon(0, true) : Icons.apps
            size: Metrics.iconMd
            color: Colors.mutedText
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: AudioService.setGroupMuted(root.nodes, !root.muted)
            onEntered: tip.arm()
            onExited: tip.release()
        }
        ToolTipHost { id: tip; anchorItem: iconSlot; text: root.appKey }
        Accessible.role: Accessible.Button
        Accessible.name: (root.muted ? "Unmute " : "Mute ") + root.appKey
    }
    ShellSlider {
        focusOnTab: false
        Layout.fillWidth: true
        accessibleName: root.appKey
        value: root.first && root.first.audio ? root.first.audio.volume : 0
        dimmed: root.muted
        onMoved: value => AudioService.setGroupVolume(root.nodes, value)
    }
}
