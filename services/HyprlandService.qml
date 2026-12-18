pragma Singleton
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import QtQuick
import "hypr/HiddenWindows.js" as Hidden
import "hypr/FullscreenLogic.js" as Fullscreen
import "hypr/PassthroughLogic.js" as Passthrough
import "hypr/WindowToolsLogic.js" as Tools
import "workspaces/WorkspaceLogic.js" as Workspaces
import "overview/OverviewLogic.js" as Overview
import "lock/LockLogic.js" as LockLogic
import "notifications/QuietLogic.js" as Quiet

// Compositor state: focus, fullscreen and workspaces.
Singleton {
    id: root
    // Screen sharing, for the privacy indicator: a portal share's PipeWire node is there
    // (QuietLogic.shareCount). Hyprland's `screencast>>` event also fires for the shell's own
    // previews, so the node list is read instead.
    readonly property bool screencastActive: realSession && Quiet.shareCount(Pipewire.nodes.values) > 0
    // A config reload (file change, `hyprctl reload`) resets every option the
    // shell set at runtime; services re-apply theirs on this signal.
    signal configReloaded()
    // The submap of binds in use, "" for the normal ones (socket2
    // "submap>>NAME"): the keyboard passthrough's, below.
    property string submap: ""
    // An event since the start: it is newer than the start's question (submapProbe).
    property bool submapHeard: false

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") root.configReloaded()
            else if (event.name === "submap") { root.submapHeard = true; root.submap = String(event.data || "") }
        }
    }
    // Asked once at the start: a shell restarted (a deploy) while the keys were with a window
    // would otherwise believe they are not, show no chip and never give them back. Hyprland
    // says "default" for the normal binds.
    Process {
        id: submapProbe
        running: root.realSession
        command: ["hyprctl", "submap"]
        stderr: ErrorLog { label: "HyprlandService.submapProbe" }
        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim()
                if (!root.submapHeard && /^[\w.-]+$/.test(name)) root.submap = name === "default" ? "" : name
            }
        }
    }

    readonly property var activeToplevel: ToplevelManager.activeToplevel
    // Hidden helper windows (HiddenWindows.js) never count as the active window.
    readonly property bool activeHidden: Hidden.isHiddenClass(activeAppId)
    readonly property string activeAppId: activeToplevel ? (activeToplevel.appId || "") : ""
    // The Wayland fullscreen state of the focused window: Hyprland's `hasfullscreen` is also
    // true for a maximized one.
    readonly property bool fullscreenActive: activeToplevel !== null && activeToplevel.fullscreen
    readonly property var focusedWorkspace: Hyprland.focusedWorkspace
    readonly property var workspaces: Hyprland.workspaces.values.filter(workspace => workspace.id > 0)
        .sort((a, b) => a.id - b.id)

    // ---- Workspaces per monitor ---------------------------------------------
    // Hyprland keeps one global set of workspaces; the shell gives every monitor its own
    // 1-N (arithmetic in WorkspaceLogic), since it knows which monitor has the focus.
    // Only enabled outputs count (a lid-shut panel must not take a block), and the place
    // comes from the ShellScreen (logical x/y): a HyprlandMonitor's geometry reads 0 under
    // Hyprland 0.56. Name, x and y only, so a moving window does not change the value.
    readonly property var monitorList: Hyprland.monitors.values
        .map(monitor => Quickshell.screens.find(screen => screen.name === monitor.name))
        // Nor a monitor that mirrors another (Quickshell hears of it late; a block for it
        // would send workspaces nowhere), nor Hyprland's FALLBACK stand-in output.
        .filter(screen => !!screen && screen.name !== "FALLBACK" && DisplayService.mirrorNames.indexOf(screen.name) < 0)
        .map(screen => ({ name: screen.name, x: screen.x, y: screen.y }))
    readonly property string focusedMonitorName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    // The monitors in the order their blocks go, so the dock's menu, the launcher and
    // Alt+Tab name a workspace as its pip does (WorkspaceLogic.title).
    readonly property var blockOrder: Workspaces.monitorOrder(monitorList)
    // { workspace id: the name of the monitor it is on }, asked for once per Alt+Tab.
    function workspaceMonitors() {
        const result = {}
        for (const workspace of Hyprland.workspaces.values)
            if (workspace && workspace.monitor) result[workspace.id] = workspace.monitor.name
        return result
    }

    // Which workspace a given screen is showing - not the globally focused one.
    function activeWorkspaceOn(screenName) {
        const monitor = Hyprland.monitors.values.find(item => item.name === screenName)
        return monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    }

    // Where this screen's block of numbers starts; zero for the first monitor.
    function offsetFor(screenName) {
        return Workspaces.offsetFor(monitorList, screenName)
    }

    // What `Super+N` means: the Nth workspace *of the monitor under the focus*.
    function localToGlobal(localId) {
        return Workspaces.globalId(localId, Workspaces.monitorIndex(monitorList, focusedMonitorName))
    }

    // Which monitor each block belongs to, told to the compositor whenever the monitors
    // change, so a returning monitor takes its own back. Re-sent after a config reload,
    // which resets everything the shell set at runtime.
    property string appliedRules: ""
    // A login's first look is applied once (Workspaces.loginViews), only while the compositor
    // is under a minute and a half old: a later shell restart leaves every screen as it is.
    property bool loginLookDone: false
    readonly property real compositorStarted: Workspaces.signatureTime(Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"))
    function applyWorkspaceRules() {
        if (!HyprCompat.detected) return
        const order = Workspaces.monitorOrder(monitorList)
        if (!order.length) return
        // The rules only when they say something new: this runs on every workspace that
        // comes or goes. A config reload forgets them.
        const ruleKey = order.join(",")
        const rules = []
        if (ruleKey !== appliedRules) {
            for (let index = 0; index < order.length; ++index)
                for (let local = 1; local <= Workspaces.perMonitorBlock; ++local)
                    rules.push(HyprCompat.commands.workspaceRule(Workspaces.globalId(local, index), order[index]))
            appliedRules = ruleKey
        }
        // A rule binds a workspace only when it is created, and the compositor creates one
        // per monitor before the shell is up: those in the wrong place are moved, windows
        // and all.
        const placed = Hyprland.workspaces.values.map(workspace => ({
            id: workspace.id, monitor: workspace.monitor ? workspace.monitor.name : "",
            windows: workspace.toplevels.values.length }))
        const moves = Workspaces.misplaced(order, placed)
        const steps = moves.map(move => HyprCompat.commands.moveWorkspaceToMonitor(move.id, move.monitor))
        // Every screen whose view the moves changed is shown what it should
        // (Workspaces.views), the focus put back afterwards.
        const actives = Hyprland.monitors.values
            .filter(monitor => order.indexOf(monitor.name) >= 0)
            .map(monitor => ({ monitor: monitor.name, id: monitor.activeWorkspace ? monitor.activeWorkspace.id : 0 }))
        // A screen back from mirroring another or from being off goes back to
        // the workspace it showed before (DisplayService.mirrorReturns), once.
        const returns = DisplayService.mirrorReturns
        const views = Workspaces.views(order, placed, actives, moves, returns)
        // The login's first look: on the first pass, and on a pass that moved workspaces
        // while the compositor is still young (the laptop screen turned off a moment after
        // the start) - never on a pass caused by switching, which moves nothing.
        const fresh = compositorStarted > 0 && Date.now() / 1000 - compositorStarted < 90
        if (actives.length && fresh && (!loginLookDone || moves.length)) {
            for (const view of Workspaces.loginViews(order, placed, actives))
                if (!views.some(other => other.monitor === view.monitor)) views.push(view)
        }
        if (actives.length) loginLookDone = true
        const returned = actives.map(active => active.monitor).filter(name => returns[name] !== undefined)
        if (returned.length) DisplayService.mirrorViewsShown(returned)
        for (const view of views) {
            steps.push(HyprCompat.commands.focusMonitor(view.monitor))
            steps.push(HyprCompat.commands.workspace(view.id))
        }
        if (views.length && focusedMonitorName.length) steps.push(HyprCompat.commands.focusMonitor(focusedMonitorName))
        // The rules first and the moves and views after them, in one request: two requests
        // may arrive out of order, and a workspace shown before its rule is in is made on the
        // monitor the old rule names.
        if (rules.length) HyprCompat.configure(HyprCompat.commands.withDispatches(HyprCompat.commands.combine(rules), steps))
        else HyprCompat.dispatchInOrder(steps)
    }
    onMonitorListChanged: ruleTimer.restart()
    // A workspace appearing or going is where strays come from, so the check runs then too.
    // Idempotent: with every block in place it sends nothing.
    Connections {
        target: Hyprland.workspaces
        function onValuesChanged() { ruleTimer.restart() }
    }
    Connections {
        target: root
        function onConfigReloaded() { root.appliedRules = ""; ruleTimer.restart() }
    }
    // The rules wait for the dialect: at login the monitors usually settle before the probe
    // answers, and nothing else would ask again.
    Connections {
        target: HyprCompat
        function onDetectedChanged() {
            if (!HyprCompat.detected) return
            ruleTimer.restart()
            // The passthrough waits for the dialect too: a Citrix session in front at the start
            // is handed the keys now.
            root.passCheck()
        }
        // A guessed dialect put right (HyprCompat.guessed): what was sent in the wrong one
        // went nowhere, so everything is applied again as after a reload.
        function onLuaChanged() { if (HyprCompat.detected) root.configReloaded() }
    }
    // Monitors arrive one at a time; one batch after they stop moving. Not while a saved
    // layout is on its way (a config reload resets the monitors until then, and blocks would
    // move away and back), nor during the Displays page's countdown.
    Timer {
        id: ruleTimer
        interval: 400
        onTriggered: {
            if (DisplayService.layoutPending || DisplayService.confirming) restart()
            else root.applyWorkspaceRules()
        }
    }
    Connections {
        target: DisplayService
        function onConfirmingChanged() { if (!DisplayService.confirming) ruleTimer.restart() }
    }

    function switchLocal(localId) {
        const id = localToGlobal(localId)
        if (id > 0) focusWorkspace(id)
    }

    function moveLocal(localId) {
        const id = localToGlobal(localId)
        if (id > 0) HyprCompat.dispatch(HyprCompat.commands.moveActiveSilent(id))
    }

    // The neighbouring workspace of the monitor under the focus (Super+Page Up/Down, Super
    // and the wheel): the pip beside the lit one, or one new workspace past the last
    // (Workspaces.step). Worked out when the key is pressed.
    function stepTarget(direction) {
        const screen = focusedMonitorName
        const active = activeWorkspaceOn(screen)
        const offset = offsetFor(screen)
        const pips = Workspaces.entries(workspaces.map(workspace => ({
                id: workspace.id,
                name: workspace.name,
                windows: Hidden.visibleCount(workspace.toplevels.values.map(toplevel => ({
                    appId: toplevel.wayland ? toplevel.wayland.appId : "",
                    ipcClass: toplevel.lastIpcObject ? toplevel.lastIpcObject.class : ""
                }))),
                toplevels: workspace.toplevels.values.length,
                kept: keeps(workspace),
                screen: workspace.monitor ? workspace.monitor.name : ""
            })),
            screen, active, offset, focusedWorkspace !== null ? focusedWorkspace.id : -1)
        return Workspaces.step(pips, active, direction, offset)
    }
    function stepWorkspace(direction) {
        const id = stepTarget(direction)
        if (id > 0) focusWorkspace(id)
    }
    // With the window, the view going along. Only with a window in front, or the step would
    // be a plain switch.
    function stepWindow(direction) {
        if (activeToplevel === null || activeHidden) return
        const id = stepTarget(direction)
        if (id > 0) HyprCompat.dispatch(HyprCompat.commands.moveActive(id))
    }

    // True while the workspace shown on this screen has a real fullscreen window - not a
    // maximized one, nor one whose client let its fullscreen go (`hasFullscreen` stays true
    // for both; FullscreenLogic). `hasFullscreen` is asked first: cheap, and right when no.
    function fullscreenOn(screen) {
        const monitor = screen ? Hyprland.monitorFor(screen) : null
        if (monitor === null || monitor.activeWorkspace === null) return false
        if (!monitor.activeWorkspace.hasFullscreen) return false
        return Fullscreen.hasFullscreenWindow(Hyprland.toplevels.values.map(window),
                                              monitor.activeWorkspace.id)
    }

    // One window as the two questions that matter: its workspace and whether it is really
    // fullscreen. The state comes from Wayland, pushed by the client: Hyprland's
    // `lastIpcObject` is empty without an explicit refreshToplevels.
    function window(toplevel) {
        const wayland = toplevel ? toplevel.wayland : null
        const workspace = toplevel ? toplevel.workspace : null
        return {
            workspace: workspace ? workspace.id : null,
            fullscreen: wayland !== null && wayland.fullscreen === true
        }
    }

    // What the compositor says about this screen, for `notch get`: window count, workspace
    // and each window's fullscreen mode. Costs nothing until asked.
    function fullscreenReport(screen) {
        const monitor = screen ? Hyprland.monitorFor(screen) : null
        const workspace = monitor ? monitor.activeWorkspace : null
        const toplevels = Hyprland.toplevels.values
        return {
            workspace: workspace ? workspace.id : null,
            hasFullscreen: workspace ? workspace.hasFullscreen : null,
            toplevels: toplevels.length,
            modes: toplevels.map(toplevel => window(toplevel)),
            covered: fullscreenOn(screen)
        }
    }

    // Whether a workspace stays when empty and not shown: a persistent rule holds it
    // (Hyprland's `ispersistent`, as last read).
    function keeps(workspace) {
        const ipc = workspace ? workspace.lastIpcObject : null
        return !!(ipc && ipc.ispersistent === true)
    }
    function focusWorkspace(id) { HyprCompat.dispatch(HyprCompat.commands.workspace(id)) }

    // ---- a window's toplevel and its capture --------------------------------
    // The toplevel at a Hyprland address (with or without 0x), null for none.
    function toplevelFor(address) {
        const key = Overview.normalizeAddress(address)
        return key.length ? Hyprland.toplevels.values.find(item => Overview.normalizeAddress(item.address) === key) || null : null
    }
    // The Wayland window to capture for a Hyprland window, only while both agree on the
    // title: a card without a picture beats one with somebody else's.
    function captureFor(address) {
        const toplevel = toplevelFor(address)
        const wayland = toplevel ? toplevel.wayland : null
        if (!wayland) return null
        const hypr = String(toplevel.title || "")
        return !hypr.length || String(wayland.title || "") === hypr ? wayland : null
    }

    // ---- Window tools --------------------------------------------------------
    // Each asks `hyprctl -j clients` once when used (Quickshell's toplevels carry floating,
    // pinned and fullscreen only after a refresh) and sends what WindowToolsLogic makes of
    // it. No process and no timer before that.
    readonly property bool realSession: !LockLogic.lockProcess(Quickshell)

    function parseClients(text) {
        try {
            const list = JSON.parse(text)
            return Array.isArray(list) ? list : []
        } catch (error) {
            return []
        }
    }

    // Super+C: the active window floats at a size of its own, centred on its
    // screen, or goes back into the layout (Tools.floatPlan). Without a shell
    // the binding falls back to Hyprland's togglefloating.
    function toggleFloating(address) {
        if (clientsForFloat.running) return
        clientsForFloat.address = String(address || "")
        clientsForFloat.running = true
    }
    function floatFrom(clients, address) {
        const client = Tools.clientAt(clients, address)
        const plan = Tools.floatPlan(client, screensNow())
        if (!plan) return
        const target = String(client.address)
        HyprCompat.dispatchInOrder(plan.steps.map(step => step.kind === "float"
            ? HyprCompat.commands.toggleFloating(target)
            : step.kind === "size" ? HyprCompat.commands.resizeExact(target, step.width, step.height)
            : HyprCompat.commands.moveExact(target, step.x, step.y)))
    }
    Process {
        id: clientsForFloat
        property string address: ""
        command: ["hyprctl", "-j", "clients"]
        stderr: ErrorLog { label: "HyprlandService.clientsForFloat" }
        stdout: StdioCollector { onStreamFinished: root.floatFrom(root.parseClients(text), clientsForFloat.address) }
    }

    // A Citrix session over the desk's screens side by side (`citrix span`): a floating
    // window the size of the external screens together, since Hyprland's fullscreen is one
    // monitor. `spanFinished` says what became of it (the OSD).
    signal spanFinished(string message, bool ok)
    property string spannedAddress: ""
    // Where the window floated before the span (Tools.placeBefore), null when it was tiled.
    property var spannedBefore: null
    function spanCitrix() {
        if (clientsForSpan.running) return
        clientsForSpan.mode = "span"
        clientsForSpan.running = true
    }
    // Back into the layout, when the shell floated it for the span; back to its own size and
    // place when it floated before.
    function unspanCitrix() {
        if (clientsForSpan.running) return
        clientsForSpan.mode = "unspan"
        clientsForSpan.running = true
    }
    function screensNow() {
        return Quickshell.screens.map(screen => ({ name: screen.name, x: screen.x, y: screen.y,
                                                    width: screen.width, height: screen.height }))
    }
    function spanFrom(clients, mode) {
        const client = Tools.citrixWindow(clients)
        if (mode === "unspan") {
            const spanned = spannedAddress.length ? Tools.clientAt(clients, spannedAddress) : null
            if (!spanned) { spannedAddress = ""; spannedBefore = null; spanFinished("No spread Citrix session", false); return }
            const back = Tools.unspanPlan(spanned, spannedBefore)
            const where = String(spanned.address)
            spannedAddress = ""
            spannedBefore = null
            if (!back.steps.length) { spanFinished("No spread Citrix session", false); return }
            HyprCompat.dispatchInOrder(back.steps.map(step => step.kind === "float"
                ? HyprCompat.commands.toggleFloating(where)
                : step.kind === "size" ? HyprCompat.commands.resizeExact(where, step.width, step.height)
                : HyprCompat.commands.moveExact(where, step.x, step.y)))
            spanFinished("Citrix back in the layout", true)
            return
        }
        const target = Tools.spanTarget(screensNow())
        const plan = Tools.spanPlan(client, target)
        if (!plan.steps.length) { spanFinished(plan.reason, false); return }
        const address = String(client.address)
        HyprCompat.dispatchInOrder(plan.steps.map(step => step.kind === "float"
            ? HyprCompat.commands.toggleFloating(address)
            : step.kind === "size" ? HyprCompat.commands.resizeExact(address, step.width, step.height)
            : HyprCompat.commands.moveExact(address, step.x, step.y)))
        if (spannedAddress !== address) spannedBefore = Tools.placeBefore(client)
        spannedAddress = address
        spanFinished(Tools.spanText(target), true)
    }
    Process {
        id: clientsForSpan
        property string mode: "span"
        command: ["hyprctl", "-j", "clients"]
        stderr: ErrorLog { label: "HyprlandService.clientsForSpan" }
        stdout: StdioCollector { onStreamFinished: root.spanFrom(root.parseClients(text), clientsForSpan.mode) }
    }
    // For `citrix get`: flags and counts, never a title.
    function spanReport() {
        const target = Tools.spanTarget(screensNow())
        return { screensInRow: target ? target.names.length : 0, spanned: spannedAddress.length > 0 }
    }

    // ---- Keyboard passthrough ------------------------------------------------
    // Super+Esc puts the keys in the `passthrough` submap, where only its way out is bound.
    // The shell follows Hyprland's word on it (`submap`), shows the chip
    // (shell/shortcuts/PassthroughChip.qml) and gives the keys back when the focus moves to
    // another window. With input.passthroughCitrix on it also hands them to a fullscreen
    // Citrix session in front and takes them back after (PassthroughLogic.decide).
    readonly property bool passthrough: Passthrough.activeIn(submap)
    readonly property bool passthroughAuto: SettingsService.value("input.passthroughCitrix") === true
    // The window the keys went to (its toplevel reads null once it closed), as it was then;
    // whether there was one; whether the shell gave them by itself.
    property var passOwner: null
    property var passOwnerInfo: null
    property bool passHadOwner: false
    property bool passByShell: false
    // The shell's own request on its way, so the change it brings is not taken for a key's.
    property string passAsked: ""
    // The window whose keys were taken back while it still wanted them: not handed over again
    // until the focus has been elsewhere.
    property var passDeclined: null

    function focusInfo(toplevel) {
        return toplevel ? { present: true, same: toplevel === passOwner, appId: toplevel.appId || "",
                            title: toplevel.title || "", fullscreen: toplevel.fullscreen === true }
                        : { present: false, same: false, appId: "", title: "", fullscreen: false }
    }
    onPassthroughChanged: {
        const focused = ToplevelManager.activeToplevel
        if (passthrough) {
            passOwner = focused
            passOwnerInfo = focused ? { appId: focused.appId || "", title: focused.title || "" } : null
            passHadOwner = focused !== null
            passByShell = Passthrough.enteredByItself(passAsked)
        } else {
            // Taken back by the key while the session still wanted them:
            // declined until the focus has been elsewhere.
            if (passAsked !== "leave" && Passthrough.autoWanted(passthroughAuto, focusInfo(focused)))
                passDeclined = focused
            passOwner = null
            passOwnerInfo = null
            passHadOwner = false
            passByShell = false
        }
        passAsked = ""
        passCheck()
    }
    function passCheck() {
        if (!realSession || !HyprCompat.detected) return
        const focused = ToplevelManager.activeToplevel
        if (passDeclined !== null && focused !== passDeclined) passDeclined = null
        const action = Passthrough.decide({
            active: passthrough, owner: passOwnerInfo, ownerGone: passHadOwner && passOwner === null,
            auto: passByShell, focused: focusInfo(focused), enabled: passthroughAuto,
            declined: passDeclined !== null && focused === passDeclined
        })
        if (action === "enter") setPassthrough(true, true)
        else if (action === "leave") setPassthrough(false)
    }
    // IPC's way in and out (and the chip's), the same as the key; `automatic`
    // for the shell's own handover (passCheck), which it also takes back.
    function setPassthrough(on, automatic) {
        if (on === passthrough) return
        passAsked = on ? (automatic === true ? "auto" : "enter") : "leave"
        passAskedExpiry.restart()
        HyprCompat.dispatch(HyprCompat.commands.submap(on ? Passthrough.NAME : "reset"))
    }
    // A request Hyprland never answered (it was in that submap already) must not colour the
    // next change.
    Timer { id: passAskedExpiry; interval: 1000; onTriggered: root.passAsked = "" }
    // Watched only while it can matter: the keys are with a window, or the
    // automatic handover is on. Otherwise a focus change costs nothing here.
    readonly property bool passWatching: realSession && (passthrough || passthroughAuto)
    Connections {
        target: ToplevelManager
        enabled: root.passWatching
        function onActiveToplevelChanged() { root.passCheck() }
    }
    Connections {
        target: ToplevelManager.activeToplevel
        enabled: root.passWatching
        ignoreUnknownSignals: true
        function onFullscreenChanged() { root.passCheck() }
        function onTitleChanged() { root.passCheck() }
    }
    onPassthroughAutoChanged: passCheck()
}
