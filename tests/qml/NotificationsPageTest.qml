//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../shell/settings/pages"

// Settings > Notifications with the automatic muting's chips (fullscreen, a
// game, sharing the screen), the fullscreen exceptions, sounds and the
// history kept across restarts, over the sandboxed settings: the page loads, says
// what the defaults are, and a row writes its setting. Under the lock
// screen's shell id, so the page's NotificationService runs no server and
// watches no share (pitfall 82).
ShellRoot {
    id: root
    property int waits: 0

    FloatingWindow {
        implicitWidth: 900
        implicitHeight: 700
        visible: true
        Loader { id: loader; width: 860; active: false; sourceComponent: NotificationsPage {} }
    }

    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i], pred, out)
        return out
    }
    function texts() {
        return walk(loader.item, item => typeof item.text === "string" && item.text.length > 0
                    && item.toString().indexOf("ShellText") >= 0, []).map(item => item.text)
    }

    Timer {
        id: wait
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            if (!SettingsService.loaded && root.waits < 100) return
            stop()
            loader.active = true
            check.start()
        }
    }

    Timer {
        id: check
        interval: 200
        onTriggered: {
            T.ok(loader.item !== null, "the page loads")
            const words = texts()
            for (const label of ["Mute automatically", "Not muted in fullscreen", "Play a sound",
                                 "Keep notifications across restarts"])
                T.ok(words.indexOf(label) >= 0, "the page has \"" + label + "\"")
            T.eq([SettingsService.value("notifications.suppressSharing"), SettingsService.value("notifications.fullscreenExceptions"),
                  SettingsService.value("notifications.sounds"), SettingsService.value("notifications.keepHistory")],
                 [true, "Wfica", false, false], "the fixes on, sounds and the kept history off")
            // One row of chips for the three mutings (round 23), each its own key.
            const chips = walk(loader.item, item => item.toString().indexOf("ChipButton") >= 0
                               && ["Fullscreen", "Games", "Screen sharing"].indexOf(item.title) >= 0, [])
            T.eq(chips.map(chip => chip.title + ":" + chip.active), ["Fullscreen:true", "Games:true", "Screen sharing:true"],
                 "the three mutings as chips, all on")
            chips[1].clicked()
            T.eq([SettingsService.value("notifications.suppressFullscreen"), SettingsService.value("notifications.suppressGames"),
                  SettingsService.value("notifications.suppressSharing")], [true, false, true], "a chip turns its own key off")
            const fields = walk(loader.item, item => item.storedText !== undefined && item.commit !== undefined, [])
            T.eq(fields.length, 1, "one text field: the fullscreen exceptions")
            fields[0].commit(" Wfica ,  mpv")
            T.eq(SettingsService.value("notifications.fullscreenExceptions"), "Wfica, mpv", "written tidied")
            T.eq(SettingsService.set("notifications.keepHistory", true), true, "the kept history is a setting")
            T.eq(SettingsService.set("notifications.sounds", true), true, "and the sounds")
            T.finish("NotificationsPageTest")
        }
    }
}
