import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/notch/NotchLogic.js" as Logic
import "../../services/appearance/DateFormat.js" as DateFormat

// The expanded notch's simple look (notch.overviewStyle "simple", Settings >
// Bar & notch > Overview): one fixed line instead of the grid the user
// arranges - the time, large and a little let through, over the date at the
// left; at the right what is playing with its cover, a hairline, and the
// workspaces. Nothing to arrange and nothing else in it: the arranged
// overview (NotchOverview) is the other choice.
//
// Loaded only while the notch is expanded, as the overview is.
Item {
    id: root
    required property var notch
    readonly property date now: WallClock.minute
    readonly property bool mediaPreview: NotchService.mediaPreview
    readonly property bool hasMedia: mediaPreview || (MprisService.hasPlayer && MprisService.title.length > 0)
    // What it draws, for the notch's report (the smoke test counts them).
    readonly property var bodyTypes: hasMedia ? ["clock", "media", "workspace"] : ["clock", "workspace"]
    // The time, for the clock that travels (ClockFlight: in from the strip,
    // on into the control center), and hidden while it does.
    readonly property Item clock: simpleClock
    property bool clockHidden: false
    // A click on the time opens the control center out of the open notch.
    signal clockClicked()
    // On a side (round 25): the same three things stacked, the time on top,
    // in a card as narrow as they are.
    property bool vertical: false
    readonly property real sidePadding: Metrics.notchExpandedPadding + (vertical ? 0 : Metrics.notchSimpleSide)
    implicitHeight: line.implicitHeight + Metrics.notchExpandedPadding * 2
    implicitWidth: line.implicitWidth + sidePadding * 2

    GridLayout {
        id: line
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: root.sidePadding
        anchors.rightMargin: root.sidePadding
        columns: root.vertical ? 1 : 3
        rowSpacing: Metrics.spaceLg
        columnSpacing: Metrics.spaceXl

        ColumnLayout {
            Layout.alignment: Qt.AlignVCenter
            spacing: 0
            // One item, named: the clock that is to travel between the strip,
            // this and the control center (a shared element, later).
            DigitText {
                id: simpleClock
                objectName: "notchSimpleClock"
                text: Logic.timeText(root.now, SettingsService.twelveHourClock)
                color: Colors.notchText
                // As the strip's time and the lock's clock: a quieter white.
                opacity: root.clockHidden ? 0 : clockMouse.pressed ? Effects.mutedOpacity : Effects.notchClockGlass
                MouseArea {
                    id: clockMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clockClicked()
                }
                pixelSize: Typography.notchSimpleTimeSize
                weight: Typography.bold
                bold: true
                letterSpacing: Typography.pillClockTracking
            }
            ShellText {
                text: DateFormat.date(root.now, SettingsService.locale, "long")
                color: Colors.notchMutedText
            }
        }

        Item { Layout.fillWidth: true; visible: !root.vertical }

        ColumnLayout {
            Layout.alignment: root.vertical ? Qt.AlignLeft : Qt.AlignVCenter | Qt.AlignRight
            spacing: Metrics.spaceSm

            // What is playing: a click plays or pauses it.
            Item {
                id: media
                Layout.alignment: root.vertical ? Qt.AlignLeft : Qt.AlignRight
                visible: root.hasMedia
                implicitWidth: mediaRow.implicitWidth
                implicitHeight: mediaRow.implicitHeight
                opacity: mediaMouse.pressed ? Effects.mutedOpacity : 1
                RowLayout {
                    id: mediaRow
                    spacing: Metrics.spaceMd
                    ColumnLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 0
                        ShellText {
                            Layout.alignment: Qt.AlignRight
                            Layout.maximumWidth: Metrics.notchDisplayTextWidth
                            horizontalAlignment: Text.AlignRight
                            text: root.mediaPreview ? "Preview" : MprisService.title
                            font.weight: Typography.semibold
                            color: Colors.notchText
                        }
                        ShellText {
                            Layout.alignment: Qt.AlignRight
                            Layout.maximumWidth: Metrics.notchDisplayTextWidth
                            horizontalAlignment: Text.AlignRight
                            visible: text.length > 0
                            text: root.mediaPreview ? "Artist" : MprisService.artist
                            role: "small"
                            color: Colors.notchMutedText
                        }
                    }
                    Rectangle {
                        Layout.preferredWidth: Metrics.notchSimpleCover
                        Layout.preferredHeight: Metrics.notchSimpleCover
                        radius: Metrics.radiusInner
                        color: Colors.notchCoverFallback
                        // Paused, the cover dims (round 24): the click plays
                        // or pauses, and this is what shows which it did.
                        opacity: root.mediaPreview || MprisService.playing ? 1 : Effects.mutedOpacity
                        Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                        RoundedImage {
                            id: simpleCover
                            anchors.fill: parent
                            radius: parent.radius
                            source: root.mediaPreview ? "" : MprisService.artUrl
                            visible: status === Image.Ready
                            fillMode: Image.PreserveAspectCrop
                            sourceWidth: Metrics.notchSimpleCover * 2
                        }
                        // No cover: the note, as the arranged overview and
                        // the media card draw it.
                        ShellIcon {
                            anchors.centerIn: parent
                            visible: simpleCover.status !== Image.Ready
                            glyph: "󰎆"
                            size: Metrics.iconLg
                            color: Colors.notchMutedText
                        }
                    }
                }
                MouseArea {
                    id: mediaMouse
                    anchors.fill: parent
                    // The preview's track (NotchService.mediaPreview) is drawn
                    // only: a click there played or paused the real player.
                    enabled: !root.mediaPreview && MprisService.hasPlayer
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MprisService.togglePlaying()
                }
            }

            Rectangle {
                Layout.alignment: root.vertical ? Qt.AlignLeft : Qt.AlignRight
                Layout.preferredWidth: Math.max(Metrics.notchSimpleRule, media.visible ? media.implicitWidth : 0, spaces.item ? spaces.item.implicitWidth : 0)
                visible: root.hasMedia
                implicitHeight: Metrics.borderWidth
                color: Colors.notchFieldBorder
            }

            // The workspaces of this screen, as the strip draws them (the
            // style is Settings > Bar & notch's): a click goes there.
            Loader {
                id: spaces
                Layout.alignment: root.vertical ? Qt.AlignLeft : Qt.AlignRight
                readonly property var entry: WidgetRegistry.type("workspace")
                source: WidgetRegistry.source("workspace")
                onLoaded: {
                    item.instance = { id: "notch-simple-workspace", type: "workspace", screen: root.notch.screenName,
                                      options: Object.assign({}, entry && entry.options ? entry.options : {}) }
                    item.sizeClass = "small"
                    item.inGroup = true
                    item.textColor = Colors.notchText
                    item.mutedTextColor = Colors.notchMutedText
                    if (item.onDark !== undefined) item.onDark = true
                }
            }
        }
    }
}
