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
    // The card itself opens the audio page: the slider, the mute glyph and the tabs keep
    // their own clicks above this.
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
    implicitHeight: Math.max(Metrics.tileHeight, column.implicitHeight + Metrics.spaceLg * 2)

    // The shape of the cell it was given and how many rows tall it is. A card too short for
    // the tabs plus what is under them keeps the volume row and drops the tabs rather than
    // showing the top half of all three; the device row above the volume stays from three
    // rows, where it fits (QuickLogic.audioParts).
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
        // Centred in the cell rather than stretched across it: a layout that fills the cell
        // hands every spare pixel to whichever child is a layout itself. Centred, a cell
        // that is too short overflows instead, and TileSlot clips that to the cell's own
        // edge.
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Metrics.spaceLg
        anchors.rightMargin: Metrics.spaceLg
        spacing: Metrics.spaceMd

        SegmentedControl {
            focusOnTab: false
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
                // Out to the tile's padding: the row brings its own inset (ListRow's
                // spaceLg), so its glyph lines up with the mute glyph under it and every
                // other tile's glyph column, and its hover fill reaches the tile's padding,
                // as a popup row's does.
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
            // The row the brightness tile has: the mute as the glyph before the slider, the
            // figure after it, and the way into the audio page as a chevron at its end while
            // the device row above, which leads there too, is not shown.
            RowLayout {
                Layout.fillWidth: true
                Layout.rightMargin: root.showsDevice ? 0 : Metrics.spaceSm - Metrics.spaceLg
                spacing: Metrics.spaceSm
                ShellButton {
                    focusOnTab: false
                    icon: AudioService.volumeIcon(AudioService.volume, AudioService.muted)
                    iconSize: Metrics.iconMd
                    variant: "ghost"; compact: true
                    toolTip: AudioService.muted ? "Unmute" : "Mute"
                    enabledState: AudioService.sink !== null
                    onClicked: AudioService.toggleMute(AudioService.sink)
                }
                ShellSlider {
                    focusOnTab: false
                    Layout.fillWidth: true
                    dimmed: AudioService.muted
                    accessibleName: "Output volume"
                    value: AudioService.volume
                    enabledState: AudioService.sink !== null
                    onMoved: value => AudioService.setVolume(AudioService.sink, value)
                }
                ShellText {
                    Layout.minimumWidth: Metrics.iconXl
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(AudioService.volume * 100) + "%"  // digits: font - beside its own level
                    role: "small"; muted: true
                    font.features: { "tnum": 1 }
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
                // Kept rows, not rebuilt ones: the streams are a new list whenever any
                // PipeWire node comes or goes, and a rebuilt row ends the drag of its
                // slider under the hand. The nodes keep their identity.
                model: ScriptModel { values: AudioService.playbackStreams.slice(0, 3) }
                StreamRow { required property var modelData; node: modelData; Layout.fillWidth: true }
            }
        }
    }
}
