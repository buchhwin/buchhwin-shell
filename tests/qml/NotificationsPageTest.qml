//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../shell/settings/pages"

// Settings > Notifications with Do Not Disturb, muting in fullscreen and the
// popups' duration, over the sandboxed settings: the page loads, says what
// the defaults are, and a row writes its setting. Under the lock screen's
// shell id, so the page's NotificationService runs no server (pitfall 82).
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
            for (const label of ["Mute in fullscreen", "Duration"])
                T.ok(words.indexOf(label) >= 0, "the page has \"" + label + "\"")
            for (const label of ["Play a sound", "Keep notifications across restarts", "Apps", "Ring when a timer runs out"])
                T.ok(words.indexOf(label) < 0, "and no \"" + label + "\"")
            const toggles = walk(loader.item, item => item.toString().indexOf("ShellToggle") >= 0, [])
            T.eq(toggles.map(toggle => toggle.checked), [true], "one switch, muting in fullscreen, on")
            toggles[0].toggled(false)
            T.eq(SettingsService.value("notifications.suppressFullscreen"), false, "and it writes its key")
            const dnd = walk(loader.item, item => item.toString().indexOf("SegmentedControl") >= 0 && item.current === "off", [])
            T.eq(dnd.length ? dnd[0].options.map(option => option.value) : [], ["off", "1h", "manual"], "Do Not Disturb: off, an hour, on")
            T.eq(walk(loader.item, item => item.storedText !== undefined && item.commit !== undefined, []).length, 0,
                 "no text field: Citrix's fullscreen desktop is never muted, without a list to keep")
            T.finish("NotificationsPageTest")
        }
    }
}
