import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The open notch's calendar page (round 26; its second look, 16.12. - the
// user: large and visual). Today at the left as a leaf off a wall
// calendar: the weekday, the day's number large in the accent, the month.
// At the right today's events as cards - their calendar's colour, when,
// what, Join for a meeting about to start; the ones over dimmed - or, on a
// day without any, the month with the days that have events marked.
// Nothing is edited here (the dashboard and the events popup do that).
// The calendar is asked for while the page shows (CalendarDemand), as
// every events view does.
Item {
    id: root
    required property var notch
    readonly property var bodyTypes: ["calendar"]
    readonly property date now: WallClock.minute
    readonly property CalendarDemand calendarDemand: CalendarDemand {}
    readonly property var events: CalendarService.eventsFor(root.now)
    // Three cards at most; past that, two and the rest as a figure.
    readonly property int fits: 3
    readonly property var shownEvents: events.slice(0, events.length > fits ? fits - 1 : fits)
    // The month the marks are for: this one (the dashboard may have left
    // another in view).
    Component.onCompleted: CalendarService.showMonth(now.getFullYear(), now.getMonth())

    RowLayout {
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        anchors.rightMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        spacing: Metrics.spaceXxl

        // ---- today -------------------------------------------------------
        ColumnLayout {
            Layout.preferredWidth: Metrics.notchPageCalendarDay
            Layout.alignment: Qt.AlignVCenter
            spacing: 0
            ShellText {
                Layout.alignment: Qt.AlignHCenter
                text: SettingsService.locale.toString(root.now, "dddd")
                role: "title"
                color: Colors.notchAccent
                font.weight: Typography.semibold
            }
            DigitText {
                Layout.alignment: Qt.AlignHCenter
                text: String(root.now.getDate())
                color: Colors.notchText
                pixelSize: Typography.displaySize * 1.5
                weight: Typography.bold
                bold: true
            }
            ShellText {
                Layout.alignment: Qt.AlignHCenter
                text: SettingsService.locale.toString(root.now, "MMMM")
                color: Colors.notchMutedText
            }
        }

        // ---- today's events, or the month ----------------------------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Metrics.spaceSm
            visible: root.events.length > 0

            Repeater {
                model: root.shownEvents
                Rectangle {
                    id: card
                    required property var modelData
                    readonly property bool past: !modelData.allDay && modelData.end <= root.now
                    Layout.fillWidth: true
                    Layout.preferredHeight: Metrics.notchPageEventCard
                    radius: Metrics.radiusInner
                    color: Colors.notchButton
                    opacity: past ? Effects.mutedOpacity : 1
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Metrics.spaceMd
                        anchors.rightMargin: Metrics.spaceMd
                        spacing: Metrics.spaceMd
                        Rectangle {
                            Layout.preferredWidth: Metrics.spaceXs
                            Layout.fillHeight: true
                            Layout.topMargin: Metrics.spaceSm
                            Layout.bottomMargin: Metrics.spaceSm
                            radius: width / 2
                            color: CalendarService.colorFor(card.modelData) // style: an event keeps its calendar's colour
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 0
                            ShellText {
                                Layout.fillWidth: true
                                text: card.modelData.title
                                color: Colors.notchText
                                font.weight: Typography.semibold
                                elide: Text.ElideRight
                            }
                            // The time, for a timed one: an all-day one is its title.
                            ShellText {
                                visible: !card.modelData.allDay
                                text: CalendarService.formatRange(card.modelData)
                                role: "small"
                                color: Colors.notchMutedText
                                font.features: { "tnum": 1 }
                            }
                        }
                        MeetingJoinButton {
                            event: card.modelData
                            now: root.now
                        }
                    }
                }
            }
            // The ones that did not fit, as a figure.
            ShellText {
                Layout.alignment: Qt.AlignHCenter
                visible: root.events.length > root.fits
                text: "+" + (root.events.length - root.shownEvents.length)
                role: "small"
                color: Colors.notchMutedText
                font.features: { "tnum": 1 }
            }
            Item { Layout.fillHeight: true }
        }

        CalendarMonth {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            visible: root.events.length === 0
            today: root.now
            showHeader: false
            dayHeight: Metrics.notchPageDay
            dayRole: "small"
            eventDays: CalendarService.eventDays
            textColor: Colors.notchText
            mutedTextColor: Colors.notchSubtleText
            subtleColor: Colors.notchSubtleText
            todayFill: Colors.notchAccent
            todayText: Colors.notchAccentText
            markColor: Colors.notchAccent
        }
    }
}
