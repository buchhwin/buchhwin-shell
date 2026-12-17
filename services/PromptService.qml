pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "prompt/PromptLogic.js" as Logic

// The Starship prompt's symbols in the accent: a copy of the user's starship.toml in the
// config directory with the accent in [os] and [directory] (PromptLogic.derive), which
// hypr/hyprland.lua points STARSHIP_CONFIG at while it exists. The user's file is only read.
// Written at the start, when the accent changes (after a second's calm: a slideshow moves it)
// and when the user's file does (inotify); never when it would say the same. No readable user
// file: no copy, so Starship falls back to its own at the next session start. Starship reads
// its config at every prompt, so open terminals follow.
Singleton {
    id: root

    readonly property string path: Paths.configDir + "/starship.toml"
    readonly property string source: Logic.sourcePath(Quickshell.env("BUCHHWIN_STARSHIP_SOURCE"),
                                                      Quickshell.env("STARSHIP_CONFIG"), path, Paths.home)
    // The chosen colour (or the wallpaper's), not the ink swatch's white or black: that
    // follows the panel's theme, and the terminal is not a panel.
    readonly property string accent: SettingsService.accent
    // "" until read, then "read" or "missing" - each file once before the first write, so a
    // start does not write over a copy that is still right.
    property string sourceState: ""
    property string copyState: ""

    onAccentChanged: writeDelay.restart()

    function update() {
        if (!SettingsService.loaded || !sourceState.length || !copyState.length) return
        if (sourceState !== "read") {
            if (copyState === "read") {
                copyState = "missing"
                remove.running = true
            }
            return
        }
        const text = Logic.derive(sourceFile.text(), accent,
                                  "Written by buchhwin-shell from " + source + ", with the accent in [os] and [directory]. Edit that file, not this one.")
        if (text === null || (copyState === "read" && copyFile.text() === text)) return
        copyFile.setText(text)
        copyState = "read"
    }

    Timer { id: writeDelay; interval: 1000; onTriggered: root.update() }
    Connections {
        target: SettingsService
        function onLoadedChanged() { if (SettingsService.loaded) writeDelay.restart() }
    }

    // FileView resolves a relative link against its own working directory, and a stow link is
    // relative: the real path is asked for once at the start. Watched there, an in-place
    // write, an atomic replace and a file removed and made again all reach the copy.
    property string sourceFound: ""
    Process {
        stderr: ErrorLog { label: "PromptService.resolve" }
        running: true
        command: ["readlink", "-f", "--", root.source]
        stdout: StdioCollector { onStreamFinished: root.sourceFound = text.trim() || root.source }
        onExited: code => { if (code !== 0) root.sourceFound = root.source }
    }
    FileView {
        id: sourceFile
        path: root.sourceFound
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { root.sourceState = "read"; writeDelay.restart() }
        onLoadFailed: { root.sourceState = "missing"; writeDelay.restart() }
    }

    FileView {
        id: copyFile
        path: root.path
        atomicWrites: true
        printErrors: false
        onLoaded: { root.copyState = "read"; writeDelay.restart() }
        onLoadFailed: { root.copyState = "missing"; writeDelay.restart() }
    }

    Process {
        id: remove
        stderr: ErrorLog { label: "PromptService.remove" }
        command: ["rm", "-f", "--", root.path]
    }
}
