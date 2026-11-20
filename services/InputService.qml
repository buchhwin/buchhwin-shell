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
    readonly property var current: Logic.values(path => SettingsService.value(path))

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
        if (!SettingsService.loaded) return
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
