pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import "display/DisplayLogic.js" as Logic
import "display/MonitorLayoutLogic.js" as Layout
import "lock/LockLogic.js" as LockLogic

// Monitor configuration: edit a draft, apply it as Hyprland monitor rules (HyprCompat), then
// keep it within 15 seconds or it reverts. Kept layouts are stored in monitors.json and
// applied at start and when a monitor is connected. Hyprland's config files are never touched.
Singleton {
    id: root

    property var monitors: []          // live state
    property var draft: []             // edited copy
    property var previous: []          // state before the last apply
    property var saved: null
    property bool savedLoaded: false
    property bool startupApplied: false
    property int countdown: 0
    readonly property int confirmSeconds: 15
    readonly property bool confirming: countdown > 0
    readonly property bool dirty: draft.length > 0 && Logic.changed(monitors, draft)
    // A draft with changes a refresh could not keep (a monitor came or went): Settings says
    // they were discarded, until the next change.
    property bool draftDropped: false
    onDirtyChanged: if (dirty) draftDropped = false
    // No apply while anything overlaps (Hyprland only warns, and input lands on the wrong
    // screen); the page's moves never overlap, so this catches hand-edited layouts. At least
    // one screen with a place of its own, and every mirror's source there, on and not a
    // mirror itself (Hyprland refuses a mirror of a mirror).
    readonly property bool valid: Logic.shownCount(draft) > 0 && !Logic.overlapping(draft) && Logic.settleMirrors(draft) === draft
    readonly property bool overlapping: Logic.overlapping(draft)
    readonly property var transforms: Logic.TRANSFORMS
    readonly property var vrrModes: Logic.VRR

    // ---- Mirrors ------------------------------------------------------------
    // The monitors that show another one's picture now, by name. Hyprland takes a mirror
    // out of its monitor list and moves its workspaces away; the workspace blocks leave
    // these out.
    readonly property var mirrorNames: Layout.mirrorNames(monitors)
    readonly property bool mirroring: mirrorNames.length > 0

    // A layout to Hyprland in the steps it can take (MonitorLayoutLogic.steps): the screens
    // that come on first, the whole layout once they read back on. False for a layout with
    // no screen on, which is never sent.
    property var followUp: null
    property var followNames: []
    property string followKey: ""
    function send(layout) {
        const parts = Layout.steps(monitors, layout)
        if (!parts.length) return false
        keepMirrorViews(layout)
        followUp = parts.length > 1 ? parts[1] : null
        followNames = parts.length > 1 ? parts[0].map(entry => entry.name) : []
        followKey = parts.length > 1 ? Layout.setKey(monitors) : ""
        if (followUp) followWait.restart()
        else followWait.stop()
        run(parts[0])
        refreshSoon.restart()
        return true
    }
    // The first step never came in (a refused mode, an unplugged monitor): the rest is not
    // sent, and the screens that are on stay on.
    Timer {
        id: followWait
        interval: 3000
        onTriggered: { root.followUp = null; root.followNames = []; root.followKey = "" }
    }

    // The workspace each screen showed when a layout made it a mirror or switched it off
    // ({ id, mirrored }): Hyprland would hand it the next free number when it comes back.
    // HyprlandService shows it this one again and says so (`mirrorViewsShown`).
    property var mirrorViews: ({})
    // The screens back from mirroring or from being off, with that workspace: read as a
    // mirror or off once and as a screen of their own since (not before, or the blocks would
    // send it "back" at once).
    readonly property var mirrorReturns: {
        const result = {}
        for (const name of Object.keys(mirrorViews)) {
            const entry = mirrorViews[name]
            if (entry.mirrored && Logic.shown(monitors.find(item => item.name === name) || null)) result[name] = entry.id
        }
        return result
    }
    function keepMirrorViews(layout) {
        const names = Layout.leaving(monitors, layout)
        if (!names.length) return
        const next = Object.assign({}, mirrorViews)
        const shown = shownViews(names)
        for (const name of Object.keys(shown)) next[name] = { id: shown[name], mirrored: false }
        mirrorViews = next
    }
    function mirrorViewsShown(names) {
        const next = Object.assign({}, mirrorViews)
        for (const name of names) delete next[name]
        mirrorViews = next
    }
    // { name: the workspace it shows } for the screens named that show one.
    function shownViews(names) {
        const result = {}
        for (const name of names) {
            const monitor = Hyprland.monitors.values.find(item => item.name === name) || null
            const id = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : 0
            if (id > 0) result[name] = id
        }
        return result
    }

    // The lock process can create this service too (its calendar reaches AppearanceService)
    // and there it only reads: a copy in the lock never hears of the lid, so applying the
    // saved layout from there would switch the laptop panel back on.
    readonly property bool lockProcess: LockLogic.lockProcess(Quickshell)

    // Lid "screen off": runtime only, never saved - a Keep with the lid shut saves the panel
    // without the lid (Logic.kept), and a saved "off" counts only when kept with the lid
    // open (Logic.withEntry).
    property bool lidClosed: false
    property bool lidDpms: false          // internal panel switched off with dpms
    property var lidRestore: null         // internal panel before it was disabled
    readonly property string internalName: {
        const forced = Quickshell.env("BUCHHWIN_NESTED") === "1" ? (Quickshell.env("BUCHHWIN_INTERNAL_OUTPUT") || "") : ""
        if (forced.length) return forced
        const panel = monitors.find(item => Logic.isInternal(item.name))
        return panel ? panel.name : ""
    }

    // Whether the lid is known: IdleService's check has answered (or failed), a lid switch
    // was seen, or 3 s have passed. Until then a startup apply leaves an off panel off
    // (Logic.lidPending), and `lidHeld` says one was held back.
    property bool lidKnown: false
    property bool lidHeld: false
    function lidChecked() {
        if (lockProcess || lidKnown) return
        lidKnown = true
        lidWait.stop()
        if (lidHeld) {
            lidHeld = false
            applySavedIfNeeded()
        }
    }
    Timer { id: lidWait; interval: 3000; running: !root.lockProcess; onTriggered: root.lidChecked() }

    function setLidClosed(closed) {
        if (lockProcess) return
        // A lid event is an answer too: a panel held back while the lid was believed open
        // gets the saved layout again.
        const held = lidHeld
        lidKnown = true
        lidHeld = false
        lidWait.stop()
        if (closed === lidClosed) {
            if (held) savedDelay.restart()
            return
        }
        lidClosed = closed
        // A panel the other screens mirror would take their picture with it and leave no
        // screen for the workspaces: the layout with the lid goes in steps (send), the
        // copies becoming screens of their own first.
        if (closed && internalName.length && monitors.some(item => !item.disabled && item.mirror === internalName)) {
            applySavedIfNeeded()
            refreshSoon.restart()
            return
        }
        const name = internalName
        if (!name.length) return
        const panel = monitors.find(item => item.name === name)
        if (closed) {
            const plan = Logic.lidPlan(monitors, name)
            // A panel already off (switched off in Settings) is not the lid's to bring back.
            if (plan === "disable" && panel && !panel.disabled) {
                lidRestore = panel
                const off = Object.assign({}, panel, { disabled: true })
                // The workspace it showed, shown again when the lid opens (mirrorReturns), as
                // for a screen switched off through `send`.
                keepMirrorViews([off])
                run([off])
            } else if (plan === "dpms") {
                setPanelPower(false)
            }
        } else {
            // Back at its saved place, or after the other screens (Logic.lidOpenTarget);
            // one kept off stays off.
            const back = Logic.lidOpenTarget(monitors, saved, name, lidRestore)
            if (back) run([back])
            if (lidDpms) setPanelPower(true)
            lidRestore = null
            savedDelay.restart()
        }
        refreshSoon.restart()
    }

    // Only the lid handling here leads to this, never in the lock process; the guard keeps it
    // that way.
    function setPanelPower(on) {
        if (lockProcess) return
        lidDpms = !on
        HyprCompat.dispatch(HyprCompat.commands.dpms(on, internalName))
    }

    // The closed laptop panel kept dark by dpms, which IdleService switches back off with a
    // global "dpms on" (idle wake), in the same request; "" for none.
    readonly property string lidPanelOff: lidClosed && lidDpms ? internalName : ""

    // A request while hyprctl is running is kept for one more run: docking adds two monitors,
    // and a dropped second refresh missed the second screen.
    property bool refreshQueued: false
    // A config reload resets every monitor to the config's rules; the saved layout goes back
    // as soon as the monitors are read again (savedDelay stays as the second try).
    property bool reapplyQueued: false
    // A layout is on its way or not read back yet: HyprlandService plans the workspace blocks
    // after it. Also while Quickshell's list catches up with a mirror that came or went
    // (`mirrorSettle`, no event for it), and while the second step of a layout waits (send).
    readonly property bool layoutPending: savedDelay.running || reapplyQueued || refreshSoon.running || mirrorSettle.running
                                          || followWait.running
    function refresh() {
        if (monitorsProc.running) { refreshQueued = true; return }
        monitorsProc.running = true
    }

    function monitor(name) { return draft.find(item => item.name === name) || null }
    function resolutions(name) { const target = monitor(name); return target ? Logic.resolutions(target) : [] }
    function refreshRates(name) { const target = monitor(name); return target ? Logic.refreshRates(target, target.width, target.height) : [] }
    function scaleChoices(name) { const target = monitor(name); return target ? Logic.scaleChoices(target.scale) : Logic.SCALES }
    function logicalSize(target) { return Logic.logicalSize(target) }
    function snap(name, x, y, threshold) { return Logic.snap(draft, name, x, y, threshold) }

    function edit(name, patch) {
        if (confirming) return
        draft = Logic.update(draft, name, patch)
    }
    // An edit that changes a monitor's size or brings one back: its neighbours are pushed
    // clear (Logic.spread).
    function resize(name, patch) {
        if (confirming) return
        draft = Logic.spread(Logic.update(draft, name, patch))
    }
    function setResolution(name, value) {
        const target = monitor(name)
        if (!target) return
        const parts = String(value).split("x").map(Number)
        const modes = target.modes.filter(mode => mode.width === parts[0] && mode.height === parts[1])
        if (!modes.length) return
        const sameRate = modes.find(mode => Math.abs(mode.refresh - target.refresh) < 0.5)
        const mode = sameRate || modes[0]
        resize(name, { width: mode.width, height: mode.height, refresh: mode.refresh })
    }
    // Each takes only what the monitor can be set to (the page offers nothing else; IPC can
    // send any number): a rate of the monitor's mode at its resolution, a transform 0-7, a
    // VRR mode 0-2.
    function setRefresh(name, value) {
        const target = monitor(name)
        const rate = Number(value)
        if (target && target.modes.some(mode => mode.width === target.width && mode.height === target.height
                                                && Math.abs(mode.refresh - rate) < 0.005))
            edit(name, { refresh: rate })
    }
    function setScale(name, value) { resize(name, { scale: Number(value) }) }
    function setTransform(name, value) {
        const transform = Number(value)
        if ([0, 1, 2, 3, 4, 5, 6, 7].indexOf(transform) >= 0) resize(name, { transform: transform })
    }
    function setVrr(name, value) {
        const vrr = Number(value)
        if ([0, 1, 2].indexOf(vrr) >= 0) edit(name, { vrr: vrr })
    }
    function setPosition(name, x, y) { edit(name, { x: Math.round(x), y: Math.round(y) }) }

    // One arrow-key step; a neighbour's edge within a step catches it, so the last press
    // before an edge lines the two up. Refused during the countdown, like the drag.
    function nudge(name, dx, dy, step) {
        if (confirming) return
        const next = Logic.nudge(draft, name, dx, dy, step, step)
        if (next) setPosition(name, next.x, next.y)
    }
    function setEnabled(name, value) {
        // A monitor switched off takes its mirrors' source with it: they become screens of
        // their own (Logic.settleMirrors).
        const next = Logic.settleMirrors(Logic.update(draft, name, { disabled: !value }))
        // A monitor coming back keeps its old place, which a neighbour may have taken.
        if (Logic.enabledCount(next) > 0 && !confirming) draft = value ? Logic.spread(next) : next
    }
    // "Mirror": `source` "" for a screen of its own. A mirrored monitor cannot mirror in turn,
    // so its mirrors become screens of their own; one that stops mirroring goes back to its
    // place, or after the others.
    function setMirror(name, source) {
        if (confirming || !monitor(name)) return false
        const wanted = String(source || "")
        if (wanted.length && Logic.mirrorChoices(draft, name).indexOf(wanted) < 0) return false
        let next = Logic.settleMirrors(Logic.update(draft, name, { mirror: wanted }))
        if (!wanted.length) next = Layout.placeBack(next, [name])
        draft = next
        return true
    }
    function mirrorChoices(name) { return Logic.mirrorChoices(draft, name) }
    function discard() { if (!confirming) draft = monitors.slice() }

    // The monitors' rules in one request (MonitorLayoutLogic.layoutCommand). Everything but
    // the lid's one panel goes through `send`.
    function run(list) {
        noteVrr(list)
        HyprCompat.configure(Layout.layoutCommand(list))
    }
    // The VRR mode each monitor was last set to ({ name: { description, vrr } }): Hyprland
    // reads back only whether adaptive sync is active (Logic.withSetVrr). A config reload
    // puts the config's rules back, and with them its modes.
    property var vrrSet: ({})
    function noteVrr(list) {
        const next = Object.assign({}, vrrSet)
        for (const item of list || [])
            if (item && !item.disabled) next[item.name] = { description: String(item.description || ""), vrr: item.vrr }
        vrrSet = next
    }

    function apply() {
        if (!dirty || !valid || confirming) return false
        const before = monitors.slice()
        const next = Logic.normalize(draft)
        if (!send(next)) return false
        previous = before
        draft = next
        countdown = confirmSeconds
        countdownTimer.restart()
        return true
    }

    // Merged into the file, so a desk's screens not connected now keep their entries (see
    // Logic.kept for the lid). A pending repair was made from the older file and is dropped.
    function keep() {
        if (!confirming) return false
        countdown = 0
        countdownTimer.stop()
        repaired = null
        repairWrite.stop()
        saved = Logic.kept(saved, draft, internalName, lidClosed, lidRestore)
        savedFile.setText(JSON.stringify(saved, null, 2) + "\n")
        if (savedWaiting) { savedWaiting = false; savedDelay.restart() }
        // `dirty` compares in the order the monitors are read, the draft is in edit order: one
        // read now hands the draft the monitors' order (Logic.refreshedDraft).
        refresh()
        return true
    }

    function revert() {
        if (!confirming) return false
        countdown = 0
        countdownTimer.stop()
        send(previous)
        draft = previous.slice()
        if (savedWaiting) { savedWaiting = false; savedDelay.restart() }
        return true
    }

    // A layout on trial is the user's until Keep or the countdown's end: what asked for the
    // saved one meanwhile (a monitor switched on by the trial posts monitoraddedv2) gets it
    // after that (keep, revert).
    property bool savedWaiting: false
    function applySavedIfNeeded() {
        if (lockProcess || !savedLoaded) return
        if (confirming) { savedWaiting = true; return }
        const plan = Logic.savedTarget(monitors, saved, internalName, lidClosed, lidKnown)
        if (!plan) return
        const base = plan.base
        const target = plan.target
        if (plan.held) lidHeld = true
        if (lidClosed && internalName.length) {
            const panel = target.find(item => item.name === internalName)
            const live = monitors.find(item => item.name === internalName)
            // Docked again: remember the panel before disabling it. Last display
            // gone: the panel comes back but stays dark.
            if (panel && panel.disabled && live && !live.disabled) lidRestore = live
            if (panel && !panel.disabled) Qt.callLater(() => root.setPanelPower(false))
        }
        if (Logic.changed(monitors, target)) {
            // After a reload, an output switched off again takes the focus with it
            // (reloadFocus).
            const switchesOff = target.some(item => item.disabled && monitors.some(other => other.name === item.name && !other.disabled))
            if (reloadFocus.length && switchesOff && target.some(item => item.name === reloadFocus && !item.disabled))
                focusBack.restart()
            send(target)
        }
        // A file whose positions had to be spread apart is rewritten corrected, once, from
        // the lid-free layout. From a timer: this may run inside the file's own `loaded`
        // handler, and one FileView write per turn, or the read is dropped.
        if (saved && !confirming) {
            const corrected = Logic.repairSaved(saved, base, internalName)
            if (corrected) { repaired = corrected; repairWrite.restart() }
        }
    }
    property var repaired: null
    Timer {
        id: repairWrite
        interval: 1500
        onTriggered: {
            if (root.repaired && !root.confirming) {
                root.saved = root.repaired
                savedFile.setText(JSON.stringify(root.saved, null, 2) + "\n")
            }
            root.repaired = null
        }
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.countdown -= 1
            if (root.countdown <= 0) {
                root.countdown = 1
                root.revert()
            }
        }
    }

    Timer { id: refreshSoon; interval: 400; onTriggered: root.refresh() }
    // The bound on how long the workspace blocks wait for Quickshell's lists; and once more
    // at its end, since a screen that stops mirroring gets its workspace late.
    Timer { id: mirrorSettle; interval: 600; onTriggered: Hyprland.refreshMonitors() }

    Process {
        id: monitorsProc
        stderr: ErrorLog { label: "DisplayService.monitorsProc" }
        command: ["hyprctl", "-j", "monitors", "all"]
        stdout: StdioCollector {
            onStreamFinished: {
                let parsed = []
                try { parsed = Logic.withSetVrr(Logic.parseMonitors(text), root.vrrSet) } catch (error) { return }
                const before = root.monitors
                root.monitors = parsed
                // A mirror came or went. Hyprland posts no event, so Quickshell's monitor and
                // workspace lists are asked again.
                if (Layout.mirrorNames(before).join(",") !== Layout.mirrorNames(parsed).join(",")) {
                    Hyprland.refreshWorkspaces()
                    Hyprland.refreshMonitors()
                    mirrorSettle.restart()
                }
                // The rest of a layout sent in steps, once the screens the first step brought
                // up are on; with another set of monitors it is not sent at all.
                if (root.followUp && Layout.setKey(parsed) !== root.followKey) {
                    root.followUp = null
                    followWait.stop()
                } else if (root.followUp && Layout.cameUp(parsed, root.followNames)) {
                    const rest = root.followUp
                    root.followUp = null
                    followWait.stop()
                    if (Logic.changed(parsed, rest)) {
                        root.run(rest)
                        refreshSoon.restart()
                    }
                }
                // A screen made a mirror or switched off is read as one (`mirrorReturns`);
                // one unplugged meanwhile has no view to go back to.
                const gone = Object.keys(root.mirrorViews).filter(name => !parsed.some(item => item.name === name))
                if (gone.length) root.mirrorViewsShown(gone)
                const mirroredNow = Object.keys(root.mirrorViews).filter(name => !root.mirrorViews[name].mirrored
                    && parsed.some(item => item.name === name && !Logic.shown(item)))
                if (mirroredNow.length) {
                    const marked = Object.assign({}, root.mirrorViews)
                    for (const name of mirroredNow) marked[name] = { id: marked[name].id, mirrored: true }
                    root.mirrorViews = marked
                }
                // Changes not applied yet stay while the same monitors are there
                // (Logic.refreshedDraft).
                if (!root.confirming) {
                    const next = Logic.refreshedDraft(before, parsed, root.draft)
                    root.draft = next.draft
                    if (next.dropped) root.draftDropped = true
                }
                if (!root.startupApplied && root.savedLoaded) {
                    root.startupApplied = true
                    root.reapplyQueued = false
                    root.applySavedIfNeeded()
                } else if (root.reapplyQueued && root.startupApplied) {
                    root.reapplyQueued = false
                    root.applySavedIfNeeded()
                }
            }
        }
        onExited: {
            if (!root.refreshQueued) return
            root.refreshQueued = false
            Qt.callLater(root.refresh)
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            // A config reload resets monitors to the config rules.
            if (event.name === "configreloaded") {
                root.vrrSet = ({})
                root.reloadFocus = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
                root.reapplyQueued = true
                root.refresh()
                savedDelay.restart()
            } else if (event.name === "monitoraddedv2" || event.name === "monitorremovedv2") {
                root.refresh()
                if (event.name === "monitoraddedv2" || root.lidClosed) savedDelay.restart()
            }
        }
    }
    // XWayland learns the screens' sizes only when Hyprland announces them (a layout change
    // or a reload), and xwayland:force_zero_scaling changes what is announced without
    // announcing anything: X11 kept logical sizes and clicks missed. One screen moved by a
    // pixel and back a second later announces them all again. AppearanceService asks for it
    // (and asks again on a false); not while a new arrangement waits to be kept, nor while a
    // layout is on its way (the screen as last read would be the one before it).
    property bool announcing: false
    function announceToXWayland() {
        if (announcing || confirming || layoutPending) return false
        const entry = Logic.announceEntry(monitors, lidDpms ? internalName : "")
        if (!entry) return false
        announcing = true
        announceBack.entry = entry
        announceBack.waits = 0
        HyprCompat.configure(HyprCompat.commands.monitor(Object.assign({}, entry, { x: entry.x + 1 })))
        announceBack.restart()
        return true
    }
    // Back once what came meanwhile has been read (a layout, the lid; a few seconds at most),
    // and only while the screen reads as it was left (Logic.announceBack).
    Timer {
        id: announceBack
        property var entry: null
        property int waits: 0
        interval: 1000
        onTriggered: {
            if (root.layoutPending && waits < 5) { waits += 1; restart(); return }
            const back = Logic.announceBack(entry, root.monitors)
            if (back) HyprCompat.configure(HyprCompat.commands.monitor(back))
            // The lid shut meanwhile and darkened the panel: it stays dark.
            if (back && back.name === root.internalName && root.lidDpms) Qt.callLater(root.reassertLid)
            entry = null
            root.announcing = false
        }
    }

    // Also the bound on reapplyQueued: a refresh that fails leaves it set.
    Timer {
        id: savedDelay
        interval: 800
        onTriggered: {
            root.reapplyQueued = false
            root.applySavedIfNeeded()
            if (!focusBack.running) root.reloadFocus = ""
        }
    }

    // The monitor that had the focus when the config reloaded: the reload switches on a
    // panel the saved layout keeps off, and Hyprland hands the focus to the first monitor.
    // It goes back once the layout is in.
    property string reloadFocus: ""
    Timer {
        id: focusBack
        interval: 400
        onTriggered: {
            const name = root.reloadFocus
            root.reloadFocus = ""
            const now = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
            if (name.length && now !== name && root.monitors.some(item => item.name === name && !item.disabled))
                HyprCompat.dispatch(HyprCompat.commands.focusMonitor(name))
        }
    }

    FileView {
        id: savedFile
        path: Paths.configDir + "/monitors.json"
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try { root.saved = JSON.parse(text()) } catch (error) { root.saved = null }
            root.savedLoaded = true
            root.refresh()
        }
        // No file is a file read: the startup apply still runs on the first monitors,
        // because a lid shut at login needs it even without one (Logic.savedTarget).
        onLoadFailed: {
            root.savedLoaded = true
            root.refresh()
        }
    }

    // The number a monitor carries on Settings > Displays: its place in the draft, sorted by
    // position.
    function displayNumber(name) {
        const index = draft.findIndex(item => item.name === name)
        return index < 0 ? 0 : index + 1
    }

    Component.onCompleted: refresh()
}
