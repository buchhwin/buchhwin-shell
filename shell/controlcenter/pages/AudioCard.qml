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

    // Whether the overview it sits on is on screen (OverviewPage.live). The app streams are
    // bound only while the Apps tab shows them there (AudioService.trackNodes), not for
    // every open of the panel.
    property bool live: true
    readonly property bool wantsStreams: live && shownTab === "apps"
    property bool streamsTracked: false
    onWantsStreamsChanged: syncStreams()
    Component.onCompleted: syncStreams()
    Component.onDestruction: if (streamsTracked) AudioService.untrackNodes()
    function syncStreams() {
        if (wantsStreams === streamsTracked) return
        streamsTracked = wantsStreams
        if (streamsTracked) AudioService.trackNodes()
        else AudioService.untrackNodes()
    }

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
                // The device is chosen in Settings, not on the audio page: the glyph of a
                // way out of the panel, not the chevron of one more page of it.
                onClicked: PanelService.open("settings", { page: "audio" })
                ShellIcon { glyph: Icons.leavesPanel; size: Metrics.iconXs; color: Colors.mutedText }
            }
            // The row the brightness tile has: the mute as the glyph before the slider, the
            // figure after it, ending where the brightness tile's does; the tile itself is
            // the way into the audio page.
            RowLayout {
                Layout.fillWidth: true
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
                    id: systemFigure
                    Layout.minimumWidth: Metrics.iconXl
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(AudioService.volume * 100) + "%"  // digits: font - beside its own level
                    role: "small"; muted: true
                    font.features: { "tnum": 1 }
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
                visible: AudioService.appGroups.length === 0
                icon: "󰝛"
                title: "No app is playing audio"
            }
            Repeater {
                // One row per app, as the audio page has them (AppVolumeRow): Citrix's
                // three streams are one row and leave room for the next app. By the app
                // names, not the groups: a name keeps its row while its streams come and
                // go, and a rebuilt row would end a slider drag under the hand.
                // In the System tab's geometry, so the sliders keep their start and end
                // when the tabs switch: its gap and an end as wide as its figure.
                model: ScriptModel { values: AudioService.appGroups.slice(0, 3).map(group => group.key) }
                AppVolumeRow {
                    required property var modelData
                    appKey: modelData
                    Layout.fillWidth: true
                    spacing: Metrics.spaceSm
                    endWidth: Math.max(Metrics.iconXl, systemFigure.implicitWidth)
                }
            }
        }
    }
}
