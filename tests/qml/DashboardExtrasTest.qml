import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/dashboard/NotesLogic.js" as N
import "../../services/dashboard/DashboardLogic.js" as D

// The dashboard's notes card: its place in the catalogue and the notes
// file's text.
ShellRoot {
    Component.onCompleted: {
        // ---- the catalogue ------------------------------------------------------
        T.eq(D.isKnown("notes"), true, "the notes card is in the catalogue")
        T.eq(D.label("notes"), "Notes", "with its name")
        T.eq(D.minSize("notes"), { w: 1, h: 2 }, "two rows at least: a heading and something under it")

        // ---- notes --------------------------------------------------------------------
        T.eq([N.fromFile("a\nb\n"), N.fromFile("a"), N.fromFile(undefined)], ["a\nb", "a", ""], "the file's last newline is not shown")
        T.eq([N.toFile("a\nb"), N.toFile("")], ["a\nb\n", ""], "and goes back on; an empty note is an empty file")
        T.eq(N.toFile(N.fromFile("note\n")), "note\n", "read and saved again, the same file")
        T.eq([N.needsSave("x", "", true), N.needsSave("x", "x\n", true), N.needsSave("", "", false), N.needsSave("x", "", false)],
             [true, false, false, false], "only typing since the last read or write is saved, and never before the first read")
        T.eq([N.takesRead("x", "x\n", true), N.takesRead("typed", "x\n", true)], [true, false],
             "a read does not overwrite unsaved typing")
        T.finish("DashboardExtrasTest")
    }
}
