import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/LayoutLogic.js" as L

// A layout.json written while there were profiles (the live file's shape:
// the tiles and cards only in the profile in use) read by the real
// LayoutService: the profile in use's tiles and cards come to the top level,
// the file is kept once as layout.v5.backup.json, and the layout is written
// back without profiles. No first start: the settings are left alone.
ShellRoot {
    id: root
    property int waits: 0
    property string original: ""

    FileView {
        id: fixture
        path: Qt.resolvedUrl("../fixtures/layout-v5-profiles.json").toString().replace("file://", "")
        blockLoading: true
    }
    FileView { id: written; path: Paths.configDir + "/layout.json"; blockLoading: true; printErrors: false }
    FileView { id: backup; path: Paths.configDir + "/layout.v5.backup.json"; blockLoading: true; printErrors: false }

    // In place before LayoutService is first touched, so its first read
    // meets the old file.
    Process {
        id: seed
        running: true
        command: ["sh", "-c", "mkdir -p -- \"$1\" && cat -- \"$2\" > \"$1/layout.json\"", "sh", Paths.configDir, fixture.path]
        onExited: code => {
            T.eq(code, 0, "the old layout.json is in place")
            root.original = fixture.text()
            settled.start()
        }
    }

    Timer {
        id: settled
        interval: 50
        repeat: true
        onTriggered: {
            root.waits += 1
            written.reload()
            backup.reload()
            let file = null
            try { file = JSON.parse(written.text()) } catch (error) { file = null }
            const there = LayoutService.loaded && file !== null && file.profiles === undefined && backup.text().length > 0
            if (!there && root.waits < 120) return
            stop()
            const live = JSON.parse(root.original)
            T.ok(LayoutService.loaded && !LayoutService.readOnly, "read, and writable")
            T.eq([L.quickTypes(LayoutService.quick), L.dashboardTypes(LayoutService.dashboard)],
                 [["wifi", "vpn", "dnd", "battery", "audio"], ["calendar", "weather"]],
                 "the control center and the dashboard of the profile in use")
            T.eq(LayoutService.dockLayout.pins, live.dock.pins, "the dock's pins as they were")
            T.eq([LayoutService.notchLayout, LayoutService.lockLayout], [L.sanitizeNotch(live.notch), L.sanitizeLock(live.lock)],
                 "the notch and the lock screen as they were")
            T.ok(file !== null, "layout.json written back")
            if (file !== null) {
                T.eq(Object.keys(file).sort(), ["configVersion", "dashboard", "dock", "lock", "notch", "quick"],
                     "without profiles, the profile in use or the markers")
                T.eq(file.quick, L.sanitizeQuick(live.profiles["default"].quick), "with the tiles at the top")
            }
            T.eq(backup.text(), root.original, "the old file kept once, as it was")
            T.eq([LayoutService.freshLayout, SettingsService.value("dock.enabled")], [false, false],
                 "no first start: the settings are left alone")
            T.finish("LayoutFoldTest")
        }
    }
}
