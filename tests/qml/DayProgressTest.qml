import Quickshell
import QtQuick
import qs.theme
import qs.services
import "Harness.js" as T
import "../../services/time/DayLogic.js" as Day
import "../../shell/widgets"

// The day-progress widget's arithmetic (DayLogic) at chosen minutes, the
// widget itself in the registry and drawn, and the date widget's card face:
// only under a look that draws its digits as dots, only lying across a
// medium or large cell.
ShellRoot {
    id: root

    FloatingWindow {
        implicitWidth: 700
        implicitHeight: 400
        visible: true
        Column {
            DayProgressWidget { id: progress; sizeClass: "medium" }
            DateWidget { id: dateSmall; sizeClass: "small" }
            DateWidget { id: dateCard; sizeClass: "medium" }
        }
    }

    function at(h, m) { return new Date(2026, 10, 18, h, m) }

    Timer {
        interval: 50
        repeat: true
        running: true
        property int waits: 0
        onTriggered: {
            if (!SettingsService.loaded && ++waits < 100) return
            running = false
            root.check()
        }
    }

    function check() {
        T.eq([Day.fraction(at(0, 0)), Day.fraction(at(12, 0)), Day.fraction(at(23, 59)) < 1], [0, 0.5, true], "the share of the day")
        T.eq([Day.hoursLit(at(0, 0)), Day.hoursLit(at(14, 52)), Day.hoursLit(at(23, 59))], [1, 15, 24], "the hours begun are the dots lit")
        T.eq([Day.percentText(at(14, 52)), Day.remainingText(at(14, 52)), Day.remainingText(at(23, 15))], ["61%", "9h 08m", "45m"],
             "what the caption says")
        T.eq([Day.fraction("nonsense"), Day.hoursLit(null), Day.remainingText(undefined)], [0, 0, ""], "no date, nothing")
        T.eq(WidgetRegistry.types.dayProgress.file, "DayProgressWidget.qml", "a registry widget")
        T.ok(progress.implicitWidth > 0 && progress.implicitHeight > progress.dot, "drawn: the dots and a caption under them")
        T.ok(progress.lit >= 1 && progress.lit <= 24, "lit up to the hour that runs")

        SettingsService.set("appearance.digits", "text")
        T.eq([dateSmall.cardFace, dateCard.cardFace], [false, false], "in the font: the date as text")
        SettingsService.set("appearance.digits", "dots")
        T.eq([dateSmall.cardFace, dateCard.cardFace], [false, true], "in dots: a card in a medium cell, text in a small one")
        T.ok(dateCard.implicitHeight > dateSmall.implicitHeight, "the card stands taller than the line")
        SettingsService.set("appearance.digits", "text")
        T.finish("DayProgressTest")
    }
}
