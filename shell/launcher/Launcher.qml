import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "../../services/launcher/ResultsLogic.js" as Results

// Super+D launcher with apps, commands (>), files (/), settings (@), a
// calculator and conversions (=), and "$ command" to run one; typed without
// a prefix it also finds open windows, VS Code's folders and recent files.
// Keyboard: arrows, PageUp/PageDown, Home/End, Tab switches mode,
// Ctrl+Up/Down switches category, Enter runs, Ctrl+Enter alternate action
// (a command in a terminal, a file's folder, a conversion's number alone),
// Esc clears then closes.
//
// What it shows is fixed (round 26, stage B3): a search line over one list
// (SimpleLauncher). The arranged style - five blocks on a grid the user
// dragged and sized - went with the other arrangement editors.
ShellPanel {
    id: root
    keyForward: searchField
    panelId: "launcher"
    // Out of the notch, at the top, when panels open from it (Settings > Bar &
    // notch > Panels open: out of the notch; round 21, the user: Super+D sat
    // in the middle of the screen while every other panel came out of the
    // notch). In the middle otherwise - and on a screen `notch.screens` leaves
    // out (round 22: there it stuck to the top margin under nothing).
    placement: NotchService.centrePlacement(screen ? screen.name : "")
    cardWidth: Metrics.launcherSimpleWidth
    // The card follows its content (SimpleLauncher's rows).
    cardHeight: -1
    scrimColor: Colors.scrim

    property string query: ""
    property string category: "All"
    // The search field lives in SimpleLauncher, so the panel cannot name it
    // by id. The list hands it over instead, which is what `keyForward` and
    // every `focusInput()` below reach it through.
    property Item searchField: null
    property int selectedIndex: 0
    readonly property var mode: LauncherService.modeFor(query)
    // Only evaluated while the launcher is visible.
    readonly property var results: shown ? LauncherService.results(query, category) : []
    // The rows run on the results' keys (ResultsLogic.keyed): a result still
    // there after a keystroke keeps its row.
    readonly property var resultRows: Results.keyed(results)

    onWantedChanged: {
        if (wanted) {
            // Opened with something typed already (IPC `launcher search`),
            // or empty as always.
            const typed = typeof PanelService.args.query === "string" ? PanelService.args.query : ""
            if (searchField) searchField.text = typed
            query = typed
            category = "All"
            selectedIndex = 0
            // No emoji list here: it is read when ":" asks for it (the emoji
            // mode's search loads it), not on every open. Read on open, a
            // session that never searched an emoji held 172 KB of it parsed
            // into 2-3 MB of objects; the first ":" result may come a frame
            // later instead.
        }
    }
    onResultsChanged: selectedIndex = Math.min(selectedIndex, Math.max(0, results.length - 1))
    // What the open's queries read (recent files, VS Code's folders,
    // conversions) is not kept while the launcher is shut.
    onShownChanged: if (!shown) LauncherService.launcherClosed()

    function run(alternate) {
        const entry = results[selectedIndex]
        if (!entry) return
        PanelService.close("launcher")
        if (alternate && entry.alternate) entry.alternate()
        else entry.run()
    }

    // The search field's keys (SimpleLauncher).
    function handleKey(event) {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0
        event.accepted = true
        if (event.key === Qt.Key_Down && ctrl) root.cycleCategory(1)
        else if (event.key === Qt.Key_Up && ctrl) root.cycleCategory(-1)
        else if (event.key === Qt.Key_Down) root.move(1)
        else if (event.key === Qt.Key_Up) root.move(-1)
        else if (event.key === Qt.Key_PageDown) root.move(8)
        else if (event.key === Qt.Key_PageUp) root.move(-8)
        else if (event.key === Qt.Key_Home && ctrl) root.selectedIndex = 0
        else if (event.key === Qt.Key_End && ctrl) root.selectedIndex = Math.max(0, root.results.length - 1)
        else if (event.key === Qt.Key_Tab) root.cycleMode(1)
        else if (event.key === Qt.Key_Backtab) root.cycleMode(-1)
        else if (event.key === Qt.Key_P && ctrl) root.togglePin()
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.run(ctrl)
        else event.accepted = false
    }

    function move(delta) {
        if (!results.length) return
        selectedIndex = Math.max(0, Math.min(results.length - 1, selectedIndex + delta))
    }

    function cycleCategory(step) {
        const list = LauncherService.availableCategories
        const index = Math.max(0, list.findIndex(item => item.name === category))
        category = list[(index + step + list.length) % list.length].name
        selectedIndex = 0
    }

    function togglePin() {
        const entry = results[selectedIndex]
        if (entry && entry.appId) pin(entry.appId)
    }

    // Pinning one more than the limit is refused (Pinned.toggle). The
    // arranged style's result rows said so for a moment; the list marks a
    // pinned app only (round 26).
    function pin(appId) {
        if (!appId || LauncherService.pinRefused(appId)) return
        LauncherService.togglePin(appId)
    }

    function cycleMode(step) {
        const modes = LauncherService.modes
        const index = modes.indexOf(mode)
        // "$ command" is not in the ring: Tab goes to its first mode,
        // Shift+Tab to its last.
        const next = index < 0 ? modes[step > 0 ? 0 : modes.length - 1]
            : modes[(index + step + modes.length) % modes.length]
        const rest = mode.prefix.length ? query.slice(1) : query
        if (searchField) searchField.text = next.prefix + rest
    }

    SimpleLauncher {
        id: simple
        launcher: root
        width: parent.width
    }
    placeHeight: simple.fullHeight + Metrics.panelPadding * 2
}
