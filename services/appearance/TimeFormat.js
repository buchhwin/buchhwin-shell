.pragma library

// The one place a time is turned into text, so every clock follows the 12/24-hour setting. `twelve`
// is a boolean rather than the setting, and the locale question is answered by SettingsService
// (`Qt.locale(...).timeFormat()` needs the QML `Locale` enum, which a pragma library cannot reach).
// Arithmetic and string work, unit tested as such.

// The hour as it should be shown. 24-hour keeps the leading zero, because a
// column of times has to line up; 12-hour drops it, because "06:52 PM" is not
// how anyone writes it.
function hour(date, twelve) {
    const value = date.getHours()
    if (!twelve) return value < 10 ? "0" + value : String(value)
    const shown = value % 12
    return String(shown === 0 ? 12 : shown)
}

function minute(date) {
    const value = date.getMinutes()
    return value < 10 ? "0" + value : String(value)
}

// "AM"/"PM", and an empty string on a 24-hour clock so a caller can append it
// unconditionally.
function suffix(date, twelve) {
    if (!twelve) return ""
    return date.getHours() < 12 ? "AM" : "PM"
}

// The whole time. `separator` is what goes between the two numbers - the
// clock widget uses " : " at its largest size and ":" in a pill.
function time(date, twelve, separator) {
    const middle = separator === undefined ? ":" : String(separator)
    const tail = suffix(date, twelve)
    return hour(date, twelve) + middle + minute(date) + (tail.length ? " " + tail : "")
}

// An hour on its own, for the weather strip: "14" or "2 PM".
function hourLabel(date, twelve) {
    const tail = suffix(date, twelve)
    return hour(date, twelve) + (tail.length ? " " + tail : "")
}
