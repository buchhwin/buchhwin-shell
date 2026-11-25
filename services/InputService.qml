pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "input/InputLogic.js" as Logic

// Keyboard layout, key repeat, pointer speed and touchpad behaviour from
// Settings > Input, applied to Hyprland at startup, on every change and
// after config reloads.
Singleton {
    id: root

    property var layouts: []
    property var variants: ({})
    readonly property var current: Logic.values(path => SettingsService.value(path), systemKeyboard)
    // The system's layout (localectl's, Logic.systemKeyboard), which an empty
    // Settings > Input layout - the default - stands for; "us" when the
    // system names none. Both files are read once, at the start: two small
    // reads, so a fresh install types what its keys say from the first frame.
    readonly property var systemKeyboard: Logic.systemKeyboard(vconsoleText, xorgText)
    readonly property string systemLayoutName: systemKeyboard.layout || "us"
    property string vconsoleText: ""
    property string xorgText: ""
    property int systemReads: 0
    readonly property bool systemRead: systemReads >= 2
    onSystemReadChanged: if (systemRead) applyTimer.restart()

    function variantsFor(layout) {
        loadLayouts()
        return [{ value: "", label: "Default" }].concat(variants[layout] || [])
    }

    // The layout list is read on first use, not at start: evdev.lst is a
    // thousand lines sorted with localeCompare, and only Settings > Input
    // shows it. Settings opening asks for it, so it is there by the time the
    // Input page is; the page asks too (`variantsFor`), for an open that goes
    // straight to it. Switching `preload` on is what reads a FileView that
    // never read (pitfall 34), and it is switched a turn later because the
    // page asks from a binding, which must not write what it has just read.
    function loadLayouts() {
        if (layoutFile.preload) return
        Qt.callLater(() => { layoutFile.preload = true })
    }
    Connections {
        target: PanelService
        function onSettingsOpenChanged() { if (PanelService.settingsOpen) root.loadLayouts() }
    }

    property string applied: ""

    // Any settings change rebuilds `current`; only send Hyprland real changes.
    function apply() {
        if (!SettingsService.loaded || !systemRead) return
        const options = Logic.optionMap(current)
        const key = JSON.stringify(options)
        if (key === applied) return
        applied = key
        HyprCompat.setOptions(options)
    }

    onCurrentChanged: applyTimer.restart()
    Connections {
        target: HyprlandService
        function onConfigReloaded() {
            root.applied = ""
            applyTimer.restart()
        }
    }
    Timer { id: applyTimer; interval: 150; onTriggered: root.apply() }

    FileView {
        path: "/etc/vconsole.conf"
        printErrors: false
        onLoaded: { root.vconsoleText = text(); root.systemReads += 1 }
        onLoadFailed: root.systemReads += 1
    }
    FileView {
        path: "/etc/X11/xorg.conf.d/00-keyboard.conf"
        printErrors: false
        onLoaded: { root.xorgText = text(); root.systemReads += 1 }
        onLoadFailed: root.systemReads += 1
    }

    FileView {
        id: layoutFile
        path: "/usr/share/X11/xkb/rules/evdev.lst"
        preload: false
        printErrors: false
        onLoaded: {
            const parsed = Logic.parseXkbList(text())
            root.layouts = parsed.layouts
            root.variants = parsed.variants
        }
    }
}
