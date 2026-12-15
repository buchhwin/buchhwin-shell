import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The open notch's calendar page (round 26): this month, today lit, the
// days with events marked, and today's events beside it - their calendar's
// colour, when, what; the ones over are dimmed. Nothing is edited here (the
// dashboard and the events popup do that). The calendar is asked for while
// the page shows (CalendarDemand), as every events view does.
Item {
    id: root
    required property var notch
    readonly property var bodyTypes: ["calendar"]
    readonly property date now: WallClock.minute
    readonly property CalendarDemand calendarDemand: CalendarDemand {}
    readonly property var events: CalendarService.eventsFor(root.now)
    // As many as the page holds, the rest counted in one figure.
    readonly property int fits: Math.max(1, Math.floor((list.height + list.spacing) / (Metrics.notchPageButton + list.spacing)))
    // The month the marks are for: this one (the dashboard may have left
    // another in view).
    Component.onCompleted: CalendarService.showMonth(now.getFullYear(), now.getMonth())

    RowLayout {
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        anchors.rightMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        spacing: Metrics.spaceXxl

        CalendarMonth {
            Layout.preferredWidth: (Metrics.notchPageDay + Metrics.spaceXs) * 7
            Layout.alignment: Qt.AlignVCenter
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

        ColumnLayout {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Metrics.spaceSm

            // No events: the calendar's glyph, dim, and no sentence.
            ShellIcon {
                Layout.alignment: Qt.AlignCenter
                Layout.fillHeight: true
                visible: root.events.length === 0
                glyph: "󰃭"
                size: Metrics.iconXl
                color: Colors.notchSubtleText
            }
            Repeater {
                model: root.events.slice(0, root.events.length > root.fits ? root.fits - 1 : root.fits)
                RowLayout {
                    id: row
                    required property var modelData
                    readonly property bool past: !modelData.allDay && modelData.end <= root.now
                    Layout.fillWidth: true
                    spacing: Metrics.spaceMd
                    opacity: past ? Effects.mutedOpacity : 1
                    Rectangle {
                        Layout.preferredWidth: Metrics.spaceXs
                        Layout.fillHeight: true
                        radius: width / 2
                        color: CalendarService.colorFor(row.modelData) // style: an event keeps its calendar's colour
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        // The time, for a timed one: an all-day one is its title.
                        ShellText {
                            visible: !row.modelData.allDay
                            text: CalendarService.formatRange(row.modelData)
                            role: "caption"
                            color: Colors.notchMutedText
                            font.features: { "tnum": 1 }
                        }
                        ShellText {
                            Layout.fillWidth: true
                            text: row.modelData.title
                            role: "small"
                            color: Colors.notchText
                            elide: Text.ElideRight
                        }
                    }
                    MeetingJoinButton {
                        event: row.modelData
                        now: root.now
                    }
                }
            }
            // The ones that did not fit, as a figure.
            ShellText {
                visible: root.events.length > root.fits
                text: "+" + (root.events.length - root.fits + 1)
                role: "small"
                color: Colors.notchMutedText
                font.features: { "tnum": 1 }
            }
            Item { Layout.fillHeight: true; visible: root.events.length > 0 }
        }
    }
}
