import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/notch/NotchLogic.js" as Logic
import "../../services/appearance/DateFormat.js" as DateFormat
import "../../services/calendar/MeetingLogic.js" as Meeting

// The open notch's Start page (NotchPages): one fixed line - the time, large and a little
// let through, over the date at the left; at the right what is playing with its cover, a
// hairline, and the workspaces - and under it (`showEvent`) the next event of today. Loaded
// only while the notch is expanded.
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
    // On a side: the same three things stacked, the time on top, in a card as narrow as
    // they are.
    property bool vertical: false
    readonly property real sidePadding: Metrics.notchExpandedPadding + (vertical ? 0 : Metrics.notchSimpleSide)
    implicitHeight: line.implicitHeight + Metrics.notchExpandedPadding * 2
        + (eventLine.visible ? eventLine.implicitHeight + Metrics.spaceMd : 0)
    implicitWidth: line.implicitWidth + sidePadding * 2

    // ---- the day's next event ---------------------------------------------
    // A meeting that offers Join now, else the next timed event left today
    // (NotchLogic.dayEvent), from the copy of today the calendar's hint keeps
    // (CalendarService.hintToday): asked for while the page shows, sampled at most once an
    // hour, never the backend held open for it.
    property bool showEvent: false
    readonly property CalendarDemand calendarDemand: CalendarDemand { hint: true; active: root.showEvent }
    readonly property var dayEvent: {
        if (!showEvent) return null
        const remaining = CalendarService.hintToday(root.now)
        return Logic.dayEvent(remaining, Meeting.nextJoin(remaining, root.now))
    }

    GridLayout {
        id: line
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        // Above the event's line, which stands at the bottom.
        anchors.bottomMargin: Metrics.notchExpandedPadding + (eventLine.visible ? eventLine.height + Metrics.spaceMd : 0)
        anchors.leftMargin: root.sidePadding
        anchors.rightMargin: root.sidePadding
        columns: root.vertical ? 1 : 3
        rowSpacing: Metrics.spaceLg
        columnSpacing: Metrics.spaceXl

        ColumnLayout {
            Layout.alignment: Qt.AlignVCenter
            spacing: 0
            // One item, named: the clock that travels between the strip, this and the
            // control center.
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
                // Stacked on a side, the block is the card's left-aligned column: the
                // cover first and the text after it, flush left, and never wider than
                // the widest card leaves beside the cover.
                RowLayout {
                    id: mediaRow
                    spacing: Metrics.spaceMd
                    layoutDirection: root.vertical ? Qt.RightToLeft : Qt.LeftToRight
                    readonly property real textWidth: root.vertical
                        ? Math.min(Metrics.notchDisplayTextWidth, Metrics.notchSideMaxWidth - root.sidePadding * 2
                                   - Metrics.notchSimpleCover - Metrics.spaceMd)
                        : Metrics.notchDisplayTextWidth
                    readonly property int textAlign: root.vertical ? Qt.AlignLeft : Qt.AlignRight
                    ColumnLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 0
                        ShellText {
                            Layout.alignment: mediaRow.textAlign
                            Layout.maximumWidth: mediaRow.textWidth
                            horizontalAlignment: root.vertical ? Text.AlignLeft : Text.AlignRight
                            text: root.mediaPreview ? "Preview" : MprisService.title
                            font.weight: Typography.semibold
                            color: Colors.notchText
                        }
                        ShellText {
                            Layout.alignment: mediaRow.textAlign
                            Layout.maximumWidth: mediaRow.textWidth
                            horizontalAlignment: root.vertical ? Text.AlignLeft : Text.AlignRight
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
                        // Paused, the cover dims: the click plays or pauses, and this is
                        // what shows which it did.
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
                        // No cover: the note, as the media card draws it.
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
                    // The preview's track (NotchService.mediaPreview) is drawn only: a
                    // click there would play or pause the real player.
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

            // The workspaces of this screen, as the strip draws them: a
            // click goes there.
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

    // The next event: its calendar's colour, when, what - and Join for a
    // meeting about to start. A click on it turns to the month and the day.
    RowLayout {
        id: eventLine
        visible: root.dayEvent !== null
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.sidePadding
        anchors.rightMargin: root.sidePadding
        anchors.bottomMargin: Metrics.notchExpandedPadding
        spacing: Metrics.spaceSm
        readonly property var event: root.dayEvent ? root.dayEvent.event : null
        Rectangle {
            Layout.preferredWidth: Metrics.notchPageDot * 2
            Layout.preferredHeight: Metrics.notchPageDot * 2
            radius: width / 2
            color: eventLine.event ? CalendarService.colorFor(eventLine.event) : Colors.notchAccent
        }
        ShellText {
            text: eventLine.event ? CalendarService.formatRange(eventLine.event) : ""
            role: "small"
            color: Colors.notchMutedText
            font.features: { "tnum": 1 }
        }
        ShellText {
            Layout.fillWidth: true
            text: eventLine.event ? eventLine.event.title : ""
            role: "small"
            color: Colors.notchText
            elide: Text.ElideRight
            MouseArea {
                anchors.fill: parent
                enabled: root.notch.pageList.indexOf("calendar") >= 0
                cursorShape: Qt.PointingHandCursor
                onClicked: root.notch.showPage("calendar")
            }
        }
        // Only for a meeting about to start or running (MeetingLogic.soonJoin).
        MeetingJoinButton {
            event: root.dayEvent && root.dayEvent.join ? eventLine.event : null
            now: root.now
            soon: true
        }
    }
}
