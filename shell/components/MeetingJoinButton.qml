import QtQuick
import qs.theme
import qs.services

// Join for an event carrying a Teams, Meet, Zoom or Webex link; invisible otherwise, so a list can
// put one in every row. `soon` limits it to five minutes before until the end. Only an imminent or
// running meeting wears the accent, so a day of meetings is not a column of loud buttons.
ShellButton {
    focusOnTab: false
    id: join
    property var event: null
    // The surface's minute clock: the button runs no clock of its own.
    property var now: new Date()
    property bool soon: false
    readonly property var meeting: event ? CalendarService.meetingFor(event) : null
    readonly property bool starting: meeting !== null && CalendarService.soonJoin(event, now)

    visible: meeting !== null && (soon ? starting : CalendarService.listJoin(event, now))
    compact: true
    variant: starting ? "accent" : "surface"
    icon: Icons.join
    text: "Join"
    toolTip: meeting ? "Opens the " + meeting.label.replace(/^Join /, "") + " meeting" : ""
    onClicked: CalendarService.join(join.event)
}
