//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T
import "../../shell/settings/pages"

// Settings > Profiles: the real page in a window that is never shown
// (PageActivity never runs its openers), over LayoutService in the runner's
// sandbox. A card per profile under its label, and nothing left of the five
// modes it showed until round 20 - no mode switch, no automatic switching,
// no "Do Not Disturb in this mode" - nor of the desktop widgets it counted
// until round 26. Under the lock
// screen's shell id: NotificationService runs no notification server there
// (pitfall 82).
ShellRoot {
    id: root
    FloatingWindow {
        implicitWidth: 900
        implicitHeight: 1400
        visible: false
        Loader { id: page; width: 860; active: false; sourceComponent: ProfilesPage {} }
    }
    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i], pred, out)
        return out
    }
    function texts(item) {
        return walk(item, child => typeof child.text === "string" && child.text.length > 0, []).map(child => child.text)
    }

    property int waits: 0
    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            const there = LayoutService.loaded && LayoutService.stateSettled && !LayoutService.builtinApplying.length
            if (!there && root.waits < 300) return
            stop()
            T.ok(there, "the layout is in")
            page.active = true
            const shown = root.texts(page.item)
            const labels = root.walk(page.item, item => typeof item.label === "string" && item.label.length > 0, [])
                .map(item => item.label)
            T.ok(LayoutService.profileNames.length >= 1, "there is a profile to show: " + LayoutService.profileNames)
            for (const name of LayoutService.profileNames)
                T.ok(shown.indexOf(LayoutService.profileLabelOf(name)) >= 0,
                     "a card for " + name + ": " + LayoutService.profileLabelOf(name))
            T.ok(!shown.some(text => /\bmodes?\b/i.test(text)),
                 "and nothing on the page speaks of modes: " + shown.filter(text => /\bmodes?\b/i.test(text)))
            T.ok(labels.indexOf("Do Not Disturb in this mode") < 0 && labels.indexOf("Choose the mode automatically") < 0,
                 "no mode's Do Not Disturb and no automatic switching")
            T.ok(!shown.some(text => /\bwidgets?\b/i.test(text)),
                 "nor of desktop widgets (round 26): " + shown.filter(text => /\bwidgets?\b/i.test(text)))
            T.finish("ProfilesPageTest")
        }
    }
}
