pragma Singleton
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import qs.theme
import "dock/DockLogic.js" as Logic
import "dock/PreviewLogic.js" as Preview
import "model/KeyedLogic.js" as Keyed
import "overview/OverviewLogic.js" as Overview

// The dock's apps and what they do (shell/dock/Dock.qml draws them): its own pins
// (LayoutService.dockLayout.pins, ids or @files/@terminal/@browser/@settings) and the apps
// with windows, in DockLogic.build's order. Everything that listens or polls is gated on
// `enabled`.
// Intellihide reads window geometry from Hyprland's IPC: after the events that may move a
// window over a dock, and every second while a floating window could (DockLogic.needsPoll).
// The lock face never reaches this: nothing under shell/lock/ or theme/ may name it.
Singleton {
    id: root

    readonly property bool enabled: SettingsService.value("dock.enabled") === true
    readonly property string visibility: SettingsService.value("dock.visibility")
    // A floating dock at the bottom of every screen.
    readonly property string position: "bottom"
    readonly property int iconSize: Metrics.dockIconSize
    readonly property int margin: Metrics.dockMargin
    readonly property bool previewsOn: enabled
    readonly property bool reserves: visibility === "always"
    readonly property bool intellihide: enabled && visibility === "intellihide"
    readonly property var screens: Quickshell.screens
    readonly property var screenNames: screens.map(screen => screen.name)

    // ---- windows ------------------------------------------------------------------
    // When each window was first seen, for an order that does not jump: assigned when the
    // list changes, never inside the binding that reads it.
    property var seen: ({})
    property int nextSeq: 1
    // Addresses, the window used last first (activewindowv2).
    property var mru: []

    function addressOf(toplevel) {
        const text = toplevel ? Overview.normalizeAddress(toplevel.address) : ""
        return text.length ? "0x" + text : ""
    }
    function classOf(toplevel) {
        const wayland = toplevel ? toplevel.wayland : null
        if (wayland && wayland.appId) return wayland.appId
        const ipc = toplevel && toplevel.lastIpcObject ? toplevel.lastIpcObject : {}
        return ipc.class || ipc.initialClass || ""
    }
    function syncSeen() {
        if (!enabled) return
        const next = {}
        let seq = nextSeq
        let changed = false
        for (const toplevel of Hyprland.toplevels.values) {
            const address = addressOf(toplevel)
            if (!address.length) continue
            if (seen[address] !== undefined) next[address] = seen[address]
            else { next[address] = seq++; changed = true }
        }
        if (changed || Object.keys(next).length !== Object.keys(seen).length) {
            nextSeq = seq
            seen = next
            mru = mru.filter(address => next[address] !== undefined)
        }
    }
    Connections {
        target: Hyprland.toplevels
        enabled: root.enabled
        function onValuesChanged() { root.syncSeen() }
    }

    // The windows as the apps need them: no geometry, focus or title, so a move, a focus
    // change or a new title rebuilds nothing - except a Citrix session's title, which names
    // its desktop (`entryHint`). The shell's own windows (Settings) are not dock apps.
    readonly property var windows: enabled ? Hyprland.toplevels.values.map(toplevel => {
        const cls = classOf(toplevel)
        return {
            address: addressOf(toplevel),
            appClass: cls,
            workspace: toplevel.workspace ? toplevel.workspace.id : -1,
            workspaceName: toplevel.workspace ? toplevel.workspace.name : "",
            monitor: toplevel.monitor ? toplevel.monitor.name : "",
            urgent: toplevel.urgent === true,
            seq: seen[addressOf(toplevel)] || 0,
            entryHint: Logic.isCitrixSession(cls) ? Logic.citrixEntryFor(toplevel.title, citrixEntries) : ""
        }
    }).filter(window => window.address.length && window.appClass !== "org.quickshell") : []
    // The focused window from Hyprland's own record (the toplevels' `activated` stays false),
    // and only while it is in front: on an empty workspace Quickshell keeps the last one.
    readonly property string activeAddress: {
        const toplevel = enabled ? Hyprland.activeToplevel : null
        if (!toplevel) return ""
        const ipc = toplevel.lastIpcObject || {}
        return Logic.frontAddress({ address: addressOf(toplevel), workspace: toplevel.workspace ? toplevel.workspace.id : 0,
                                    pinned: ipc.pinned === true },
                                  Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 0)
    }

    // ---- apps -----------------------------------------------------------------------
    // The desktop entries are scanned in the background and byId()/heuristicLookup() notify
    // no binding: every binding that resolves an entry reads this, bumped once per scan.
    property int entriesRevision: 0
    function entriesChanged() { entriesRevision += 1 }
    Connections {
        target: DesktopEntries.applications
        enabled: root.enabled
        function onValuesChanged() { Qt.callLater(root.entriesChanged) }
    }
    // A window's app found by its process (LauncherService.unitEntries).
    Connections {
        target: LauncherService
        enabled: root.enabled
        function onUnitEntriesChanged() { Qt.callLater(root.entriesChanged) }
    }

    function pinOf(entry) {
        return { id: entry.id, name: entry.name, icon: entry.icon, startupClass: entry.startupClass }
    }
    // The desktops subscribed in Citrix Workspace (DockLogic.isCitrixEntry), read once per
    // scan and only while a session's window is open: reading them always made megabytes of
    // garbage during the start's scan.
    readonly property bool citrixSession: enabled && Hyprland.toplevels.values.some(toplevel => Logic.isCitrixSession(classOf(toplevel)))
    readonly property var citrixEntries: citrixSession && entriesRevision >= 0
        ? DesktopEntries.applications.values.filter(entry => !entry.noDisplay && Logic.isCitrixEntry(entry.categories)).map(pinOf)
        : []
    // The session's default apps, for @files/@terminal/@browser: read when a pin asks for
    // them, again when Settings > Default apps changes one.
    readonly property var defaultCategories: DefaultAppsService.categories
    readonly property bool needsDefaults: enabled && (LayoutService.dockLayout.pins || []).some(pin => Logic.pinCategory(pin).length > 0)
    onNeedsDefaultsChanged: if (needsDefaults && !defaultCategories.length && !DefaultAppsService.loading) DefaultAppsService.refresh()
    // A stored pin as the entry it stands for now; null when not installed. A default
    // (@files …) that names nothing drawable keeps its place with its category's glyph
    // (DockLogic.defaultPlaceholder).
    readonly property var defaultGlyphs: ({ files: Icons.folder, terminal: "󰆍", browser: "󰖟" })
    function resolvePin(pin) {
        if (pin === "@settings")
            return { id: "shell-settings", name: "Settings", icon: "", startupClass: "", pin: pin, special: "settings", glyph: Icons.settingsApp }
        const category = Logic.pinCategory(pin)
        const id = category.length ? Logic.defaultFor(pin, defaultCategories) : pin
        const entry = id.length ? DesktopEntries.byId(id) : null
        if (entry && !entry.noDisplay) return Object.assign(pinOf(entry), { pin: pin })
        return category.length ? Logic.defaultPlaceholder(pin, defaultCategories.length > 0, defaultGlyphs) : null
    }
    readonly property var pins: enabled && entriesRevision >= 0
        ? (LayoutService.dockLayout.pins || []).map(pin => resolvePin(pin)).filter(Boolean) : []
    // Whether an app could be pinned and still be drawn: a hidden entry
    // (NoDisplay) would be stored and then never shown.
    function pinnable(pin) { return String(pin || "").length > 0 && resolvePin(pin) !== null }
    function lookup(cls) {
        const entry = LauncherService.entryForClass(cls)
        return entry ? pinOf(entry) : null
    }
    // An entry by its exact id, for a window that names one (a Citrix session).
    function lookupId(id) {
        const entry = DesktopEntries.byId(id)
        return entry && !entry.noDisplay ? pinOf(entry) : null
    }
    // What the model was handed last, outside any binding's dependencies: the same objects
    // come back for unchanged apps, which ScriptModel needs to match them. A field of a held
    // object, since assigning a property the binding reads would be a loop. When nothing
    // changed, the list itself comes back (DockLogic.sameObjects), so nobody is notified.
    property var store: ({ items: [] })
    function kept(next) {
        const previous = store.items
        const list = Keyed.keep(previous, next, "key", { windows: "address" })
        if (Logic.sameObjects(previous, list)) return previous
        store.items = list
        return list
    }
    // One resolver (DockLogic.resolver) for as long as the pins are the same
    // list, held the same way.
    property var resolverStore: ({ pins: null, find: null })
    function resolverFor(list) {
        if (resolverStore.pins !== list || !resolverStore.find) {
            resolverStore.pins = list
            resolverStore.find = Logic.resolver(list, lookup, lookupId)
        }
        return resolverStore.find
    }
    // The fields added before the keeping, so a change of them makes a new
    // object and the delegate hears of it.
    function decorated(list) {
        return list.map(item => Object.assign(item, {
            pinnable: item.pinned || pinnable(item.pin),
            launching: launching[item.key] !== undefined }))
    }
    readonly property var items: enabled && entriesRevision >= 0
        ? kept(decorated(Logic.build(pins, windows, lookup, { resolve: resolverFor(pins) })))
        : []
    readonly property int pinnedCount: items.filter(item => item.pinned).length
    readonly property int runningCount: items.filter(item => runningOf(item)).length

    // Settings is running and in front while it is open (its window is left out of
    // `windows`). Read by each icon for itself, so a panel or focus change rebuilds no app.
    readonly property bool settingsOpen: enabled && PanelService.settingsOpen
    function runningOf(item) {
        return !!item && (item.special === "settings" ? settingsOpen : item.running === true)
    }
    function activeOf(item) {
        return !!item && (item.special === "settings" ? settingsOpen : Logic.isActive(item, activeAddress))
    }

    // An app by its key, as every dock shows it.
    function itemFor(key, name) {
        return items.find(item => item.key === key) || null
    }
    // A window's title, for the menu: read where it is asked, so the apps
    // themselves never rebuild for a title that changed.
    function titleOf(address) {
        const toplevel = Hyprland.toplevels.values.find(item => addressOf(item) === address)
        return toplevel && toplevel.title ? toplevel.title : ""
    }
    function entryOf(item) { return item && item.entryId && !item.special ? DesktopEntries.byId(item.entryId) : null }

    // ---- intellihide -----------------------------------------------------------------
    // Each dock's body on the screen (global, logical), as Dock.qml reports it.
    property var bodies: ({})
    // The special workspace open on each monitor (activespecial), "" for none.
    property var specials: ({})
    function reportBody(name, rect) {
        if (JSON.stringify(bodies[name] || null) === JSON.stringify(rect || null)) return
        const next = Object.assign({}, bodies)
        if (rect) next[name] = rect
        else delete next[name]
        bodies = next
    }
    function viewFor(screen) {
        const monitor = Hyprland.monitorFor(screen)
        const workspace = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
        return { monitor: screen.name, workspace: workspace, special: specials[screen.name] || "" }
    }
    // The windows with their geometry, while intellihide needs it. Read from
    // `lastIpcObject`, which only `refreshToplevels()` fills.
    readonly property var coverWindows: intellihide ? Hyprland.toplevels.values.map(toplevel => {
        const ipc = toplevel.lastIpcObject || {}
        return {
            address: addressOf(toplevel),
            appClass: classOf(toplevel),
            monitor: toplevel.monitor ? toplevel.monitor.name : "",
            workspace: toplevel.workspace ? toplevel.workspace.id : -1,
            workspaceName: toplevel.workspace ? toplevel.workspace.name : "",
            at: ipc.at, size: ipc.size, floating: ipc.floating === true,
            hidden: ipc.hidden === true, mapped: ipc.mapped !== false, pinned: ipc.pinned === true
        }
    }) : []
    readonly property var views: intellihide ? screens.map(screen => viewFor(screen)) : []
    readonly property var coveredOn: {
        const result = {}
        for (const view of views) result[view.monitor] = Logic.covered(bodies[view.monitor], coverWindows, view, Metrics.dockCoverSlack)
        return result
    }
    // Only for a floating window that could come over a drawn dock or leave
    // it (DockLogic.needsPoll): the focused one, one on the dock, one not
    // placed yet.
    readonly property bool polling: intellihide && Logic.needsPoll(coverWindows, views, bodies, activeAddress, Metrics.dockCoverSlack)
    function covered(name) { return coveredOn[name] === true }

    function refresh() { if (intellihide) Hyprland.refreshToplevels() }
    onIntellihideChanged: if (intellihide) { refresh(); seedSpecials() }
    Component.onCompleted: {
        syncSeen()
        refresh()
        if (intellihide) seedSpecials()
    }
    // Switched on again: windows opened meanwhile get their place in the order now and the
    // window in front counts as used last. Switched off, it lets the keys go.
    onEnabledChanged: {
        if (!enabled) {
            conceal()
            return
        }
        syncSeen()
        const front = addressOf(Hyprland.activeToplevel)
        if (front.length) mru = [front].concat(mru.filter(address => address !== front)).slice(0, 64)
    }

    // The special workspaces open when intellihide begins (DockLogic.
    // specialsFrom): read once, merged under what activespecial said since.
    property var freshSpecials: ({})
    function seedSpecials() {
        if (specialsReader.running) return
        freshSpecials = {}
        specialsReader.running = true
    }
    Process {
        id: specialsReader
        command: ["hyprctl", "-j", "monitors"]
        stderr: ErrorLog { label: "DockService.specialsReader" }
        stdout: StdioCollector {
            onStreamFinished: {
                let read = null
                try { read = Logic.specialsFrom(JSON.parse(text)) } catch (error) { return }
                root.specials = Logic.seededSpecials(root.specials, read, root.freshSpecials)
            }
        }
    }
    Timer {
        id: refreshTimer
        interval: Animations.dockCoverRefresh
        onTriggered: root.refresh()
    }
    // Slower while the answer stays the same (DockLogic.pollInterval: 1, 5,
    // 15 s), back to 1 s when a window moved or an event came.
    property int pollStep: 0
    property string pollLast: ""
    function pollNow() {
        const answer = Logic.pollAnswer(coverWindows, views, bodies, Metrics.dockCoverSlack)
        pollStep = Logic.nextPollStep(pollStep, answer === pollLast)
        pollLast = answer
        refresh()
    }
    function pollAgain() {
        pollLast = ""
        if (pollStep !== 0) pollStep = 0
    }
    onPollingChanged: if (!polling) pollAgain()
    Timer {
        interval: Logic.pollInterval(root.pollStep)
        repeat: true
        running: root.polling
        onTriggered: root.pollNow()
    }
    Connections {
        target: Hyprland
        enabled: root.enabled
        function onRawEvent(event) {
            const name = event.name
            if (name === "activewindowv2") {
                const address = "0x" + Overview.normalizeAddress(String(event.data || "").split(",")[0])
                if (address.length > 2) root.mru = [address].concat(root.mru.filter(item => item !== address)).slice(0, 64)
            } else if (name === "activespecial") {
                // NAME,MONITOR - an empty name: the special workspace closed.
                const parts = String(event.data || "").split(",")
                const monitor = parts.pop()
                const next = Object.assign({}, root.specials)
                next[monitor] = parts.join(",")
                root.specials = next
                // Newer than a read of the monitors still under way.
                if (specialsReader.running) root.freshSpecials[monitor] = true
            }
            if (root.intellihide && Logic.COVER_EVENTS.indexOf(name) >= 0) {
                refreshTimer.restart()
                root.pollAgain()
            } else if (root.intellihide && (name === "activewindowv2" || name === "activewindow")) {
                root.pollAgain()
            }
        }
    }

    // ---- what the docks show, per screen ------------------------------------------
    // Shown or not, reported by each dock, for the OSD above it and `get`.
    property var shownOn: ({})
    function reportShown(name, shown) {
        if ((shownOn[name] === true) === shown) return
        const next = Object.assign({}, shownOn)
        next[name] = shown
        shownOn = next
    }
    // How far a shown bottom dock reaches into its screen: the OSD stands
    // above it rather than on it.
    property var reachOn: ({})
    function reportReach(name, reach) {
        if (reachOn[name] === reach) return
        const next = Object.assign({}, reachOn)
        next[name] = reach
        reachOn = next
    }
    function liftFor(name) {
        return enabled && position === "bottom" && shownOn[name] === true ? (reachOn[name] || 0) : 0
    }
    // The apps' places on each screen, for `dock rects` (tests aim with it).
    property var rectsOn: ({})
    function reportRects(name, list) {
        if (JSON.stringify(rectsOn[name] || null) === JSON.stringify(list || null)) return
        const next = Object.assign({}, rectsOn)
        if (list) next[name] = list
        else delete next[name]
        rectsOn = next
    }
    // A screen's dock that is gone (unplugged, switched off): its reports go, and so do the
    // keys and a drag on it, or a dock made there again would take the keyboard at once or
    // stay shown for a drag with no end.
    function forget(name) {
        reportBody(name, null)
        reportRects(name, null)
        reportShown(name, false)
        reportPlace(name, null)
        reportOrigin(name, null)
        reportAppsRoom(name, null)
        edgePointer(name, false)
        endKeyboard(name)
        endDrag(name)
        if (previewScreen === name) dropPreview()
    }

    // Where each dock's surface sits on its screen, for the apps' menu and the
    // panels a dock widget opens (Dock.qml reports it).
    property var originOn: ({})
    function reportOrigin(name, point) {
        const current = originOn[name]
        if (!point) {
            if (!current) return
            const rest = Object.assign({}, originOn)
            delete rest[name]
            originOn = rest
            return
        }
        if (current && current.x === point.x && current.y === point.y) return
        const next = Object.assign({}, originOn)
        next[name] = { x: point.x, y: point.y }
        originOn = next
    }
    // Each dock's body as drawn at rest, on its screen (screen-local): the
    // panels out of the dock stand a gap off it (DockLogic.panelAnchor).
    property var placeOn: ({})
    function reportPlace(name, rect) {
        if (JSON.stringify(placeOn[name] || null) === JSON.stringify(rect || null)) return
        const next = Object.assign({}, placeOn)
        if (rect) next[name] = rect
        else delete next[name]
        placeOn = next
    }
    function placeOf(name) { return placeOn[name] || null }
    // The room each dock has for its apps along the body (DockLogic.appsRoom),
    // -1 for none: the apps widget fits its icons into it.
    property var appsRoomOn: ({})
    function reportAppsRoom(name, room) {
        if (appsRoomOn[name] === room || (room === null && !(name in appsRoomOn))) return
        const next = Object.assign({}, appsRoomOn)
        if (room === null) delete next[name]
        else next[name] = room
        appsRoomOn = next
    }
    // The pointer at the outer edge of a bar that shares the dock's edge: the bar says so
    // here, and the hidden dock comes as from its own strip.
    property string edgePointerScreen: ""
    function edgePointer(name, on) {
        if (on) edgePointerScreen = name
        else if (edgePointerScreen === name) edgePointerScreen = ""
    }

    // ---- the key and the keyboard ----------------------------------------------------
    // The screen the key showed the dock on, "" for none, and the screen whose
    // dock has the keyboard.
    property string hotkeyScreen: ""
    property string keyboardScreen: ""
    // Where the keys are: an index into the apps of the dock with the keyboard.
    property int keyIndex: 0
    // The menu key on the dock: the apps widget on that screen opens the menu
    // of the app the keys are on.
    signal menuWanted()
    readonly property var keyItems: items
    function keyLast() { return Math.max(0, keyItems.length - 1) }
    function moveKey(delta) { keyIndex = Math.max(0, Math.min(keyLast(), keyIndex + delta)) }
    function keyHome() { keyIndex = 0 }
    function keyEnd() { keyIndex = keyLast() }
    // An app that went (its last window closed) must not leave the keys
    // nowhere.
    function clampKey() {
        if (keyboardScreen.length && keyIndex > keyLast()) keyIndex = keyLast()
    }
    onKeyItemsChanged: clampKey()
    // A drag whose app went from its dock meanwhile never hears its end
    // (DockLogic.dragLost).
    function checkDrag() {
        if (dragKey.length && Logic.dragLost(dragKey, items)) endDrag()
    }
    onItemsChanged: {
        checkDrag()
        if (Object.keys(launching).length) Qt.callLater(settleLaunches)
    }
    onKeyboardScreenChanged: if (keyboardScreen.length) {
        hidePreview()
        const active = items.findIndex(item => activeOf(item))
        keyIndex = Math.max(0, active)
    }
    function focusedName() {
        return Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }
    // Super+Shift+D: an off dock is switched on and shown for a moment, a dock the key showed
    // goes again, any other is shown and takes the keyboard - never under a fullscreen
    // window, where it is not drawn. The key never turns the dock off. Says what it did.
    function toggleFromKey() {
        const target = Logic.revealTarget(focusedName(), screenNames)
        const screen = screens.find(item => item.name === target) || null
        const action = Logic.keyAction({ enabled: enabled, target: target, hotkey: hotkeyScreen, peeking: peekTimer.running,
                                         fullscreen: screen !== null && HyprlandService.fullscreenOn(screen) })
        if (action === "fullscreen" || action === "none") return action
        if (PanelService.active.length) PanelService.close()
        if (action === "on") {
            SettingsService.set("dock.enabled", true)
            // Shown while the OSD says so; then it does what its setting says.
            hotkeyScreen = target
            peekTimer.restart()
        } else if (action === "hidden") {
            conceal()
        } else {
            peekTimer.stop()
            hotkeyScreen = target
            keyboardScreen = target
        }
        return action
    }
    Timer {
        id: peekTimer
        interval: Metrics.osdTimeout
        onTriggered: if (!root.keyboardScreen.length) root.hotkeyScreen = ""
    }
    function reveal(name) {
        peekTimer.stop()
        hotkeyScreen = name !== undefined ? name : Logic.revealTarget(focusedName(), screenNames)
    }
    function conceal() {
        peekTimer.stop()
        hotkeyScreen = ""
        keyboardScreen = ""
    }
    function endKeyboard(name) {
        if (name === undefined || keyboardScreen === name) keyboardScreen = ""
        if (name === undefined || hotkeyScreen === name) hotkeyScreen = ""
    }
    // Any panel but the dock's own menu takes the keyboard from the dock. The menu holds the
    // keys while open (`keysWithMenu`), and an Escape in it gives them back.
    property bool keysWithMenu: false
    property bool menuEscaped: false
    function noteMenuEscape() { menuEscaped = true }
    Connections {
        target: PanelService
        enabled: root.keyboardScreen.length > 0 || root.keysWithMenu
        function onActiveChanged() {
            const next = Logic.keysAfterPanel(PanelService.active, root.keysWithMenu, root.menuEscaped)
            if (PanelService.active === "dockMenu") root.menuEscaped = false
            // The keyboard first, then the menu's hold: the dock's grab must
            // not come back for an instant on its way out.
            if (!next.keep) root.endKeyboard()
            root.keysWithMenu = next.withMenu
        }
    }

    // ---- previews of an app's windows ----------------------------------------------
    // The app whose windows the strip shows (shell/dock/DockPreview.qml): on which dock,
    // which app, and its icon's place (screen-local). Asked for once the pointer rests on a
    // running app; it stays while the pointer is on the icon or the strip and goes a moment
    // after, or at once for a press, a drag, a panel or the dock's keys.
    property string previewScreen: ""
    property string previewKey: ""
    property var previewIcon: null
    property bool previewShown: false
    property bool previewHovered: false
    readonly property var previewItem: previewScreen.length ? itemFor(previewKey, previewScreen) : null
    function showPreview(name, key, rect) {
        if (!previewsOn || !name || !key || !rect || dragKey.length > 0 || PanelService.active.length > 0
            || keyboardScreen.length > 0) return false
        // An app without a window to show takes the previous app's strip away, or that
        // strip would stand under the wrong icon.
        if (!Preview.wanted(true, itemFor(key, name))) {
            if (previewShown && (previewKey !== key || previewScreen !== name)) hidePreview()
            return false
        }
        previewHide.stop()
        previewGone.stop()
        previewScreen = name
        previewKey = key
        previewIcon = rect
        previewShown = true
        return true
    }
    // The pointer left the icon: the strip goes unless the pointer reached it.
    function releasePreview(name) {
        if (previewScreen === name && previewShown && !previewHovered) previewHide.restart()
    }
    function previewPointer(on) {
        previewHovered = on === true
        if (previewHovered) previewHide.stop()
        else if (previewShown) previewHide.restart()
    }
    function hidePreview() {
        previewHide.stop()
        previewHovered = false
        if (!previewShown) return
        previewShown = false
        previewGone.restart()
    }
    // Gone at once, without the fade: its dock went.
    function dropPreview() {
        previewHide.stop()
        previewGone.stop()
        previewShown = false
        previewHovered = false
        previewScreen = ""
        previewKey = ""
        previewIcon = null
    }
    Timer {
        id: previewHide
        interval: Animations.dockHideDelay
        onTriggered: if (!root.previewHovered) root.hidePreview()
    }
    Timer {
        id: previewGone
        interval: Animations.popupClose
        onTriggered: if (!root.previewShown) root.dropPreview()
    }
    // Its app's last window closed, or the app went: nothing to show.
    onPreviewItemChanged: if (previewShown && !Preview.wanted(true, previewItem)) hidePreview()
    onPreviewsOnChanged: if (!previewsOn) dropPreview()
    onDragKeyChanged: if (dragKey.length) hidePreview()
    Connections {
        target: PanelService
        enabled: root.previewShown
        function onActiveChanged() { if (PanelService.active.length) root.hidePreview() }
    }

    // ---- drag and menu --------------------------------------------------------------
    property string dragKey: ""
    property string dragScreen: ""
    // A drag is over without its icon's word: the app went, the dock on that
    // screen (`name`) went.
    function endDrag(name) {
        if (name !== undefined && dragScreen !== name) return
        dragKey = ""
        dragScreen = ""
    }
    function menuOpenOn(name) {
        return PanelService.active === "dockMenu" && PanelService.args && PanelService.args.onScreen === name
    }

    // ---- what the apps do ----------------------------------------------------------
    // A window to the front. With the keyboard on the dock, after the dock has
    // let it go: Hyprland hands the focus back to a layer that still holds it
    // (the overview's and the switcher's reason, Animations.overviewDispatchDelay).
    property string pendingFocus: ""
    function focusWindow(address) {
        if (!address) return
        if (keyboardScreen.length || PanelService.active === "dockMenu") {
            pendingFocus = address
            endKeyboard()
            if (PanelService.active === "dockMenu") PanelService.close("dockMenu")
            focusTimer.restart()
        } else {
            HyprCompat.dispatch(HyprCompat.commands.focusWindow(address))
        }
    }
    Timer {
        id: focusTimer
        interval: Animations.overviewDispatchDelay
        onTriggered: {
            if (root.pendingFocus.length) HyprCompat.dispatch(HyprCompat.commands.focusWindow(root.pendingFocus))
            root.pendingFocus = ""
        }
    }
    function closeWindow(address) {
        if (address) HyprCompat.dispatch(HyprCompat.commands.closeWindow(address))
    }
    // A click: start it, its window to the front, or the next of its windows -
    // of those on `name` when the docks show their own screen's.
    function activate(key, name) {
        const item = itemFor(key, name)
        if (!item) return false
        const target = Logic.clickTarget(item, activeAddress, mru)
        if (target.action === "launch") return launch(item)
        if (target.action === "focus") focusWindow(target.address)
        else endKeyboard()
        return target.action !== "none"
    }
    function launch(item) {
        if (!item) return false
        endKeyboard()
        if (item.special === "settings") {
            PanelService.open("settings")
            return true
        }
        // A default that names no app: where one is chosen.
        if (item.special === "choose") {
            PanelService.open("settings", { page: "installed", section: "Default apps" })
            return true
        }
        // A default goes the way its hotkey does (launch-default.sh: the
        // browser's wallet, the terminal's opacity), the rest as the
        // launcher starts them.
        const category = Logic.pinCategory(item.pin)
        if (category.length) {
            Quickshell.execDetached([Paths.script("launch-default.sh"), category])
        } else {
            const entry = entryOf(item)
            if (!entry) return false
            LauncherService.launchApp(entry, true)
        }
        markLaunching(item)
        return true
    }

    // ---- started, not open yet ------------------------------------------------
    // An app the dock started, until a new window shows, it comes to the front, or a while
    // has passed (DockLogic.launchDone): its icon breathes meanwhile (DockItem). Decided when
    // the apps or the front window change and at the next deadline - no poll.
    property var launching: ({})
    function markLaunching(item) {
        // Its windows on every screen, as they are counted when it settles:
        // a dock of one screen's apps may know fewer.
        const all = itemFor(item.key) || item
        const next = Object.assign({}, launching)
        next[item.key] = { since: Date.now(), before: all.count || 0, active: activeOf(all) }
        launching = next
        settleLaunches()
    }
    function settleLaunches() {
        const now = Date.now()
        const next = {}
        for (const key of Object.keys(launching)) {
            const state = launching[key]
            const item = itemFor(key)
            if (item && !Logic.launchDone(state, { count: item.count, active: activeOf(item) }, now, Animations.dockLaunchLimit))
                next[key] = state
        }
        if (Object.keys(next).length !== Object.keys(launching).length) launching = next
        const wait = Logic.launchWait(next, now, Animations.dockLaunchLimit)
        if (wait < 0) {
            launchTimer.stop()
        } else {
            launchTimer.interval = Math.max(1, Math.ceil(wait))
            launchTimer.restart()
        }
    }
    onActiveAddressChanged: if (Object.keys(launching).length) Qt.callLater(settleLaunches)
    Timer {
        id: launchTimer
        onTriggered: root.settleLaunches()
    }
    // A middle click or "New window": the entry's own new-window action when
    // it has one (a browser), else the app started again.
    function newWindow(key) {
        const item = itemFor(key)
        if (item && (item.special || Logic.pinCategory(item.pin).length)) return launch(item)
        const entry = entryOf(item)
        if (!entry) return false
        endKeyboard()
        const id = Logic.newWindowAction(entry.actions, entry.command)
        const action = id.length ? Array.prototype.slice.call(entry.actions).find(candidate => candidate.id === id) : null
        if (action) LauncherService.launchAction(entry, action)
        else LauncherService.launchApp(entry, true)
        markLaunching(item)
        return true
    }
    function runAction(key, actionId) {
        const entry = entryOf(itemFor(key))
        if (!entry) return false
        const action = Array.prototype.slice.call(entry.actions || []).find(candidate => candidate.id === actionId)
        if (!action) return false
        endKeyboard()
        LauncherService.launchAction(entry, action)
        return true
    }
    // Its windows - those on `name` when the docks show their own screen's.
    function closeWindows(key, name) {
        const item = itemFor(key, name)
        if (!item) return false
        for (const window of item.windows) closeWindow(window.address)
        return item.windows.length > 0
    }
    // Pinned to the dock (its own list, LayoutService.dockLayout.pins).
    function togglePin(key) {
        const item = itemFor(key)
        if (!item || !item.pin) return false
        if (item.pinned) return LayoutService.dockUnpin(item.pin)
        if (LayoutService.dockPinsFull || !pinnable(item.pin)) return false
        return LayoutService.dockPin(item.pin)
    }
    // A drop among the pins (DockLogic.dropPlan). "full" when they are. The
    // slot is counted over the pins the dock shows; the stored list may also
    // hold some it cannot draw (DockLogic.storedSlot).
    function drop(key, slot) {
        const item = itemFor(key)
        if (!item || (!item.pinned && !pinnable(item.pin))) return "none"
        const stored = LayoutService.dockLayout.pins || []
        const index = Logic.storedSlot(slot, pins.map(pin => pin.pin), stored, item.pin)
        const plan = Logic.dropPlan(item, index, stored, LayoutService.dockPinLimit)
        if (plan.action === "move" || plan.action === "pin") LayoutService.dockPin(plan.id, plan.index)
        return plan.action
    }
    // Pulled off the dock (DockLogic.dragOutcome): unpinned, one undo step.
    function unpinByDrag(key) {
        const item = itemFor(key)
        return item && item.pinned ? LayoutService.dockUnpin(item.pin) : false
    }

    // An app's menu, a panel of its own (shell/dock/DockMenu.qml), placed
    // beside the icon on the dock's screen.
    function openMenu(key, name, rect) {
        const item = itemFor(key, name)
        if (!item || !rect) return false
        const args = Object.assign({ key: key, onScreen: name, originX: rect.x, originY: rect.y,
                                     originWidth: rect.width, originHeight: rect.height },
                                   Logic.panelAnchor(position, rect, Metrics.dockPanelGap, placeOf(name)))
        PanelService.open("dockMenu", args)
        return true
    }

    // For `dock get`: counts and flags, never a name or a title.
    function describe() {
        return JSON.stringify({
            enabled: enabled, visibility: visibility, position: position, iconSize: iconSize, margin: margin,
            screens: screens.length, items: items.length, pinned: pinnedCount, running: runningCount,
            windows: windows.length, shown: screens.filter(screen => shownOn[screen.name] === true).length,
            covered: screens.filter(screen => covered(screen.name)).length, polling: polling,
            hotkey: hotkeyScreen.length > 0, keyboard: keyboardScreen.length > 0,
            menuOpen: PanelService.active === "dockMenu", dragging: dragKey.length > 0,
            previews: previewsOn, previewOpen: previewShown
        })
    }
    // The apps' places on the screens, for tests: by index, screen-local,
    // with pinned/running flags.
    function describeRects() {
        return JSON.stringify(rectsOn)
    }
}
