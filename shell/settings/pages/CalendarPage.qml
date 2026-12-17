import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    id: page
    readonly property CalendarDemand calendarDemand: CalendarDemand {}
    spacing: Metrics.pageGap

    Repeater {
        model: CalendarService.status === "ok" ? CalendarService.calendarGroups : []
        SettingsSection {
            id: groupSection
            required property var modelData
            Layout.fillWidth: true
            title: modelData.name
            hint: modelData.id === -1 ? "Calendars on this computer" : "The calendars of this account"

            Repeater {
                model: groupSection.modelData.calendars
                ListRow {
                    id: calendarRow
                    required property var modelData
                    readonly property bool shown: CalendarService.hiddenIds.indexOf(modelData.id) < 0
                    Layout.fillWidth: true
                    compact: true
                    level: 1
                    icon: modelData.icon === "view-pim-tasks" ? "󰄲" : modelData.icon === "view-calendar-birthday" ? "󰃩" : "󰃭"
                    title: modelData.name
                    active: shown
                    onClicked: CalendarService.setCalendarVisible(modelData.id, !shown)
                    // The row is the one tab stop (Space and Return toggle it
                    // through onClicked); the toggle keeps its click and takes
                    // its name from the row's title (ListRow.nameTrailing).
                    ShellToggle {
                        focusOnTab: false
                        checked: calendarRow.shown
                        onToggled: value => CalendarService.setCalendarVisible(calendarRow.modelData.id, value)
                    }
                }
            }
        }
    }

    // The weather: its place and how it shows, beside the calendar it shares
    // the dashboard and the clock's hints with.
    WeatherSection { Layout.fillWidth: true }

}
