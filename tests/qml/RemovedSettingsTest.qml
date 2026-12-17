import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/settings/RemovedLogic.js" as R

// Settings of features that are gone are dropped as settings.json is read
// (services/settings/RemovedLogic.js).
ShellRoot {
    Component.onCompleted: {
        const document = { login: { blur: true }, toasts: { vpn: true },
                           launcher: { modeOrder: "apps", showPinned: true, fileSearch: true },
                           notch: { swipe: true, reserve: true } }
        T.eq(R.migrate(document),
             { launcher: { fileSearch: true }, notch: { reserve: true } },
             "a whole group by its name, a key inside a kept group by its path; the rest as it was")
        T.ok(document.login !== undefined && document.launcher.showPinned === true && document.notch.swipe === true,
             "the document read is left as it was")
        const kept = { notch: { panelOrigin: "notch" }, weather: { unit: "celsius" } }
        T.ok(R.migrate(kept) === kept, "nothing to drop: the same object, so nothing is announced")
        T.eq([R.migrate(null), R.migrate("x"), R.migrate(undefined)], [null, "x", undefined], "not a document: handed back")
        T.eq(R.migrate({ assistant: { url: "x" }, notch: { panelOrigin: "notch" } }), { assistant: { url: "x" }, notch: { panelOrigin: "notch" } },
             "a key removed before round 26 is no longer on the list: every file was written without it since")
        // Round 26, stage D: whole groups (login, toasts, network) and single
        // rows go; their neighbours stay.
        T.eq(R.migrate({ login: { blur: true }, toasts: { vpn: true }, network: { portalNotify: false },
                         dock: { magnification: true, visibility: "hidden" }, input: { accelProfile: "adaptive", repeatRate: 30 },
                         weather: { autoLocate: false, unit: "celsius" }, wallpaper: { order: "random", folder: "a" } }),
             { dock: { visibility: "hidden" }, input: { repeatRate: 30 }, weather: { unit: "celsius" }, wallpaper: { folder: "a" } },
             "stage D's keys go, the kept ones beside them stay")
        // 16.12.: the Taskbar went, and with it the options only it used -
        // its span, margin and active click, the notch leaving out what it
        // showed - and the launcher's pins, which were the start menu's.
        T.eq(R.migrate({ dock: { span: "full", margin: 0, activeClick: "minimize", enabled: true },
                         notch: { dockDuplicates: "hide", panelOrigin: "notch" },
                         launcher: { pinned: "firefox,org.kde.dolphin", searchEngine: "duckduckgo" } }),
             { dock: { enabled: true }, notch: { panelOrigin: "notch" }, launcher: { searchEngine: "duckduckgo" } },
             "the taskbar's keys go, the dock's others stay")
        // Then the welcome tour, the world clock, VS Code's folders, the
        // autostart list and the drives.
        T.eq(R.migrate({ onboarding: { completed: true }, desktop: { worldClocks: "", osd: true },
                         launcher: { codeFolders: true, windows: true }, autostart: { apps: "" },
                         drives: { notify: true, lowSpace: true } }),
             { desktop: { osd: true }, launcher: { windows: true } },
             "their keys go, the kept ones beside them stay")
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
