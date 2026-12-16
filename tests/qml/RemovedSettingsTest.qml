import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/settings/RemovedLogic.js" as R
import "../../services/LayoutLogic.js" as L

// Settings of features that are gone are dropped as settings.json or a
// profile's state is read (services/settings/RemovedLogic.js).
ShellRoot {
    Component.onCompleted: {
        const document = { login: { blur: true }, toasts: { vpn: true },
                           launcher: { modeOrder: "apps", showPinned: true, fileSearch: true },
                           notch: { swipe: true, hoverMode: "hover" } }
        T.eq(R.migrate(document),
             { launcher: { fileSearch: true }, notch: { hoverMode: "hover" } },
             "a whole group by its name, a key inside a kept group by its path; the rest as it was")
        T.ok(document.login !== undefined && document.launcher.showPinned === true && document.notch.swipe === true,
             "the document read is left as it was")
        const kept = { notch: { hoverMode: "click" }, autostart: { apps: "" } }
        T.ok(R.migrate(kept) === kept, "nothing to drop: the same object, so nothing is announced")
        T.eq([R.migrate(null), R.migrate("x"), R.migrate(undefined)], [null, "x", undefined], "not a document: handed back")
        T.eq(L.migrateSettings({ toasts: { vpn: true }, notch: { hoverMode: "click" } }), { notch: { hoverMode: "click" } },
             "settings.json's read drops them")
        T.eq(R.migrate({ assistant: { url: "x" }, notch: { hoverMode: "click" } }), { assistant: { url: "x" }, notch: { hoverMode: "click" } },
             "a key removed before round 26 is no longer on the list: every file was written without it since")
        // Round 26, stage D: whole groups (login, toasts, network) and single
        // rows go; their neighbours stay.
        T.eq(R.migrate({ login: { blur: true }, toasts: { vpn: true }, network: { portalNotify: false },
                         dock: { magnification: true, previews: true }, input: { accelProfile: "adaptive", repeatRate: 30 },
                         weather: { autoLocate: false, unit: "celsius" }, wallpaper: { order: "random", folder: "a" } }),
             { dock: { previews: true }, input: { repeatRate: 30 }, weather: { unit: "celsius" }, wallpaper: { folder: "a" } },
             "stage D's keys go, the kept ones beside them stay")
        // 16.12.: the Taskbar went, and with it the options only it used -
        // its span, margin and active click, the notch leaving out what it
        // showed - and the launcher's pins, which were the start menu's.
        T.eq(R.migrate({ dock: { span: "full", margin: 0, activeClick: "minimize", iconSize: 40 },
                         notch: { dockDuplicates: "hide", hoverMode: "click" },
                         launcher: { pinned: "firefox,org.kde.dolphin", searchEngine: "duckduckgo" } }),
             { dock: { iconSize: 40 }, notch: { hoverMode: "click" }, launcher: { searchEngine: "duckduckgo" } },
             "the taskbar's keys go, the dock's others stay")
        T.eq(L.sanitizeProfileState({ settings: { dock: { span: "full", iconSize: 40 }, launcher: { pinned: "firefox" } } }).settings,
             { dock: { iconSize: 40 } }, "and from a stored state")
        // A profile's stored state as layout.json is sanitized: written back
        // without them, not carried for good.
        T.eq(L.sanitizeProfileState({ settings: { notch: { overviewStyle: "ring", hoverMode: "click" },
                                                  desktop: { launcherStyle: "grid" } } }).settings,
             { notch: { hoverMode: "click" } }, "a stored state's removed leaves are dropped too")
        T.finish("RemovedSettingsTest")
    }
}
