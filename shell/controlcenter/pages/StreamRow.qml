import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// One app stream: volume, mute and (optionally) the output it plays on.
ColumnLayout {
    id: root
    required property var node
    // Output selector ("Default output" + every sink); off in the compact
    // overview card.
    property bool showOutput: true
    spacing: Metrics.spaceXxs

    // Panels hide instead of destroying their pages: read the routing
    // metadata only while the row is on screen. In Settings also only while
    // its window is in sight (PageActivity); the control center's layer
    // window has no `inSight` and says nothing against it.
    readonly property bool routingWanted: showOutput && QsWindow.window !== null && QsWindow.window.visible
        && QsWindow.window.inSight !== false
    property bool routingTracked: false
    onRoutingWantedChanged: syncRouting()
    Component.onCompleted: syncRouting()
    Component.onDestruction: if (routingTracked) AudioService.untrackRouting()

    function syncRouting() {
        if (routingWanted === routingTracked) return
        routingTracked = routingWanted
        if (routingTracked) AudioService.trackRouting()
        else AudioService.untrackRouting()
    }

    // One column for the three glyphs: the app's icon, the mute button under
    // it and the output glyph under that, each centred in the button's width,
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
    RowLayout {
        visible: root.showOutput
        Layout.fillWidth: true
        spacing: Metrics.spaceXs
        ShellIcon {
            Layout.preferredWidth: Metrics.controlHeightSm
            Layout.preferredHeight: Metrics.controlHeight
            Layout.alignment: Qt.AlignTop
            glyph: "󰓃"; size: Metrics.iconSm; color: Colors.mutedText
        }
        ShellSelect {
            focusOnTab: false
            Layout.fillWidth: true
            options: AudioService.outputOptions
            current: AudioService.streamTarget(root.node)
            listHeight: Metrics.rowHeight * 4
            onSelected: value => AudioService.routeStream(root.node, value)
        }
    }
}
