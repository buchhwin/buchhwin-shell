import Quickshell
import QtQuick
import qs.theme
import qs.shell.components
import "Harness.js" as T

// The month's seven columns are one width each, whatever the weekday names
// are as text (a day cell without a width of its own lets the names share the
// row unevenly). Laid out in an offscreen window, since a layout places its
// children only there; no service with a side effect is started. A new minute,
// a chosen day or a sync keeps the 42 day cells and moves only their marks; a
// new month builds them anew.
ShellRoot {
    id: root

    FloatingWindow {
        implicitWidth: 480
        implicitHeight: 480

        CalendarMonth {
            id: month
            width: 420
            today: new Date(2026, 9, 16)
            selectable: true
        }
        CalendarMonth {
            id: narrow
            width: 230
            today: new Date(2026, 9, 16)
        }
    }

    function grid(of) {
        for (const child of of.children)
            if (child.columns === 7) return child
        return null
    }
    function centres(items) { return items.map(item => item.x + item.width / 2) }
    function steps(values) { return values.slice(1).map((value, index) => value - values[index]) }
    function even(values) { return Math.max(...values) - Math.min(...values) <= 1 }

    function dayCells(of) {
        return grid(of).children.filter(child => child.modelData !== undefined && child.modelData !== null
                                                 && child.modelData.date !== undefined)
    }
    function dayOf(of, date) { return dayCells(of).find(cell => cell.modelData.key === of.key(date)) }

    function checkKept() {
        const before = dayCells(month)
        const at16 = dayOf(month, new Date(2026, 9, 16))
        T.ok(at16.isToday && at16.selected, "today is marked, and chosen by default")
        month.today = new Date(2026, 9, 16, 10, 31)
        T.ok(dayCells(month).every((cell, i) => cell === before[i]), "a new minute keeps every cell")
        month.selectedDate = new Date(2026, 9, 20)
        const at20 = dayOf(month, new Date(2026, 9, 20))
        T.ok(at20.selected && !at16.selected && at16.isToday, "a chosen day moves the mark, today stays")
        month.eventDays = { "2026-10-21": "#ff0000", "2026-10-22": true }
        const at21 = dayOf(month, new Date(2026, 9, 21))
        const at22 = dayOf(month, new Date(2026, 9, 22))
        T.ok(at21.hasEvents && at21.eventColor === "#ff0000" && at22.hasEvents && at22.eventColor === "",
             "a sync marks the days with events, with their colour")
        month.today = new Date(2026, 9, 17)
        T.ok(dayOf(month, new Date(2026, 9, 17)).isToday && !at16.isToday, "midnight moves today")
        T.ok(dayCells(month).every((cell, i) => cell === before[i]), "and none of that built a cell anew")
        month.shift(1)
        T.ok(dayCells(month)[10] !== before[10], "a new month builds its cells")
    }

    function check(of, label) {
        const cells = grid(of)
        T.ok(cells !== null, label + ": the month has its grid")
        if (!cells) return
        const heads = cells.children.filter(child => typeof child.text === "string" && child.role === "small")
        const days = cells.children.filter(child => child.modelData !== undefined && child.modelData !== null
                                                   && child.modelData.date !== undefined)
        T.eq([heads.length, days.length], [7, 42], label + ": seven weekdays over six weeks")
        const headSteps = steps(centres(heads))
        T.ok(even(headSteps), label + ": the weekday columns step evenly " + JSON.stringify(headSteps))
        T.ok(even(steps(centres(days.slice(0, 7)))), label + ": and so do the days")
        T.ok(even(days.slice(0, 7).map(day => day.width)), label + ": every day cell is one width")
        T.ok(Math.abs(centres(heads)[4] - centres(days.slice(0, 7))[4]) <= 1, label + ": a day sits under its weekday")
        T.ok(heads[6].x + heads[6].width <= of.width + 1, label + ": the last column ends inside the month")
    }

    Timer {
        interval: 200
        running: true
        onTriggered: {
            root.check(month, "420 px")
            root.check(narrow, "230 px")
            root.checkKept()
            T.finish("CalendarMonthTest")
        }
    }
}
