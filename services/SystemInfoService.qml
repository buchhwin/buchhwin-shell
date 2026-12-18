pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// What Settings > About shows: the system and the versions it runs on. Read once, the first
// time the page asks, and kept: none of it changes while the shell runs, and a reading is
// some fifteen processes, hyprctl and quickshell among them.
Singleton {
    id: root

    // key -> text: os, kernel, hyprland, quickshell. Empty until the reading has come back.
    property var info: ({})
    property bool asked: false
    // How many times it was read (once per session; the test counts).
    property int reads: 0

    function load() {
        if (asked) return
        asked = true
        reader.running = true
    }

    // The reading's `key=value` lines.
    function parse(text) {
        const result = {}
        for (const line of String(text || "").split("\n")) {
            const index = line.indexOf("=")
            if (index > 0) result[line.slice(0, index)] = line.slice(index + 1)
        }
        return result
    }

    Process {
        id: reader
        command: ["sh", "-c", [
            ". /etc/os-release 2>/dev/null; echo \"os=$PRETTY_NAME\"",
            "echo \"kernel=$(uname -r)\"",
            // The Hyprland that runs, over its socket (`version`, older ones only a `tag`
            // with a v): after an upgrade without a new login the binary on disk is newer,
            // and the pointer plugin is built for the running one. The binary's own answer
            // (a second Hyprland started) only when hyprctl cannot reach it.
            "j=$(hyprctl version -j 2>/dev/null)",
            "h=$(printf '%s\\n' \"$j\" | sed -n -e 's/^ *\"version\": *\"\\([^\"]*\\)\".*/\\1/p' -e 's/^ *\"tag\": *\"v\\{0,1\\}\\([^\"-]*\\).*/\\1/p' | head -n1)",
            "[ -n \"$h\" ] || h=$(Hyprland --version 2>/dev/null | head -n1 | cut -d' ' -f2)",
            "echo \"hyprland=$h\"",
            // "quickshell 0.2.1, revision …" (Fedora) and "Quickshell 0.3.2 (revision ,
            // distributed by Arch Linux)": the number alone.
            "echo \"quickshell=$(quickshell --version 2>/dev/null | head -n1 | sed -E 's/^[Qq]uickshell //; s/ \\(.*//; s/,.*//')\""
        ].join("; ")]
        onStarted: root.reads += 1
        stdout: StdioCollector {
            onStreamFinished: root.info = root.parse(text)
        }
    }
}
