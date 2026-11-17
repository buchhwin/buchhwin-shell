import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/settings/RemovedLogic.js" as R
import "../../services/LayoutLogic.js" as L

// Settings of features that are gone are dropped as settings.json or a
// profile's state is read (services/settings/RemovedLogic.js).
ShellRoot {
    Component.onCompleted: {
        const document = { assistant: { url: "x" }, recording: { fps: 30 },
                           autostart: { apps: "a", workAtLogin: true, reopen: false },
                           terminal: { fontSize: 11, alacrittyDaemon: false }, notch: { hoverMode: "hover" } }
        T.eq(R.migrate(document),
             { autostart: { apps: "a" }, terminal: { alacrittyDaemon: false }, notch: { hoverMode: "hover" } },
             "a whole group by its name, a key inside a kept group by its path; the rest as it was")
        T.ok(document.assistant !== undefined && document.autostart.workAtLogin === true && document.terminal.fontSize === 11,
             "the document read is left as it was")
        const kept = { notch: { hoverMode: "click" }, autostart: { apps: "" } }
        T.ok(R.migrate(kept) === kept, "nothing to drop: the same object, so nothing is announced")
        T.eq([R.migrate(null), R.migrate("x"), R.migrate(undefined)], [null, "x", undefined], "not a document: handed back")
        T.eq(L.migrateSettings({ recording: { fps: 60 }, notch: { expandOnHover: false } }), { notch: { hoverMode: "click" } },
             "in the chain, before the other migrations")
        T.finish("RemovedSettingsTest")
    }
}
