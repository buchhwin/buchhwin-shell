import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/quick/QuickLogic.js" as Quick

ShellCard {
    id: root
    signal openDetails()
    // The card itself opens the audio page (round 20): the slider, the mute
    // glyph and the tabs keep their own clicks above this.
    interactive: true
    hovered: cardMouse.containsMouse
    pressed: cardMouse.pressed && cardMouse.containsMouse
    MouseArea {
        id: cardMouse
        anchors.fill: parent
        z: -1
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openDetails()
    }
    property string tab: "system"
    radius: Metrics.tileRadius
    // Where a tile's bar starts: as far from the edges as the pill's round
    // end leaves it (OverviewPage.barInset).
    readonly property real barInset: (Metrics.tileHeight - Metrics.sliderTrackLarge) / 2
    implicitHeight: Math.max(Metrics.tileHeight, column.implicitHeight + Metrics.spaceLg * 2)

    // The shape of the cell it was given and how many rows tall it is. A card
    // too short for the tabs plus what is under them keeps the volume row -
    // which is what the tile is for - and drops the tabs rather than showing
    // the top half of all three; the device row above the volume stays from
    // three rows, where it fits (QuickLogic.audioParts). Decided on the shape
    // alone, a one-column tile of three rows was a lone slider in 80 px of
    // empty card.
    property string shape: "small"
    property int rows: 2
    readonly property var parts: Quick.audioParts(shape, rows)
    readonly property bool tight: !parts.tabs
    readonly property bool showsDevice: parts.device
    // `tab` is the user's, but the apps tab has nothing to draw at this size,
    // so a short card is always on the system one.
    readonly property string shownTab: tight ? "system" : tab

    ColumnLayout {
        id: column
        // Centred in the cell rather than stretched across it. The cell decides
        // the height now, and a layout that fills it hands every spare pixel to
        // whichever child happens to be a layout itself - which is how a tall
        // tile ended up with its text pinned to the top and a growing empty
        // band under it. Centred, a cell that is too short overflows instead,
        // and TileSlot clips that to the cell's own edge.
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Metrics.spaceLg
        anchors.rightMargin: Metrics.spaceLg
        spacing: Metrics.spaceMd

        SegmentedControl {
            focusOnTab: false
            Layout.fillWidth: true
            visible: !root.tight
            style: "underline"
            current: root.tab
            options: [{ value: "system", label: "System" }, { value: "apps", label: "Apps" }]
            onSelected: value => root.tab = value
        }

        ColumnLayout {
            visible: root.shownTab === "system"
            Layout.fillWidth: true
            spacing: Metrics.spaceSm

            ListRow {
                focusOnTab: false
                Layout.fillWidth: true
                // Out to the tile's padding: the row brings its own inset
                // (ListRow's spaceLg), and inside the column's margins its
                // glyph stood a step right of the mute glyph under it and
                // of every other tile's glyph column. Its hover fill now
                // reaches the tile's padding, as a popup row's does.
                Layout.leftMargin: -Metrics.spaceLg
                Layout.rightMargin: -Metrics.spaceLg
                visible: root.showsDevice
                readonly property var parts: AudioService.labelParts(AudioService.sink, AudioService.sinks)
                icon: AudioService.deviceIcon(AudioService.sink, false)
                title: parts.title
                subtitle: parts.subtitle
                chevron: true
                onClicked: root.openDetails()
            }
            // The bar the brightness tile has (round 24): thick, its glyph
            // inside - a click on the glyph mutes, and a muted volume's fill
            // fades - and the way into the audio page as a chevron at its end
            // while the device row above, which leads there too, is not shown.
            RowLayout {
                Layout.fillWidth: true
                // Out to the brightness bar's inset, so the two bars beside
                // each other start and end alike.
                Layout.leftMargin: root.barInset - Metrics.spaceLg
                Layout.rightMargin: root.showsDevice ? 0 : Metrics.spaceSm - Metrics.spaceLg
                spacing: Metrics.spaceSm
                ShellSlider {
                    focusOnTab: false
                    Layout.fillWidth: true
                    large: true
                    glyph: AudioService.volumeIcon(AudioService.volume, AudioService.muted)
                    glyphClickable: true
                    onGlyphClicked: AudioService.toggleMute(AudioService.sink)
                    dimmed: AudioService.muted
                    accessibleName: "Output volume"
                    value: AudioService.volume
                    enabledState: AudioService.sink !== null
                    onMoved: value => AudioService.setVolume(AudioService.sink, value)
                }
                ShellButton {
                    focusOnTab: false
                    visible: !root.showsDevice
                    icon: Icons.forward
                    variant: "ghost"; compact: true; iconSize: Metrics.iconXs
                    toolTip: "Audio settings"
                    onClicked: root.openDetails()
                }
            }
        }

        ColumnLayout {
            visible: root.shownTab === "apps"
            Layout.fillWidth: true
            spacing: Metrics.spaceXs

            EmptyState {
                Layout.fillWidth: true
                Layout.topMargin: Metrics.spaceSm
                visible: AudioService.playbackStreams.length === 0
                icon: "󰝛"
                title: "No app is playing audio"
            }
            Repeater {
                // Kept rows, not rebuilt ones: the streams are a new list
                // whenever any PipeWire node comes or goes (a notification
                // sound, a browser tab), and a rebuilt row ended the drag of
                // its slider under the hand. The nodes keep their identity.
                model: ScriptModel { values: AudioService.playbackStreams.slice(0, 3) }
                StreamRow { required property var modelData; node: modelData; showOutput: false; Layout.fillWidth: true }
            }
        }
    }
}
