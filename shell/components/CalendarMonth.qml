import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services

// Month grid (Monday first) with navigation, today highlighted, optional event dots and a selectable day.
ColumnLayout {
    id: root
    property date today: new Date()
    property int year: today.getFullYear()
    property int month: today.getMonth()
    // { "yyyy-MM-dd": true | "#rrggbb" } for days with events (optional colour).
    property var eventDays: ({})
    property date selectedDate: today
    property bool selectable: false
    // Whether the chosen day is drawn as chosen (the dashboard: while its day pane is open).
    property bool markSelected: true
    signal daySelected(date day)
    // A day cell clicked or chosen with the keys, before `daySelected`; the title's way back
    // to today is not one.
    signal dayClicked(date day)
    spacing: Metrics.spaceMd
    // The open notch's calendar draws the month without its header, on black, smaller.
    property bool showHeader: true
    property int dayHeight: Metrics.controlHeight
    property string dayRole: "body"
    property color textColor: Colors.text
    property color mutedTextColor: Colors.mutedText
    property color subtleColor: Colors.subtleText
    property color todayFill: Colors.accentFill
    property color todayText: Colors.accentFillText
    property color markColor: Colors.accentLine

    function shift(delta) {
        const next = new Date(year, month + delta, 1)
        year = next.getFullYear()
        month = next.getMonth()
    }

    function reset() {
        year = today.getFullYear()
        month = today.getMonth()
        selectedDate = today
    }

    // Choosing rebuilds the cells and destroys this delegate, so everything is read first. Keyboard
    // focus moves to the new cell, or the next arrow would start at the panel's first control.
    function choose(cell, refocus) {
        const date = cell.modelData.date
        const inMonth = cell.modelData.inMonth
        root.dayClicked(date)
        root.daySelected(date)
        root.selectedDate = date
        if (!inMonth) {
            root.year = date.getFullYear()
            root.month = date.getMonth()
        }
        if (refocus) Qt.callLater(root.focusDay, root.key(date))
    }

    function focusDay(dayKey) {
        for (let i = 0; i < days.count; ++i) {
            const item = days.itemAt(i)
            if (item && root.key(item.modelData.date) === dayKey) {
                item.forceActiveFocus(Qt.TabFocusReason)
                return
            }
        }
    }

    function backToToday() {
        root.reset()
        root.daySelected(root.today)
    }

    function key(date) {
        return date.getFullYear() + "-" + String(date.getMonth() + 1).padStart(2, "0") + "-" + String(date.getDate()).padStart(2, "0")
    }

    readonly property var cells: {
        const first = new Date(year, month, 1)
        const offset = (first.getDay() + 6) % 7
        const selectedKey = key(root.selectedDate)
        const result = []
        for (let i = 0; i < 42; ++i) {
            const day = new Date(year, month, 1 - offset + i)
            const dayKey = key(day)
            result.push({
                date: day,
                day: day.getDate(),
                inMonth: day.getMonth() === month,
                today: day.toDateString() === root.today.toDateString(),
                selected: root.selectable && root.markSelected && dayKey === selectedKey,
                hasEvents: root.eventDays[dayKey] !== undefined,
                eventColor: typeof root.eventDays[dayKey] === "string" ? root.eventDays[dayKey] : ""
            })
        }
        return result
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.showHeader
        ShellButton { focusOnTab: false; toolTip: "Previous month"; icon: Icons.back; variant: "ghost"; compact: true; onClicked: root.shift(-1) }
        ShellText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: SettingsService.locale.toString(new Date(root.year, root.month, 1), "MMMM yyyy")
            role: "title"
            // A click goes back to today; a stop for the panel's keys too.
            property bool focusOnTab: false
            readonly property bool available: root.selectable
            activeFocusOnTab: focusOnTab && root.selectable
            Keys.onReturnPressed: root.backToToday()
            Keys.onEnterPressed: root.backToToday()
            Keys.onSpacePressed: root.backToToday()
            Accessible.role: root.selectable ? Accessible.Button : Accessible.StaticText
            Accessible.name: text
            Accessible.description: root.selectable ? "Back to today" : ""
            Accessible.onPressAction: if (root.selectable) root.backToToday()
            FocusRing { active: parent.activeFocus; controlRadius: Metrics.radiusInner }
            MouseArea {
                anchors.fill: parent
                enabled: root.selectable
                cursorShape: root.selectable ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.backToToday()
            }
        }
        ShellButton { focusOnTab: false; toolTip: "Next month"; icon: Icons.forward; variant: "ghost"; compact: true; onClicked: root.shift(1) }
    }

    // Every cell asks for the same token width: without one the weekday names shared the row out
    // unevenly and squeezed some columns together.
    GridLayout {
        Layout.fillWidth: true
        columns: 7
        rowSpacing: root.dayHeight < Metrics.controlHeight ? 0 : Metrics.spaceXs
        columnSpacing: Metrics.spaceXs

        Repeater {
            model: 7
            ShellText {
                required property int index
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                horizontalAlignment: Text.AlignHCenter
                // One letter: the column says which day it is.
                text: SettingsService.locale.dayName((index + 1) % 7, Locale.NarrowFormat)
                role: "small"
                color: root.mutedTextColor
            }
        }

        Repeater {
            id: days
            model: root.cells
            Item {
                id: cell
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: root.dayHeight
                // A key stop only where a day can be chosen; Return or Space chooses it like a click.
                property bool focusOnTab: false
                readonly property bool available: root.selectable
                activeFocusOnTab: focusOnTab && root.selectable
                Keys.onReturnPressed: root.choose(cell, true)
                Keys.onEnterPressed: root.choose(cell, true)
                Keys.onSpacePressed: root.choose(cell, true)
                Accessible.role: root.selectable ? Accessible.Button : Accessible.StaticText
                Accessible.name: SettingsService.locale.toString(cell.modelData.date, SettingsService.locale.dateFormat(Locale.LongFormat))
                Accessible.description: cell.modelData.hasEvents ? "Has events" : ""
                Accessible.onPressAction: if (root.selectable) root.choose(cell, false)
                Rectangle {
                    anchors.centerIn: parent
                    width: root.dayHeight
                    height: width
                    radius: width / 2
                    color: cell.modelData.today ? root.todayFill
                        : cell.modelData.selected ? Colors.accentSoft
                        : dayMouse.containsMouse ? Colors.hover : "transparent"
                    border.width: cell.modelData.selected && !cell.modelData.today ? Metrics.borderWidth : 0
                    border.color: Colors.accentBorder
                    FocusRing { active: cell.activeFocus; controlRadius: parent.radius }
                }
                ShellText {
                    anchors.centerIn: parent
                    role: root.dayRole
                    text: cell.modelData.day
                    // A day of another month is still a number to read: mutedText, not subtleText (for marks).
                    color: cell.modelData.today ? root.todayText : cell.modelData.inMonth ? root.textColor : root.mutedTextColor
                }
                Rectangle {
                    visible: cell.modelData.hasEvents
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Metrics.spaceXxs
                    width: Metrics.spaceXs
                    height: width
                    radius: width / 2
                    // The accent's 3:1 line when no calendar names a colour (raw teal was 1.2:1 on a light card).
                    color: cell.modelData.today ? root.todayText
                        : !cell.modelData.inMonth ? root.subtleColor
                        : cell.modelData.eventColor.length ? cell.modelData.eventColor : root.markColor
                }
                MouseArea {
                    id: dayMouse
                    anchors.fill: parent
                    enabled: root.selectable
                    hoverEnabled: root.selectable
                    cursorShape: root.selectable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.choose(cell, false)
                }
            }
        }
    }
}
