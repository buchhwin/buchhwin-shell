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
        // Round 23: the rows Settings lost - a whole group (windows, audio)
        // by its name, the rest by its path, the kept keys beside them stay.
        T.eq(R.migrate({ appearance: { appsFollowTheme: true, animationSpeed: 1.5, dateOrder: "monthDay", theme: "dark" },
                         calendar: { eventHint: false, eventColor: "calendar", hiddenCalendars: "a" },
                         power: { battery: { effects: "light", profile: "keep" }, ac: { effects: "keep" } },
                         windows: { minimizeRequests: false }, audio: { micKeyAll: false },
                         dock: { iconSize: 48 }, desktop: { clockIndicators: false, mediaVisualizer: true } }),
             { appearance: { theme: "dark" }, calendar: { hiddenCalendars: "a" }, power: { battery: { profile: "keep" }, ac: {} },
               dock: { iconSize: 48 }, desktop: { clockIndicators: false } },
             "round 23's keys go; the dock's icon size and the clock's one hint switch stay")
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
        // without them, not carried for good (test's notch.osdStyle).
        T.eq(L.sanitizeProfileState({ settings: { notch: { osdStyle: "ring", hoverMode: "click" },
                                                  terminal: { opacity: 0.7 } } }).settings,
             { notch: { hoverMode: "click" } }, "a stored state's removed leaves are dropped too")
        // Round 24: the notch's own height went into the size step. A stored
        // state takes the step nearest to what it drew as layout.json is
        // sanitized, and so does settings.json through the chain.
        const heights = L.sanitize({ profiles: {
            default: { label: "Default", state: { settings: { notch: { bodyHeight: 32, bodyRadius: 11, bodyPadding: 16, size: "default", shape: "pill" } } } },
            tall: { label: "Tall", state: { settings: { notch: { bodyHeight: 38, bodyRadius: 14, bodyPadding: 22, size: "default" } } } },
            round: { label: "Round", state: { settings: { notch: { bodyHeight: 38, bodyRadius: 19, bodyPadding: 18, size: "default" } } } },
            low: { label: "Low", state: { settings: { notch: { bodyHeight: 34, bodyRadius: 14, bodyPadding: 22, size: "small" } } } },
            plain: { label: "Plain", state: { settings: { notch: { size: "xlarge" } } } } } })
        T.eq(["default", "tall", "round", "low", "plain"].map(name => heights.profiles[name].state.settings.notch),
             [{ bodyRadius: 11, bodyPadding: 16, size: "default", shape: "pill" },
              { bodyRadius: 12, bodyPadding: 19, size: "large" },
              { bodyRadius: 16, bodyPadding: 15, size: "large" },
              { bodyRadius: 14, bodyPadding: 21, size: "small" },
              { size: "xlarge" }],
             "every stored profile on its step: 32 default, 38 large, 34 small small, a bare step kept")
        T.eq(L.migrateSettings({ notch: { bodyHeight: 38, size: "default" } }), { notch: { size: "large" } },
             "settings.json the same way")
        T.finish("RemovedSettingsTest")
    }
}
