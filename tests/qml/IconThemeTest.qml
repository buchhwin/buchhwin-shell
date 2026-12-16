import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/session/IconThemeLogic.js" as I

// The icon theme the shell started with against the one its panels want
// now (services/session/IconThemeLogic.js, scripts/start-shell.sh).
ShellRoot {
    Component.onCompleted: {
        // SessionService loads only when something first asks it - the lock
        // button, the lid - so a mistake in it would show there first. It
        // is read here and nothing is run.
        T.eq(typeof SessionService.iconRestartWanted, "boolean", "SessionService loads and says whether its icons want a restart")
        T.eq(SessionService.allowed.indexOf("lock") >= 0, true, "and still knows its actions")

        T.eq([I.wanted(true), I.wanted(false)], ["breeze-dark", "breeze"], "dark panels take the dark theme's icons, light ones the light theme's")

        // Round 20: the shell's own theme, KDE's, and when a restart is due.
        T.eq(I.kdeTheme("[General]\nTheme=x\n[Icons]\nTheme=YAMIS\n[KDE]\n"), "YAMIS", "kdeglobals' [Icons] Theme, not another group's")
        T.eq([I.kdeTheme(""), I.kdeTheme(undefined), I.kdeTheme("[Icons]\nOther=1\n")], ["", "", ""], "no file or no key is no theme")
        T.eq([I.picked("Papirus", "YAMIS", true), I.picked("", "YAMIS", true), I.picked("", "", true), I.picked("", "", false)],
             ["Papirus", "YAMIS", "breeze-dark", "breeze"], "the shell's own first, then KDE's, then by the panels")
        T.eq(I.restartWanted("YAMIS", "", "", "Papirus", true), false, "a change in KDE alone never restarts the shell")
        T.eq(I.restartWanted("YAMIS", "breeze", "", "YAMIS", true), true, "choosing another theme in the shell does")
        T.eq(I.restartWanted("breeze", "breeze", "", "YAMIS", true), false, "not when it is already running (after the restart)")
        T.eq(I.restartWanted("YAMIS", "", "breeze", "YAMIS", true), false, "back to Like KDE with KDE's running: nothing to do")
        T.eq(I.restartWanted("breeze", "", "breeze", "YAMIS", true), true, "back to Like KDE with another one running: restart")
        T.finish("IconThemeTest")
    }
}
