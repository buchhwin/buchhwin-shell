import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// One app in the audio widget: its icon and its level, no name and no figure (the name is
// the icon's tooltip). An app with several streams (Citrix) is one row that sets them all
// (AudioService.appGroups); the icon is a button that mutes the app, and stays the app's
// icon while it is muted, dimmed as the slider is, so two muted apps still tell apart.
RowLayout {
    id: root
    // The app's name: the row's key in AudioService.appGroups, so its streams are
    // looked up again as they come and go under it.
    required property string appKey
    // Settings' thin slider, beside its device rows' own.
    property bool slim: false
    // An empty end as wide as the device rows' figure, so every slider ends in one line.
    property real endWidth: 0
    readonly property var nodes: {
        const group = AudioService.appGroups.find(entry => entry.key === root.appKey)
        return group ? group.nodes : []
    }
    readonly property var first: nodes.length ? nodes[0] : null
    // Muted only while every stream is: one still playing is heard, and a click mutes all.
    readonly property bool muted: nodes.length > 0 && nodes.every(node => node && node.audio && node.audio.muted)
    // The name a person reads ("Spotify", "Citrix Workspace"), for the tooltip and a
    // screen reader; the key stays the stream's own name.
    readonly property string name: root.first ? AudioService.streamName(root.first) : root.appKey
    spacing: Metrics.spaceXs

    ShellButton {
        id: muteButton
        focusOnTab: false
        variant: "ghost"; compact: true
        toolTip: root.name
        onClicked: AudioService.setGroupMuted(root.nodes, !root.muted)
        Accessible.name: (root.muted ? "Unmute " : "Mute ") + root.name
        readonly property string iconName: AudioService.streamIcon(root.first)
        Image {
            id: appIcon
            anchors.centerIn: parent
            width: Metrics.iconMd
            height: Metrics.iconMd
            source: muteButton.iconName.length ? Quickshell.iconPath(muteButton.iconName, true) : ""
            sourceSize.width: Metrics.iconMd * 2
            sourceSize.height: Metrics.iconMd * 2
            visible: status === Image.Ready
            opacity: root.muted ? Effects.mutedOpacity : 1
        }
        // An app without an icon (pw-cat, a script) gets the generic one.
        ShellIcon {
            anchors.centerIn: parent
            visible: appIcon.status !== Image.Ready
            glyph: Icons.apps
            size: Metrics.iconMd
            color: Colors.mutedText
            opacity: root.muted ? Effects.mutedOpacity : 1
        }
    }
    ShellSlider {
        focusOnTab: false
        slim: root.slim
        Layout.fillWidth: true
        accessibleName: root.name
        value: root.first && root.first.audio ? root.first.audio.volume : 0
        dimmed: root.muted
        onMoved: value => AudioService.setGroupVolume(root.nodes, value)
    }
    Item { visible: root.endWidth > 0; Layout.preferredWidth: root.endWidth }
}
