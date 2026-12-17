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

    SettingsSection {
        Layout.fillWidth: true
        title: "Source"
        // Whether the dashboard's new events can go into them depends on the
        // distribution: they are written through KDE's Akonadi Python
        // bindings, which Fedora packages and Arch does not
        // (CalendarService.writerState, asked once when the calendar starts).
        hint: CalendarService.writerReady
            ? "Reads the KDE calendars, like the Plasma clock, and new events from the dashboard go into them. Google accounts and other calendars are set up in Merkuro (KDE)."
            : CalendarService.writerState === "missing"
            ? "Reads the KDE calendars, like the Plasma clock. This system lacks KDE's Akonadi Python bindings, so new events are made in Merkuro (KDE), where Google accounts and other calendars are set up too."
            : "Reads the KDE calendars, like the Plasma clock. Google accounts and other calendars are set up in Merkuro (KDE)."

        ListRow {
            focusOnTab: false
            interactive: false
            Layout.fillWidth: true
            icon: "󰸗"
            active: CalendarService.status === "ok"
            title: "KDE calendars (Akonadi)"
            subtitle: CalendarService.status === "ok"
                ? CalendarService.visibleCalendarCount + " of " + CalendarService.calendarRows.filter(row => row.selectable).length + " calendars visible"
                : CalendarService.status === "unavailable" ? "Not reachable. Is Akonadi running?"
                : CalendarService.status === "sandbox" ? "Not available in the test session"
                : CalendarService.status === "disabled" ? "Turned off" : "Loading …"
            ShellToggle {
                checked: SettingsService.value("calendar.enabled")
                onToggled: value => SettingsService.set("calendar.enabled", value)
            }
        }

        RowLayout {
            spacing: Metrics.spaceSm
            ShellButton { icon: "󰃭"; text: "Manage in Merkuro"; onClicked: CalendarService.openManager() }
            ShellButton {
                icon: Icons.refresh
                text: "Refresh"
                enabledState: CalendarService.status === "ok"
                onClicked: CalendarService.refresh()
            }
        }
    }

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
