import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/display/DisplayLogic.js" as D

// What AppearanceService sends Hyprland and when: a gap is an options request alone, an animation
// setting brings the animation script too; with Sharp X11 the cursor waits for the monitors; and the
// X11 pointer plugin is never loaded from a test shell. HyprCompat is kept asking, so every command
// waits in its queue, where it is read.
ShellRoot {
    id: root
    property int step: 0
    property int mark: 0
    function sentSince(from) {
        return HyprCompat.queue.slice(from).map(item => item.kind === "batch"
            ? item.command.map(entry => entry.legacy).join(" ; ") : item.command.legacy).join("\n")
    }

    property int waits: 0
    Component.onCompleted: {
        HyprCompat.probes = -100000
        // Made now, so it has read its file by the first step.
        T.ok(SettingsService.gapsIn >= 0 && AppearanceService.lockProcess === false, "the services are made")
    }

    Timer {
        id: tick
        interval: 400
        running: true
        onTriggered: {
            root.step += 1
            if (root.step === 1 && !SettingsService.loaded && root.waits < 10) {
                root.waits += 1
                root.step = 0
                restart()
            } else if (root.step === 1) {
                T.ok(SettingsService.loaded, "the settings are read")
                // ---- the plugin's guard -------------------------------------------------------
                T.ok(SettingsService.set("display.xwaylandSharp", true), "Sharp X11 on")
                T.ok(!AppearanceService.realSession, "a test shell is no real session")
                T.ok(!AppearanceService.pluginLoadWanted, "so the X11 pointer plugin is not loaded from it")

                // ---- the cursor waits for the monitors --------------------------------------
                DisplayService.monitors = []
                AppearanceService.applyCursor()
                T.ok(AppearanceService.x11Waiting, "with Sharp X11 the cursor waits until the monitors are known")
                DisplayService.monitors = D.parseMonitors(JSON.stringify([{ name: "DP-1", width: 3840, height: 2160, refreshRate: 60,
                                                                           x: 0, y: 0, scale: 1.5, transform: 0 }]))
                restart()
            } else if (root.step === 2) {
                T.ok(!AppearanceService.x11Waiting, "and goes once they are")
                SettingsService.set("display.xwaylandSharp", false)

                // ---- one setting, its half --------------------------------------------------
                root.mark = HyprCompat.queue.length
                SettingsService.set("appearance.gapsIn", SettingsService.gapsIn === 4 ? 5 : 4)
                restart()
            } else if (root.step === 3) {
                const sent = root.sentSince(root.mark)
                T.ok(sent.indexOf("general:gaps_in") >= 0, "a gap sends the options")
                T.ok(sent.indexOf("keyword animation ") < 0 && sent.indexOf("animations:enabled") < 0,
                     "and not the animation script: " + sent.slice(0, 200))
                root.mark = HyprCompat.queue.length
                SettingsService.set("appearance.windowAnimation", SettingsService.windowAnimation === "slide" ? "gnomed" : "slide")
                restart()
            } else {
                const sent = root.sentSince(root.mark)
                T.ok(sent.indexOf("animations:enabled") >= 0 && sent.indexOf("keyword animation windows,") >= 0,
                     "a window style sends the animation script: " + sent.slice(0, 200))
                T.ok(!AppearanceService.animationsDue, "once")
                T.finish("AppearanceServiceTest")
            }
        }
    }
}
