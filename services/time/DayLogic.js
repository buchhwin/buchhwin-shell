.pragma library

// How far the day has gone, for the day-progress widget: a share of the 24
// hours, the hours that have begun (one dot each), and what is left - read
// from a Date, so a test can ask any minute.
var HOURS = 24

// 0 at midnight, 1 at the next one.
function fraction(date) {
    if (!(date instanceof Date) || isNaN(date.getTime())) return 0
    return (date.getHours() * 60 + date.getMinutes()) / (HOURS * 60)
}

// The hours that have begun: the dots that are lit (1-24; the hour that is
// running counts once it has begun).
function hoursLit(date) {
    if (!(date instanceof Date) || isNaN(date.getTime())) return 0
    return date.getHours() + 1
}

// "62%" of the day.
function percentText(date) {
    return Math.floor(fraction(date) * 100) + "%"
}

// What is left until midnight: "9h 07m", "45m".
function remainingText(date) {
    if (!(date instanceof Date) || isNaN(date.getTime())) return ""
    const left = HOURS * 60 - (date.getHours() * 60 + date.getMinutes())
    const hours = Math.floor(left / 60)
    const minutes = left % 60
    return hours > 0 ? hours + "h " + (minutes < 10 ? "0" : "") + minutes + "m" : minutes + "m"
}
