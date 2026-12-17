import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/settings/RemovedLogic.js" as R

// Settings of features that are gone are dropped as settings.json is read
// (services/settings/RemovedLogic.js).
ShellRoot {
    Component.onCompleted: {
        const document = { bluetooth: { batteryWarning: true },
                           power: { lockBeforeSleep: true, battery: { lidAction: "suspend" }, ac: { profile: "balanced", lidAction: "ignore" } },
                           lock: { showStatus: false, fingerprint: "auto" } }
        T.eq(R.migrate(document),
             { power: { lockBeforeSleep: true, battery: { lidAction: "suspend" }, ac: { profile: "balanced", lidAction: "ignore" } },
               lock: { fingerprint: "auto" } },
             "a whole group by its name, a key inside a kept group by its path; the rest as it was")
        T.ok(document.bluetooth !== undefined && document.lock.showStatus === false,
             "the document read is left as it was")
        const kept = { notch: { panelOrigin: "notch" }, weather: { unit: "celsius" } }
        T.ok(R.migrate(kept) === kept, "nothing to drop: the same object, so nothing is announced")
        T.eq([R.migrate(null), R.migrate("x"), R.migrate(undefined)], [null, "x", undefined], "not a document: handed back")
        T.eq(R.migrate({ toasts: { vpn: true }, notch: { panelOrigin: "notch" } }), { toasts: { vpn: true }, notch: { panelOrigin: "notch" } },
             "a key no file holds any more is off the list: an unknown key goes with the next write")
        T.eq(R.migrate({ timer: { sound: true }, calendar: { enabled: true, hiddenCalendars: "" },
                         updates: { checkHours: 24, notify: true } }),
             { calendar: { hiddenCalendars: "" }, updates: { notify: true } },
             "the fixed rows' keys go, the kept ones beside them stay")
        // The dock's fixed options go, its switch and visibility stay.
        T.eq(R.migrate({ dock: { enabled: true, visibility: "hidden", opacity: 0.6, position: "bottom", shape: "floating",
                                 iconSize: 48, screens: "", showRunning: true, runningOn: "all", previews: true } }),
             { dock: { enabled: true, visibility: "hidden" } }, "the dock keeps its switch and its visibility")
        // The notch's fixed options go; reserve, where panels open, its
        // places and its bands stay.
        T.eq(R.migrate({ notch: { reserve: true, panelOrigin: "notch", places: "", bars: "", size: "default", shape: "notch",
                                  bodyRadius: 11, bodyPadding: 16, hoverMode: "click", openDelay: 150, closeDelay: 400,
                                  middleAction: "none", rightAction: "none", accentGlyphs: "all", visibility: "always",
                                  fullscreen: "hide", screens: "", hiddenPages: "" } }),
             { notch: { reserve: true, panelOrigin: "notch", places: "", bars: "" } }, "the notch keeps what can still be set")
        T.eq(R.migrate({ workspaces: { mode: "open", style: "bars", count: 5, perMonitor: true, keepEmpty: false }, notch: { reserve: true } }),
             { notch: { reserve: true } }, "the workspaces' group goes whole")
        T.finish("RemovedSettingsTest")
    }
}
