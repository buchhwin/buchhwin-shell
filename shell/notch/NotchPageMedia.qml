import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The open notch's media page (round 26; its second look, 16.12. - the
// user: large and visual): the cover large, its own colours glowing softly
// round it (the cover blurred once, behind it - drawn again only when the
// cover changes), what plays in large type and by whom, where in the track
// it is (a bar to seek along), and back, play or pause, on. In the notch's inks on its black - the media card (MediaCard)
// is the panels' card in their theme. Left out of the paging without a
// player (Notch.qml `pageList`).
Item {
    id: root
    required property var notch
    readonly property bool preview: NotchService.mediaPreview
    readonly property bool canControl: !preview && MprisService.hasPlayer
    readonly property var bodyTypes: ["media"]

    // The position is read once a second while something plays and this page
    // shows - the panels' tick (MprisService.trackers) would also ask the
    // audio streams for a volume this page has no use for.
    property real position: 0
    function readPosition() { position = MprisService.active ? MprisService.active.position : 0 }
    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: MprisService.playing && MprisService.hasLength && !root.preview
        onTriggered: {
            if (MprisService.active) MprisService.active.positionChanged()
            root.readPosition()
        }
    }
    Component.onCompleted: readPosition()

    RowLayout {
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        anchors.rightMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        spacing: Metrics.spaceXl

        Item {
            Layout.preferredWidth: Metrics.notchPageCover
            Layout.preferredHeight: Metrics.notchPageCover
            Layout.alignment: Qt.AlignVCenter
            // Paused, the cover dims, as on Start.
            opacity: root.preview || MprisService.playing ? 1 : Effects.mutedOpacity
            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            // The glow: the cover itself, blurred, a little larger, behind.
            MultiEffect {
                anchors.centerIn: parent
                width: parent.width
                height: parent.height
                scale: 1.12
                visible: cover.visible
                source: cover
                blurEnabled: true
                blur: 1
                blurMax: Metrics.notchPageCoverGlow
                autoPaddingEnabled: true
                opacity: Effects.mutedOpacity
            }
            Rectangle {
                anchors.fill: parent
                radius: Metrics.radiusCard
                color: Colors.notchCoverFallback
                visible: !cover.visible
                ShellIcon {
                    anchors.centerIn: parent
                    glyph: "󰎆"
                    size: Metrics.iconXl
                    color: Colors.notchMutedText
                }
            }
            RoundedImage {
                id: cover
                anchors.fill: parent
                radius: Metrics.radiusCard
                source: root.preview ? "" : MprisService.artUrl
                visible: status === Image.Ready
                fillMode: Image.PreserveAspectCrop
                sourceWidth: Metrics.notchPageCover * 2
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Metrics.spaceMd

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Metrics.spaceXxs
                ShellText {
                    Layout.fillWidth: true
                    text: root.preview ? "Preview" : MprisService.title
                    role: "headline"
                    font.weight: Typography.bold
                    color: Colors.notchText
                    elide: Text.ElideRight
                }
                ShellText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.preview ? "Artist" : MprisService.artist
                    color: Colors.notchMutedText
                    elide: Text.ElideRight
                }
            }

            // Where in the track, elapsed and left at its ends; a press on
            // the bar goes there and a held one scrubs, seeking as it is let
            // go. The bar keeps its press (preventStealing): a drag that
            // begins on it never moves the notch, and one that begins
            // elsewhere never reaches it. A stream without a length has no
            // bar, a player that cannot seek a bar that only shows.
            RowLayout {
                Layout.fillWidth: true
                visible: !root.preview && MprisService.hasLength
                spacing: Metrics.spaceSm
                ShellText {
                    text: MprisService.formatTime(seek.shown * MprisService.trackLength, MprisService.trackLength)
                    role: "caption"
                    color: Colors.notchMutedText
                    font.features: { "tnum": 1 }
                }
                Item {
                    id: seek
                    Layout.fillWidth: true
                    implicitHeight: Metrics.iconSm
                    readonly property bool canSeek: root.canControl && MprisService.active.canSeek
                    property real held: 0
                    readonly property real shown: seeker.pressed ? held
                        : Math.max(0, Math.min(1, MprisService.hasLength ? root.position / MprisService.trackLength : 0))
                    Accessible.role: Accessible.Slider
                    Accessible.name: "Position"
                    Rectangle {
                        id: track
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        implicitHeight: seeker.pressed || seeker.containsMouse ? Metrics.notchPageMeter : Metrics.progressTrack
                        radius: Metrics.pillRadius(height)
                        color: Colors.notchTrack
                        Behavior on implicitHeight { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }
                        Rectangle {
                            width: parent.width * seek.shown
                            height: parent.height
                            radius: parent.radius
                            color: Colors.notchAccent
                        }
                    }
                    MouseArea {
                        id: seeker
                        anchors.fill: parent
                        enabled: seek.canSeek
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor
                        function ratioAt(x) { return Math.max(0, Math.min(1, x / Math.max(1, width))) }
                        onPressed: event => seek.held = ratioAt(event.x)
                        onPositionChanged: event => { if (pressed) seek.held = ratioAt(event.x) }
                        onReleased: {
                            MprisService.seekTo(seek.held)
                            root.position = seek.held * MprisService.trackLength
                        }
                    }
                }
                ShellText {
                    text: "−" + MprisService.formatTime(Math.max(0, (1 - seek.shown) * MprisService.trackLength), MprisService.trackLength)
                    role: "caption"
                    color: Colors.notchMutedText
                    font.features: { "tnum": 1 }
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Metrics.spaceLg
                NotchPageButton {
                    Layout.alignment: Qt.AlignVCenter
                    large: true
                    glyph: Icons.previous
                    name: "Previous"
                    enabledState: root.canControl && MprisService.active.canGoPrevious
                    onClicked: MprisService.previous()
                }
                NotchPageButton {
                    Layout.alignment: Qt.AlignVCenter
                    large: true
                    solid: true
                    glyph: MprisService.playing ? Icons.pause : Icons.play
                    name: MprisService.playing ? "Pause" : "Play"
                    enabledState: root.canControl
                    onClicked: MprisService.togglePlaying()
                }
                NotchPageButton {
                    Layout.alignment: Qt.AlignVCenter
                    large: true
                    glyph: Icons.next
                    name: "Next"
                    enabledState: root.canControl && MprisService.active.canGoNext
                    onClicked: MprisService.next()
                }
            }
        }
    }
}
