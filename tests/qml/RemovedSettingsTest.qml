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
             { power: { lockBeforeSleep: true, battery: { lidAction: "suspend" }, ac: { profile: "balanced" } },
               lock: { fingerprint: "auto" } },
             "a whole group by its name, a key inside a kept group by its path; the rest as it was")
        T.ok(document.bluetooth !== undefined && document.power.ac.lidAction === "ignore" && document.lock.showStatus === false,
             "the document read is left as it was")
        const kept = { notch: { hoverMode: "click" }, weather: { unit: "celsius" } }
        T.ok(R.migrate(kept) === kept, "nothing to drop: the same object, so nothing is announced")
        T.eq([R.migrate(null), R.migrate("x"), R.migrate(undefined)], [null, "x", undefined], "not a document: handed back")
        T.eq(R.migrate({ toasts: { vpn: true }, notch: { hoverMode: "click" } }), { toasts: { vpn: true }, notch: { hoverMode: "click" } },
             "a key no file holds any more is off the list: an unknown key goes with the next write")
        T.eq(R.migrate({ timer: { sound: true }, calendar: { enabled: true, hiddenCalendars: "" },
                         updates: { checkHours: 24, notify: true } }),
             { calendar: { hiddenCalendars: "" }, updates: { notify: true } },
             "the fixed rows' keys go, the kept ones beside them stay")
        T.finish("RemovedSettingsTest")
    }
}
