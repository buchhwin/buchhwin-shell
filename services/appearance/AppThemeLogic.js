.pragma library

// The effective theme, for theme/Colors.qml. Apps following the theme (a
// Plasma colour scheme and the GNOME keys switched with the shell's) were
// opt-in from round 9 to round 23, never used, and are gone with their
// restore script; the name of this file stayed with its one caller.
// Unit tested (tests/qml/AppThemeTest.qml).

// "auto" is dark from 19:00 to 07:00, or from sunset to sunrise when
// Settings > Appearance says so and the sun is known at the weather place:
// `sunNight` is SunService's answer then (a boolean), and anything else -
// the clock choice, no place yet - leaves the hours to decide.
function effectiveDark(theme, hours, sunNight) {
    if (theme === "dark") return true
    if (theme !== "auto") return false
    return typeof sunNight === "boolean" ? sunNight : hours >= 19 || hours < 7
}
