pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "installed/InstalledLogic.js" as Logic

// Settings > Installed: every program with a launcher entry and where it
// came from, through scripts/installed-apps.py (one pacman, one Flatpak
// question for the whole list, kept in a cache the helper keeps fresh
// itself). Read only when the page opens (refresh()): nothing here runs at
// login, and nothing polls. Uninstalling a package or a Flatpak runs in a
// terminal window (TerminalJob, as the Updates page's upgrade does) - it
// asks for the administrator password there, so Settings closes first - and
// a web app's entry is deleted by the helper. Both only in the real session.
Singleton {
    id: root

    readonly property bool realSession: AppearanceService.realSession
    readonly property bool actionsAllowed: realSession
    // pacman, dnf, zypper or "" (DistroService): what a package goes with.
    readonly property string tool: DistroService.packageTool

    property var apps: []
    property var tools: ({})
    readonly property var appsById: Logic.byId(apps)
    function app(id) { return appsById[id] || null }
    // The helper has answered once.
    property bool known: false
    property bool loading: false
    property string message: ""
    property bool messageError: false
    // The id whose uninstall runs, while it does.
    property string removing: ""
    readonly property bool busy: job.busy || webProc.running

    function say(text, error) {
        message = text
        messageError = error === true
    }

    // A request while the list is read is kept for one more read after it,
    // as DefaultAppsService does: the one after an uninstall would
    // otherwise be dropped behind the page's own.
    property bool refreshQueued: false
    property bool refreshForce: false
    function refresh(force) {
        if (listProc.running) {
            refreshQueued = true
            refreshForce = refreshForce || force === true
            return
        }
        loading = true
        listProc.command = ["python3", Paths.script("installed-apps.py"), "--json", "--console"]
            .concat(force === true ? ["--refresh"] : [])
        listProc.running = true
    }

    function remove(id) {
        const target = app(id)
        if (!target || busy) return
        if (!actionsAllowed) {
            say("Uninstalling only runs in the buchhwin-shell session", true)
            return
        }
        say("", false)
        if (target.web) {
            removing = id
            webProc.command = ["python3", Paths.script("installed-apps.py"), "--remove-web", id]
            webProc.running = true
            return
        }
        const command = Logic.removeCommand(Paths.script("launch-terminal.sh"), tool, target)
        if (!command) {
            say(Logic.removeTip(target, tool), true)
            return
        }
        removing = id
        job.start(command)
        say("Uninstalling " + target.name + " in a terminal window …", false)
        PanelService.close("settings")
    }

    TerminalJob {
        id: job
        unit: Logic.UNIT
        label: "InstalledService." + Logic.UNIT
        onEnded: {
            root.removing = ""
            root.say("", false)
            root.refresh(true)
        }
        onFailed: code => {
            root.removing = ""
            root.say(job.failureText(code), true)
        }
    }
    // A terminal started by the shell before a restart is still the page's.
    Component.onCompleted: if (realSession) job.watch()

    Process {
        id: listProc
        stderr: ErrorLog { label: "InstalledService.list" }
        stdout: StdioCollector {
            onStreamFinished: {
                const result = Logic.parseListing(text)
                root.loading = false
                root.known = true
                if (result.error.length) root.say(result.error, true)
                else if (root.messageError) root.say("", false)
                if (!result.error.length || result.apps.length) {
                    root.apps = result.apps
                    root.tools = result.tools
                }
            }
        }
        onExited: {
            root.loading = false
            if (!root.refreshQueued) return
            const force = root.refreshForce
            root.refreshQueued = false
            root.refreshForce = false
            Qt.callLater(() => root.refresh(force))
        }
    }

    Process {
        id: webProc
        stderr: ErrorLog { label: "InstalledService.removeWeb" }
        stdout: StdioCollector {
            onStreamFinished: {
                let answer = null
                try { answer = JSON.parse(text) } catch (error) { answer = null }
                if (!answer || answer.error) root.say(answer && answer.error ? String(answer.error) : "The web app's entry could not be removed", true)
            }
        }
        onExited: {
            root.removing = ""
            root.refresh(true)
        }
    }
}
