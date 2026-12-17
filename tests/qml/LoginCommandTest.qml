import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/settings/LoginLogic.js" as L

// A command as Settings shows it (About's health findings): a break allowed
// after each folder of a path, nowhere else, and nothing more than that -
// the copy is the line.
ShellRoot {
    id: root
    readonly property string line: "sudo /home/sample/.local/share/buchhwin-shell-stable/install/system-install.sh --logind-lid"

    Component.onCompleted: {
        T.eq(L.shown("sudo /opt/a/b.sh --logind-lid"), "sudo /opt/\u200Ba/\u200Bb.sh --logind-lid",
             "after each folder, not after the root's slash")
        T.eq(L.shown(root.line).replace(/\u200B/g, ""), root.line, "the line shown is the line copied, apart from the breaks")
        T.eq(L.shown("a // b /"), "a // b /", "no break before another slash or a space")
        T.eq(L.shown(undefined), "", "nothing, nothing")
        metrics.text = L.shown(root.line)
        const breakable = metrics.advanceWidth
        metrics.text = root.line
        T.near(breakable, metrics.advanceWidth, "and the breaks take no room: nothing is drawn for them", 0.5)
        T.finish("LoginCommandTest")
    }
    TextMetrics { id: metrics; font.family: "JetBrains Mono" }
}
