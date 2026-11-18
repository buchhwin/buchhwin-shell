pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.theme
import "session/IconThemeLogic.js" as IconTheme

// Session and power actions through scripts/session-action.sh.
Singleton {
    id: root
    readonly property var allowed: ["lock", "suspend", "logout", "reboot", "poweroff"]

    function run(actionId) {
        if (allowed.indexOf(actionId) < 0) return false
        // The clipboard history goes first when the user asked for that
        // (clipboard.forgetAtLogout); the wipe is detached and takes
        // milliseconds.
        const ending = ["logout", "reboot", "poweroff"].indexOf(actionId) >= 0
        if (ending) ClipboardService.sessionEnding()
        Quickshell.execDetached([Paths.script("session-action.sh"), actionId])
        return true
    }

    // The icon theme the shell started with no longer fits its panels: the
    // panels chose it at the start (scripts/start-shell.sh) and have changed
    // brightness since, and Qt cannot change it in a running process
    // (session/IconThemeLogic.js). Settings offers the restart that fixes it.
    readonly property bool iconThemeStale: IconTheme.stale(Quickshell.env("QS_ICON_THEME"),
        Quickshell.env("BUCHHWIN_ICON_THEME_AUTO"), Colors.surfaceDark)

    // The icon themes (round 20): the shell has its own (appearance.iconTheme)
    // and KDE has its own ([Icons] Theme in kdeglobals, watched - inotify, no
    // poll - so Settings shows KDE's as it is). Either can take the other's;
    // nothing follows by itself. Qt reads the theme once, so a change of the
    // shell's restarts it as soon as no panel is open (about a second; a
    // picker or popup is never cut off), once per process at most.
    readonly property string runningIconTheme: Quickshell.env("QS_ICON_THEME") || ""
    readonly property string iconThemeSetting: SettingsService.value("appearance.iconTheme") || ""
    property string iconThemeSettingAtStart: ""
    property bool settingRead: false
    property string kdeIconTheme: ""
    property bool iconRestarting: false
    readonly property bool iconRestartWanted: settingRead && IconTheme.restartWanted(runningIconTheme,
        iconThemeSetting, iconThemeSettingAtStart, kdeIconTheme, Colors.surfaceDark)
    onIconRestartWantedChanged: Qt.callLater(restartForIcons)
    // The setting as the shell started with it, once the file is read.
    function noteStart() {
        if (settingRead || !SettingsService.loaded) return
        iconThemeSettingAtStart = iconThemeSetting
        settingRead = true
    }
    Component.onCompleted: noteStart()
    Connections {
        target: SettingsService
        function onLoadedChanged() { root.noteStart() }
    }
    function restartForIcons() {
        // Settings, where the icons are chosen, is a window and not the
        // active panel (round 20): it would be closed under the user's hand.
        if (!iconRestartWanted || iconRestarting || PanelService.active !== "" || PanelService.settingsOpen) return
        iconRestarting = true
        restartShell()
    }
    Connections {
        target: PanelService
        function onActiveChanged() { if (PanelService.active === "") Qt.callLater(root.restartForIcons) }
        function onSettingsOpenChanged() { if (!PanelService.settingsOpen) Qt.callLater(root.restartForIcons) }
    }
    // KDE takes the shell's theme, as its own icon settings would set it.
    function setKdeIconTheme(name) {
        if (!String(name).length) return
        Quickshell.execDetached(["sh", "-c", "if [ -x /usr/lib/plasma-changeicons ]; then exec /usr/lib/plasma-changeicons \"$1\"; "
            + "else exec kwriteconfig6 --file kdeglobals --group Icons --key Theme \"$1\"; fi", "sh", String(name)])
    }
    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/kdeglobals"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.kdeIconTheme = IconTheme.kdeTheme(text())
        // No file is no theme of the user's own, the same as a file without the key.
        onLoadFailed: root.kdeIconTheme = ""
    }

    // What Super+Ctrl+R does: reload-shell.sh ends this shell and starts it
    // again through start-shell.sh, which picks the icon theme anew. Detached,
    // so it outlives the shell it ends.
    function restartShell() {
        Quickshell.execDetached([Paths.script("reload-shell.sh")])
    }
}
