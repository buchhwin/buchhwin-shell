import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    id: page
    // The calendars are asked for while the page is in view, not while Settings keeps it
    // on another workspace or scrolled away (PageActivity).
    PageActivity { id: activity }
    readonly property CalendarDemand calendarDemand: CalendarDemand { active: activity.active }
    spacing: Metrics.settingsGroupGap

    Repeater {
        model: CalendarService.status === "ok" ? CalendarService.calendarGroups : []
        SettingsSection {
            id: groupSection
            required property var modelData
            Layout.fillWidth: true
            title: modelData.name

            Repeater {
                model: groupSection.modelData.calendars
                ListRow {
                    id: calendarRow
                    required property var modelData
                    readonly property bool shown: CalendarService.hiddenIds.indexOf(modelData.id) < 0
                    Layout.fillWidth: true
                    Layout.leftMargin: -Metrics.settingsCardPadX
                    Layout.rightMargin: -Metrics.settingsCardPadX
                    compact: true
                    level: 1
                    icon: modelData.icon === "view-pim-tasks" ? "󰄲" : modelData.icon === "view-calendar-birthday" ? "󰃩" : "󰃭"
                    title: modelData.name
                    active: shown
                    onClicked: CalendarService.setCalendarVisible(modelData.id, !shown)
                    // The row is the one tab stop; the toggle keeps its click.
                    ShellToggle {
                        focusOnTab: false
                        checked: calendarRow.shown
                        onToggled: value => CalendarService.setCalendarVisible(calendarRow.modelData.id, value)
                    }
                }
            }
        }
    }

    WeatherSection { Layout.fillWidth: true }
}
