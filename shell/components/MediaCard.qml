import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import "../../services/media/MediaLogic.js" as MediaLogic

// What is playing, as a card sized by its cell: the control center's media
// tile and the dashboard's "Playing" card.
ShellCard {
    id: root
    implicitHeight: coreHeight + (chipsWanted ? chipsHeight : 0) + (seekWanted ? seekHeight : 0)
        + Metrics.spaceLg * 2

    // The cell's shape as FitLogic names it; below five rows only the cover,
    // the title and play/pause stay, with the controls in the same row.
    property string shape: "small"
    readonly property bool tight: shape !== "tall" && shape !== "large"
    readonly property bool roomForTransport: shape === "wide" || shape === "large"

    // What fits in the cell's real height: the seek bar gives way first, then
    // the chips. Implicit heights do not change with visibility, so no loop.
    readonly property real coreHeight: idle ? idleState.implicitHeight
        : topRow.implicitHeight + (tight ? 0 : column.spacing + transport.implicitHeight)
    readonly property real seekHeight: column.spacing + seek.implicitHeight
    readonly property real chipsHeight: column.spacing + chips.implicitHeight
    // A live stream has no length (MprisService.trackLength), so no bar.
    readonly property bool seekWanted: !tight && MprisService.hasLength
    readonly property bool chipsWanted: !tight && MprisService.players.length > 1
    readonly property real room: height - Metrics.spaceLg * 2
    readonly property bool chipsShown: chipsWanted && coreHeight + chipsHeight <= room
    readonly property bool seekShown: seekWanted
        && coreHeight + seekHeight + (chipsShown ? chipsHeight : 0) <= room

    // The player's position is read again (MprisService.trackers, a tick a second) only
    // while the host is open (`watched`) and the card shows the seek bar it moves: a tight
    // tile has none.
    property bool watched: false
    readonly property bool watchingSeek: watched && seekShown
    property bool tracked: false
    onWatchingSeekChanged: syncTracking()
    Component.onCompleted: syncTracking()
    Component.onDestruction: if (tracked) MprisService.trackers = Math.max(0, MprisService.trackers - 1)
    function syncTracking() {
        if (watchingSeek === tracked) return
        tracked = watchingSeek
        if (tracked) MprisService.trackers += 1
        else MprisService.trackers = Math.max(0, MprisService.trackers - 1)
    }

    // The controls are declared after the card's MouseArea, so they keep their own clicks.
    signal clicked()
    property bool clickOpens: false
    // A card that opens the player lights and presses as the tiles beside it.
    interactive: clickOpens
    hovered: cardMouse.containsMouse
    pressed: cardMouse.pressed && cardMouse.containsMouse

    // A short card's cover keeps the air other tiles have around their glyph.
    readonly property real coverSide: tight ? Math.min(Metrics.coverSize, Metrics.tileCircle, Math.max(Metrics.iconXl, height - Metrics.spaceMd * 2))
        : Metrics.coverSize

    readonly property bool idle: !MprisService.hasPlayer

        // Each button says for itself whether it can act.
    readonly property bool canPrevious: MprisService.hasPlayer && MprisService.active.canGoPrevious
    readonly property bool canNext: MprisService.hasPlayer && MprisService.active.canGoNext

    MouseArea {
        id: cardMouse
        anchors.fill: parent
        enabled: root.clickOpens
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    FocusRing { active: nowPlaying.activeFocus || idleState.activeFocus; controlRadius: root.radius }

    ColumnLayout {
        id: column
        // Centred, not filled: a filling layout hands spare height to a nested
        // layout and pins the text to the top; TileSlot clips any overflow.
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        // A short card's cover sits as far from the left as from top and bottom.
        anchors.leftMargin: root.tight && !root.idle ? Math.max(Metrics.spaceSm, (Math.min(root.height, Metrics.tileHeight) - root.coverSide) / 2) : Metrics.spaceLg
        anchors.rightMargin: root.tight ? Metrics.spaceSm : Metrics.spaceLg
        spacing: Metrics.spaceMd

        // A keyboard stop too, since the click opens the media popup.
        EmptyState {
            id: idleState
            Layout.fillWidth: true
            visible: root.idle
            icon: "󰎆"
            property bool focusOnTab: false
            readonly property bool available: root.clickOpens
            activeFocusOnTab: focusOnTab && root.clickOpens
            Keys.onReturnPressed: root.clicked()
            Keys.onEnterPressed: root.clicked()
            Keys.onSpacePressed: root.clicked()
            Accessible.role: Accessible.Button
            Accessible.ignored: !root.clickOpens
            Accessible.name: "Nothing playing"
            Accessible.onPressAction: if (root.clickOpens) root.clicked()
        }

        RowLayout {
            id: topRow
            Layout.fillWidth: true
            visible: !root.idle
            spacing: Metrics.spaceMd

            // Masked, not clipped: `clip` cuts the bounding box, not the radius.
            Rectangle {
                Layout.preferredWidth: root.coverSide
                Layout.preferredHeight: root.coverSide
                radius: Metrics.radiusInner
                color: Colors.surface2
                RoundedImage {
                    id: cover
                    anchors.fill: parent
                    radius: parent.radius
                    source: MprisService.artUrl
                    sourceWidth: Metrics.coverSize * 2
                    visible: status === Image.Ready
                }
                ShellIcon { anchors.centerIn: parent; visible: cover.status !== Image.Ready; glyph: "󰎆"; size: Metrics.iconLg; color: Colors.mutedText }
            }

            ColumnLayout {
                id: nowPlaying
                Layout.fillWidth: true
                spacing: Metrics.spaceXxs
                // The keyboard stop sits here, not on the card, because NavLogic
                // does not look inside a stop and the transport must stay reachable.
                property bool focusOnTab: false
                readonly property bool available: root.clickOpens
                activeFocusOnTab: focusOnTab && root.clickOpens
                Keys.onReturnPressed: root.clicked()
                Keys.onEnterPressed: root.clicked()
                Keys.onSpacePressed: root.clicked()
                Accessible.role: Accessible.Button
                Accessible.ignored: !root.clickOpens
                Accessible.name: MprisService.hasPlayer ? MprisService.title : "Nothing playing"
                Accessible.description: MprisService.artist
                Accessible.onPressAction: if (root.clickOpens) root.clicked()
                ShellText { Layout.fillWidth: true; text: MprisService.hasPlayer ? MprisService.title : "Nothing playing"; role: "bodyLarge" }
                ShellText { Layout.fillWidth: true; text: MprisService.artist; role: "small"; muted: true; visible: text.length > 0 }
                // The album is the first line a short card drops.
                ShellText { Layout.fillWidth: true; text: MprisService.album; role: "caption"
                            visible: text.length > 0 && !root.tight }
            }

            ShellButton {
                focusOnTab: false
                toolTip: "Previous"
                visible: root.tight && root.roomForTransport
                icon: Icons.previous; variant: "ghost"; iconSize: Metrics.iconSm
                enabledState: root.canPrevious
                onClicked: MprisService.previous()
            }
            ShellButton {
                focusOnTab: false
                toolTip: MprisService.playing ? "Pause" : "Play"
                visible: root.tight
                icon: MprisService.playing ? Icons.pause : Icons.play
                variant: "ghost"; iconSize: Metrics.iconMd
                enabledState: MprisService.hasPlayer
                onClicked: MprisService.togglePlaying()
            }
            ShellButton {
                focusOnTab: false
                toolTip: "Next"
                visible: root.tight && root.roomForTransport
                icon: Icons.next; variant: "ghost"; iconSize: Metrics.iconSm
                enabledState: root.canNext
                onClicked: MprisService.next()
            }
        }

        ShellSlider {
            focusOnTab: false
            id: seek
            Layout.fillWidth: true
            // Named here: the times beside it are siblings, not a label.
            accessibleName: "Position"
            // The position ticks every second; a spring on it redraws the panel constantly.
            glide: false
            visible: root.seekShown
            enabledState: MprisService.active !== null && MprisService.active.canSeek
            value: MprisService.hasLength ? Math.min(1, MprisService.active.position / MprisService.trackLength) : 0
            onReleased: value => MprisService.seekTo(value)
        }

        RowLayout {
            id: transport
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            spacing: Metrics.spaceLg
            visible: !root.tight && !root.idle
            Item { Layout.fillWidth: true }
            ShellButton { focusOnTab: false; toolTip: "Previous"; icon: Icons.previous; variant: "ghost"; iconSize: Metrics.iconMd; enabledState: root.canPrevious; onClicked: MprisService.previous() }
            ShellButton { focusOnTab: false; toolTip: MprisService.playing ? "Pause" : "Play"; icon: MprisService.playing ? Icons.pause : Icons.play; variant: "ghost"; iconSize: Metrics.iconLg; enabledState: MprisService.hasPlayer; onClicked: MprisService.togglePlaying() }
            ShellButton { focusOnTab: false; toolTip: "Next"; icon: Icons.next; variant: "ghost"; iconSize: Metrics.iconMd; enabledState: root.canNext; onClicked: MprisService.next() }
            Item { Layout.fillWidth: true }
        }

        // The chips that fit, the rest folded into a "+N" chip that cycles them.
        Item {
            id: chips
            Layout.fillWidth: true
            implicitHeight: Metrics.controlHeightSm
            visible: root.chipsShown
            readonly property var players: MprisService.players
            readonly property int activeIndex: players.indexOf(MprisService.active)
            // From implicit widths, which hidden chips keep, so hiding a chip
            // cannot change the answer; against the column, as a hidden row has no width.
            readonly property int fitting: {
                const widths = []
                for (let index = 0; index < chipRepeater.count; ++index) {
                    const chip = chipRepeater.itemAt(index)
                    widths.push(chip ? chip.implicitWidth : 0)
                }
                return MediaLogic.chipsThatFit(widths, column.width, chipRow.spacing, moreProbe.implicitWidth)
            }
            readonly property int hiddenCount: Math.max(0, players.length - fitting)

            ShellButton { focusOnTab: false; id: moreProbe; visible: false; compact: true; text: "+" + chips.players.length }

            Row {
                id: chipRow
                spacing: Metrics.spaceXs
                Repeater {
                    id: chipRepeater
                    model: chips.players
                    ShellButton {
                        focusOnTab: false
                        required property var modelData
                        required property int index
                        visible: index < chips.fitting
                        compact: true
                        text: modelData.identity
                        variant: modelData === MprisService.active ? "accent" : "surface"
                        onClicked: MprisService.select(modelData)
                    }
                }
                ShellButton {
                    focusOnTab: false
                    visible: chips.hiddenCount > 0
                    compact: true
                    text: "+" + chips.hiddenCount
                    variant: chips.activeIndex >= chips.fitting ? "accent" : "surface"
                    toolTip: chips.players.slice(chips.fitting).map(player => player.identity).join(", ")
                    onClicked: {
                        const index = MediaLogic.nextHiddenIndex(chips.players.length, chips.fitting, chips.activeIndex)
                        if (index >= 0) MprisService.select(chips.players[index])
                    }
                }
            }
        }
    }
}
