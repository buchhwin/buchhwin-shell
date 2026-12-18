import Quickshell
import QtQuick
import qs.theme
import qs.shell.components
import "Harness.js" as T
import "../../shell/settings/pages"
import "../../services/settings/SettingsFieldLogic.js" as F
import "../../services/settings/SwatchLogic.js" as S

// Settings fields and swatches, without a window: when a page is let go and
// which fields hold a draft, and the colour swatches as controls a keyboard
// and a screen reader can use.
ShellRoot {
    id: root
    property int picked: 0

    // The first item under `item` that `pred` takes, or null.
    function find(item, pred) {
        if (pred(item)) return item
        for (const child of item.children) {
            const found = root.find(child, pred)
            if (found) return found
        }
        return null
    }

    Item {
        id: host
        width: 600
        height: 400
        readonly property Item toolTipLayer: layer

        Column {
            width: parent.width
            ColorSwatch {
                id: swatch
                fill: "#4f8ff7"
                label: S.nameOf("#4f8ff7")
                onActivated: root.picked += 1
            }
        }
        ToolTipLayer { id: layer }
    }

    Component.onCompleted: {
        // Which fields hold a draft.
        T.eq(F.holdsDraft({ edited: true, text: "half typed" }), true, "typed and not handed on")
        T.eq(F.holdsDraft({ edited: false, text: "set by the page" }), false, "text the page put there is no draft")
        T.eq(F.holdsDraft({ edited: true, text: "" }), false, "an emptied field holds nothing (Escape, a chosen city, Add)")
        T.eq(F.holdsDraft({ edited: true, text: "   " }), false, "nor do spaces")
        T.eq(F.holdsDraft({ edited: true, text: "vol", scratch: true }), false, "a search or a test line is no draft")
        T.eq(F.holdsDraft({ edited: true, text: "same", storedText: "same" }), false, "what is stored already is no draft")
        T.eq(F.holdsDraft({ edited: true, text: "other", storedText: "same" }), true, "what differs from it is")
        T.eq(F.holdsDraft(null), false, "no field")

        // When the page goes.
        T.eq(F.releaseNow(F.CHECK_MS, false, false), true, "a minute after closing, nothing held")
        T.eq(F.releaseNow(F.CHECK_MS, false, true), false, "a draft keeps it")
        T.eq(F.releaseNow(F.CAP_MS, false, true), true, "but not past the cap")
        T.eq(F.releaseNow(F.CAP_MS * 2, true, false), false, "never while a display change waits for its answer")
        T.ok(F.CAP_MS > F.CHECK_MS, "the cap is later than the first look")

        // Swatches: a stop for Tab, named, and Return chooses.
        T.eq(swatch.activeFocusOnTab, true, "Tab reaches the swatch")
        T.eq([swatch.Accessible.name, swatch.Accessible.role], ["Blue", Accessible.Button], "it has a name and a role")
        swatch.choose()
        T.eq(root.picked, 1, "choosing it is one activation")
        T.eq([S.nameOf("#50E2CB"), S.nameOf("8f97a6"), S.nameOf("#123abc"), S.nameOf("")],
             ["Turquoise", "Gray", "#123ABC", ""], "names, US spelling, and a hex for a colour without one")
        T.ok(Colors.accentChoices.every(color => !/^#/.test(S.nameOf(color))), "every accent choice has a name")

        T.finish("SettingsFieldTest")
    }
}
