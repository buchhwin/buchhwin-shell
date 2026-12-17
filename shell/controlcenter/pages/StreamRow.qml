import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// One app stream: volume and mute.
ColumnLayout {
    id: root
    required property var node
    spacing: Metrics.spaceXxs

    // One column for the glyphs: the app's icon and the mute button under
    // it, each centred in the button's width,
    // with the name starting where the slider does. The icon used to sit in a
    // slot of its own size and vanish with the picture, so a stream without
    // one (pw-cat) put its name left of the mute glyph below it.
    RowLayout {
        Layout.fillWidth: true
        spacing: Metrics.spaceXs
        Item {
            Layout.preferredWidth: Metrics.controlHeightSm
            Layout.preferredHeight: Metrics.iconMd
            Image {
                id: appIcon
                anchors.centerIn: parent
                width: Metrics.iconMd
                height: Metrics.iconMd
                source: AudioService.streamIcon(root.node).length ? Quickshell.iconPath(AudioService.streamIcon(root.node), true) : ""
                sourceSize.width: Metrics.iconMd * 2
                sourceSize.height: Metrics.iconMd * 2
                visible: status === Image.Ready
            }
            // An app without an icon (Citrix's audio engine, pw-cat) gets the
            // generic one, not an empty slot (round 22).
            ShellIcon {
                anchors.centerIn: parent
                visible: appIcon.status !== Image.Ready
                glyph: Icons.apps
                size: Metrics.iconMd
                color: Colors.mutedText
            }
        }
        ShellText { Layout.fillWidth: true; text: AudioService.streamLabel(root.node); role: "small"; elide: Text.ElideRight }
        ShellText { text: root.node.audio ? Math.round(root.node.audio.volume * 100) + "%" : ""; role: "small"; muted: true; font.features: { "tnum": 1 }; Layout.minimumWidth: Metrics.iconXl } // digits: font - beside its own level
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Metrics.spaceXs
        ShellButton {
            focusOnTab: false
            icon: AudioService.volumeIcon(root.node.audio ? root.node.audio.volume : 0, root.node.audio ? root.node.audio.muted : false)
            variant: "ghost"; compact: true
            toolTip: root.node.audio && root.node.audio.muted ? "Unmute" : "Mute"
            onClicked: AudioService.toggleMute(root.node)
        }
        ShellSlider {
            focusOnTab: false
            Layout.fillWidth: true
            // Named by the stream it sets: the name above is a sibling, and a
            // screen reader said "slider, 40%".
            accessibleName: AudioService.streamLabel(root.node)
            value: root.node.audio ? root.node.audio.volume : 0
            onMoved: value => AudioService.setVolume(root.node, value)
        }
    }
}
