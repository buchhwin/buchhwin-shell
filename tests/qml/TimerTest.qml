import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/timer/TimerLogic.js" as L

ShellRoot {
    Component.onCompleted: {
        T.eq([L.parseDuration("5m"), L.parseDuration("90s"), L.parseDuration("1h30m"), L.parseDuration("25"),
              L.parseDuration("1:30"), L.parseDuration(" 2 min ")], [300, 90, 5400, 1500, 90, 120],
             "the ways a duration is typed")
        T.eq([L.parseDuration(""), L.parseDuration("soon"), L.parseDuration("0"), L.parseDuration("1:75"),
              L.parseDuration("25h"), L.parseDuration(undefined)], [0, 0, 0, 0, 0, 0],
             "anything else is no timer, and nothing past a day")
        // The timer page's own time: minutes or m:ss, nothing else.
        T.eq([L.fieldSeconds("7"), L.fieldSeconds("7:30"), L.fieldSeconds("0:45"), L.fieldSeconds(" 12: "),
              L.fieldSeconds("1440")], [420, 450, 45, 720, 86400], "the field's minutes and m:ss")
        T.eq([L.fieldSeconds(""), L.fieldSeconds(":30"), L.fieldSeconds("0"), L.fieldSeconds("0:00"),
              L.fieldSeconds("7:75"), L.fieldSeconds("1441"), L.fieldSeconds("5m"), L.fieldSeconds("1:05:00"),
              L.fieldSeconds(undefined)], [0, 0, 0, 0, 0, 0, 0, 0, 0], "anything else starts nothing")
        T.eq(["", "7", "7:", "7:3", "7:30", "1440"].map(s => L.FIELD_PATTERN.test(s)), [true, true, true, true, true, true],
             "every step of a time passes the field")
        T.eq(["a", "7m", "7:300", "1:05:00", "12345", "-5", " 7"].map(s => L.FIELD_PATTERN.test(s)),
             [false, false, false, false, false, false, false], "nothing else can be typed")
        T.eq([L.remainingText(299001), L.remainingText(59000), L.remainingText(3723000), L.remainingText(-5)],
             ["5:00", "0:59", "1:02:03", "0:00"], "the time left, rounded up to the second")
        T.eq([L.fraction(150000, 300), L.fraction(0, 300), L.fraction(400000, 300), L.fraction(10, 0)],
             [0.5, 0, 1, 0], "how much is left, clamped")
        T.eq([L.label(300), L.label(60), L.label(3600), L.label(7200), L.label(45), L.label(1)],
             ["5 minutes", "1 minute", "1 hour", "2 hours", "45 seconds", "1 second"], "the duration in words")
        // The notch's field takes m:ss: each part there is, not a pile of seconds.
        T.eq([L.label(90), L.label(450), L.label(5400), L.label(3661), L.label(0)],
             ["1 minute 30 seconds", "7 minutes 30 seconds", "1 hour 30 minutes", "1 hour 1 minute 1 second", "0 seconds"],
             "a duration with seconds or minutes left over")

        // The stopwatch: worked out from the clock, nothing ticks.
        const rest = L.stopwatchRest()
        T.eq([L.stopwatchRunning(rest), L.stopwatchElapsed(rest, 5000)], [false, 0], "it stands at nothing")
        const started = L.stopwatchToggled(rest, 1000)
        T.eq([L.stopwatchRunning(started), L.stopwatchElapsed(started, 4500)], [true, 3500], "started, it counts from the clock")
        const stopped = L.stopwatchToggled(started, 6000)
        T.eq([L.stopwatchRunning(stopped), L.stopwatchElapsed(stopped, 99000)], [false, 5000], "stopped, it keeps what it ran")
        const again = L.stopwatchToggled(stopped, 10000)
        T.eq([L.stopwatchElapsed(again, 12000), L.stopwatchElapsed(again, 9000)], [7000, 5000],
             "started again it adds on, and a clock that steps back takes nothing off")
        T.eq([L.stopwatchText(0), L.stopwatchText(7250), L.stopwatchText(65999), L.stopwatchText(3723400), L.stopwatchText(-3)],
             ["0:00.0", "0:07.2", "1:05.9", "1:02:03", "0:00.0"], "m:ss.t, h:mm:ss past an hour")
        T.finish("TimerTest")
    }
}
