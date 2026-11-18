import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/LayoutLogic.js" as Logic
import "SnapEngine.js" as Snap
import "EditLogic.js" as EditLogic

// Super+Alt+E layout editor for every desktop mode. Widgets: add, remove,
// move, scale, group, style, show or hide them, move them between monitors.
// Bar: drag pills between the left, centre and right zone, add, remove and
// set their display. Notch: what it carries, and its presets. Plus undo. Arranging only: every option of the bar, the notch and the dock
// is a row in Settings, and the editor's cards open the page.
//
// Built only while editing: the overlays, both editor panels and the picker
// over every widget type existed on every screen all session long, hidden.
Variants {
    model: LayoutService.editMode ? Quickshell.screens : []

    PanelWindow {
        id: window
        required property var modelData
        screen: modelData
        visible: LayoutService.editMode
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        WlrLayershell.namespace: "buchhwin-layout-editor"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: !LayoutService.editMode ? WlrKeyboardFocus.None
            : PanelService.screen === modelData ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

        // The editor is its own window, so it needs its own tooltip layer: a
        // control finds one by walking up its parents, and ShellPanel's does
        // not reach here.
        ToolTipLayer { id: editorTips; z: 100 }

        FocusScope {
            id: editorRoot
            anchors.fill: parent
            focus: true
            readonly property Item toolTipLayer: editorTips
            property var selection: []
            property var guides: []
            property var rects: ({})
            property bool pickerOpen: false
            property bool gridEnabled: false
            readonly property string screenName: window.modelData.name
            readonly property var selectedItems: selection.map(id => LayoutService.item(id)).filter(Boolean)
            readonly property var primary: selectedItems.length === 1 ? selectedItems[0] : null
            readonly property bool primaryIsGroup: primary !== null && primary.members !== undefined

            // What is edited: the widgets, the desktop mode's surface (the bar
            // or the notch) or the dock - one at a time, so exactly one of the
            // four flags below is true. The widgets show beside the bar and
            // the notch (round 20), so they are a target of their own rather
            // than a desktop mode (LayoutService.editsWidgets).
            readonly property bool dockMode: LayoutService.editTarget === "dock"
            // What the toolbar's target switch shows.
            readonly property string editing: dockMode ? "dock" : LayoutService.editsWidgets ? "widgets" : LayoutService.desktopMode
            // Whether the dock is off, which its segment says: a pick there
            // switches it on (chooseTarget). A bool of its own, so the
            // segments are not rebuilt on every other settings change.
            readonly property bool dockOff: SettingsService.value("dock.enabled") !== true
            // The target switch: the widgets, the bar and the notch - choosing
            // one of the last two switches the desktop mode itself, as
            // Settings' switch does - and the dock beside them, a fourth
            // target whose zones are edited like the bar's. One at a time. An off dock is switched on to be
            // edited: asking to edit it is asking to see it. A pick of the
            // target in use switches nothing, and takes no step.
            // The panels that arrange themselves in place, by the flag that
            // puts each into its arrange mode: a pick closes the editor and
            // opens the panel arranging - the two are Overlay surfaces with
            // the keyboard, never both at once (pitfall 188).
            readonly property var panelTargets: ({ controlCenter: "quickEditing", dashboard: "dashboardEditing", launcher: "launcherEditing" })
            function chooseTarget(value) {
                if (value === editing) return
                if (panelTargets[value] !== undefined) {
                    LayoutService.editMode = false
                    PanelService.open(value)
                    LayoutService[panelTargets[value]] = true
                    return
                }
                selection = []
                selectBar("", -1)
                if (value === "dock") {
                    if (dockOff) SettingsService.set("dock.enabled", true)
                    LayoutService.editTarget = "dock"
                    return
                }
                if (value === "widgets") {
                    LayoutService.editTarget = "widgets"
                    return
                }
                LayoutService.editTarget = "bar"
                if (value !== LayoutService.desktopMode) LayoutService.setDesktopMode(value)
            }
            readonly property bool widgetsMode: LayoutService.editsWidgets
            readonly property bool barMode: LayoutService.barShown && LayoutService.editTarget === "bar"
            // The bar and the dock are both zones of pills; their editing is
            // one piece of code with a target (LayoutService.pill*).
            readonly property bool zonesMode: barMode || dockMode
            readonly property string zoneTarget: dockMode ? "dock" : "bar"
            readonly property var zones: LayoutService.zonesOf(zoneTarget)
            // The order the cards are drawn in, so each one can wiggle at a
            // different point of the cycle.
            function placementIndex(id) { return LayoutService.placementIds(screenName, true).indexOf(id) }
            readonly property bool notchMode: LayoutService.notchShown && LayoutService.editTarget === "bar"

            // Bar editing: the selected pill and, inside it, an item
            // (-1 = the whole pill).
            property string barPill: ""
            property int barItem: -1
            readonly property var barPlace: barPill.length && LayoutService.revision >= 0
                ? LayoutService.pillPlace(zoneTarget, barPill) : null
            // null, never undefined: right after a move the place can be
            // newer than the zones it points into for one evaluation.
            readonly property var barPillEntry: barPlace ? ((zones[barPlace.zone] || [])[barPlace.index] || null) : null
            // Zone new pills go into: the selected pill's, otherwise the centre.
            property string addZone: "center"
            // Picker target: a new pill in `addZone` or the selected pill.
            property bool addToPill: false
            readonly property string barUnit: dockMode || LayoutService.bar.style === "bar" ? "group" : "pill"
            // Where the editor's own panels may start, so the picker and the
            // inspector never cover the bar being edited. The bar is on one
            // edge, so exactly one of these three is pushed in - and `!==
            // "bottom"` used to stand for "top", which was true while those
            // were the only two edges there were: a bar on a *side* covers
            // nothing along the top and was pushing the panels down anyway.
            readonly property string barSide: barMode ? LayoutService.barEdge(screenName) : dockMode ? DockService.position : ""
            // The dock stands beyond a bar on its own edge (Dock.qml
            // `barInset`), so its body begins that much further in.
            readonly property real dockBeyond: dockMode && LayoutService.barShown
                && LayoutService.barEdge(screenName) === DockService.position
                ? Math.max(0, LayoutService.barBottom(screenName)) : 0
            function clearOf(side) {
                if (editorRoot.barSide !== side) return Metrics.spaceXl
                const reach = dockMode ? dockBeyond + DockService.margin + DockService.iconSize + Metrics.dockPadding * 2
                    : LayoutService.barBottom(screenName)
                return Math.max(Metrics.spaceXl, reach + Metrics.spaceLg)
            }
            readonly property real contentBottom: clearOf("bottom")
            readonly property real contentTop: clearOf("top")
            readonly property real contentLeft: clearOf("left")
            readonly property real contentRight: clearOf("right")

            function addToBar(type) {
                if (addToPill && barPlace) {
                    const id = barPill
                    LayoutService.pillAddItem(zoneTarget, id, type, "")
                    const place = LayoutService.pillPlace(zoneTarget, id)
                    selectBar(id, place ? LayoutService.zonesOf(zoneTarget)[place.zone][place.index].items.length - 1 : -1)
                    return
                }
                const created = LayoutService.pillAddId(zoneTarget, addZone, type, "")
                if (created.length) selectBar(created, 0)
            }

            function selectBar(pillId, index) {
                selection = []
                barPill = pillId
                barItem = index
                // The real bar holds the selected pill still while the others
                // lean, so the selection is visible on the bar itself.
                LayoutService.editorSelection = pillId
                if (pillId.length) {
                    const place = LayoutService.pillPlace(zoneTarget, pillId)
                    if (place) addZone = place.zone
                }
            }
            function barPillLabel(pillId) {
                const place = LayoutService.pillPlace(zoneTarget, pillId)
                if (!place) return ""
                return zones[place.zone][place.index].items
                    .map(entry => (WidgetRegistry.type(entry.type) || { label: entry.type }).label).join(" · ")
            }
            function cycleBarSelection(step) {
                const ids = LayoutService.pillIds(zoneTarget)
                if (!ids.length) return
                const index = ids.indexOf(barPill)
                selectBar(ids[(index + step + ids.length) % ids.length], -1)
            }
            // Del removes the selected unit - the pill - exactly as it removes
            // the selected widget. Single items go through the inspector.
            function removeBarSelection() {
                if (!barPillEntry) return
                const id = barPill
                selectBar("", -1)
                LayoutService.pillRemove(zoneTarget, id)
            }
            function cycleBarDisplay() {
                if (!barPillEntry || barItem < 0) return
                const item = barPillEntry.items[barItem]
                const options = WidgetRegistry.pillDisplays(item.type).map(entry => entry.value)
                if (!options.length) return
                LayoutService.pillSetDisplay(zoneTarget, barPill, barItem, options[(options.indexOf(item.display) + 1) % options.length])
            }

            // The keys back to the editor itself, not to the control in it
            // that had them last. Tab reaches the controls in notch mode (the
            // other modes keep Tab for their selection and reach them with
            // Ctrl+Tab, see walkControls), and two things would
            // keep them there: forceActiveFocus() on a focus scope hands focus
            // straight back to that control, and a control that is hidden keeps
            // its focus and its keys - Left on the target switch would go on
            // switching targets in widget mode, where it moves the widget.
            function takeFocus() {
                const chain = []
                let item = editorRoot.Window.activeFocusItem
                while (item && item !== editorRoot) {
                    chain.push(item)
                    item = item.parent
                }
                // Only what lies inside the editor: the window's own root
                // holds focus too, and clearing that would leave no keys at all.
                if (item === editorRoot) chain.forEach(entry => entry.focus = false)
                editorRoot.forceActiveFocus()
            }

            // Created by edit mode itself now, so the change has already
            // happened when this exists.
            Component.onCompleted: if (LayoutService.editMode) {
                PanelService.close()
                PanelService.useFocusedScreen()
                editorRoot.takeFocus()
            }
            Connections {
                target: LayoutService
                function onEditModeChanged() {
                    if (LayoutService.editMode) {
                        PanelService.close()
                        PanelService.useFocusedScreen()
                        editorRoot.takeFocus()
                    } else {
                        editorRoot.selection = []
                        editorRoot.pickerOpen = false
                        editorRoot.barPill = ""
                        editorRoot.barItem = -1
                        // The next editor opens on the desktop mode again.
                        LayoutService.editTarget = "bar"
                    }
                }
                function onRevisionChanged() {
                    editorRoot.selection = editorRoot.selection.filter(id => LayoutService.item(id) !== null)
                    if (editorRoot.barPill.length && !LayoutService.pillPlace(editorRoot.zoneTarget, editorRoot.barPill)) {
                        editorRoot.barPill = ""
                        editorRoot.barItem = -1
                    }
                }
            }

            function select(id, additive) {
                if (additive) {
                    const index = selection.indexOf(id)
                    selection = index >= 0 ? selection.filter(item => item !== id) : selection.concat([id])
                } else if (selection.indexOf(id) < 0) {
                    selection = [id]
                }
            }
            function reportRect(id, x, y, width, height) {
                rects[id] = { x: x, y: y, width: width, height: height }
            }
            function forgetRect(id) { delete rects[id] }
            function otherRects(id) {
                return Object.keys(rects).filter(key => key !== id).map(key => rects[key])
            }
            // One undo step and a write, or neither when the edit changed
            // nothing (EditLogic).
            function change(callback) { EditLogic.change(LayoutService, callback) }
            function removeSelection() {
                if (!selection.length) return
                change(() => LayoutService.removeItems(selection.slice()))
                selection = []
            }

            // Escape steps back, one thing at a time, in every mode; the last
            // step closes the editor. Ctrl+Z and Enter are taken in
            // Keys.onPressed below, before the mode decides anything else.
            Keys.onEscapePressed: {
                // A drag is what Escape cancels first, everywhere: closing the
                // editor out from under a held item would write the drop.
                if (dragRunning()) cancelDrags()
                // A control Tab reached hands the keys back to the editor.
                else if (editorRoot.Window.activeFocusItem !== editorRoot) takeFocus()
                // Only a picker that is on screen: it stays "open" in notch
                // mode, where it is hidden, and the first Escape there used to
                // close it out of sight and do nothing anyone could see.
                else if (pickerOpen && !notchMode) pickerOpen = false
                else if (selection.length) selection = []
                else if (barPill.length) selectBar("", -1)
                else LayoutService.editMode = false
            }
            // Not from a control that has the keys (Ctrl+Tab took them
            // there): what it ignores does not remove what is selected, as
            // Keys.onPressed below has it for every other key. That rule
            // never reached Delete: a key's own handler runs first and takes
            // the key.
            Keys.onDeletePressed: event => {
                if (editorRoot.Window.activeFocusItem !== editorRoot) {
                    event.accepted = false
                    return
                }
                zonesMode ? removeBarSelection() : removeSelection()
            }

            // Every drag the editor can have running: the notch's (its
            // overlay sets arrangeDragging), a pill's (editorDragging) and a
            // widget card's move or resize. Escape ends them, before
            // anything else it does.
            function dragRunning() {
                if (LayoutService.arrangeDragging.length || LayoutService.editorDragging.length) return true
                for (let index = 0; index < cards.count; ++index) {
                    const card = cards.itemAt(index)
                    if (card && (card.dragging || card.resizing)) return true
                }
                return false
            }
            function cancelDrags() {
                if (LayoutService.arrangeDragging.length) notchOverlay.cancelAll()
                barOverlay.cancelDrag()
                for (let index = 0; index < cards.count; ++index) {
                    const card = cards.itemAt(index)
                    if (!card) continue
                    card.cancelDrag()
                    card.cancelResize()
                }
            }
            function cycleSelection(step) {
                const ids = LayoutService.placementIds(screenName, true)
                if (!ids.length) return
                const index = selection.length ? ids.indexOf(selection[selection.length - 1]) : -1
                selection = [ids[(index + step + ids.length) % ids.length]]
            }
            function nudge(dx, dy) {
                if (!primary || !rects[primary.id]) return
                const rect = rects[primary.id]
                const left = Math.max(0, Math.min(width - rect.width, rect.x + dx))
                const top = Math.max(0, Math.min(height - rect.height, rect.y + dy))
                change(() => LayoutService.updateItem(primary.id,
                    Logic.relativePosition(left, top, rect.width, rect.height, width, height)))
            }
            function adjustScale(delta) {
                if (!primary) return
                change(() => LayoutService.updateItem(primary.id, {
                    scale: Math.max(Metrics.widgetScaleMin, Math.min(Metrics.widgetScaleMax, Math.round((primary.scale + delta) * 100) / 100))
                }))
            }
            function cycleStyle() {
                if (!primary) return
                const styles = ["minimal", "capsule", "card"]
                change(() => LayoutService.updateItem(primary.id, { style: styles[(styles.indexOf(primary.style) + 1) % styles.length] }))
            }

            // Bar mode speaks the same keys as widget mode: Tab walks the
            // pills, the arrow keys move the selected one along the bar (a
            // widget moves by pixels, a pill by slots - the bar lays itself
            // out), S cycles the display and Del removes what is selected.
            // Removing one item of a pill is the inspector's job, the way a
            // widget group is edited there too.
            function barKey(event) {
                if (event.key === Qt.Key_Tab) cycleBarSelection(1)
                else if (event.key === Qt.Key_Backtab) cycleBarSelection(-1)
                else if (event.key === Qt.Key_Left) LayoutService.pillMove(zoneTarget, barPill, -1)
                else if (event.key === Qt.Key_Right) LayoutService.pillMove(zoneTarget, barPill, 1)
                else if (event.key === Qt.Key_S) cycleBarDisplay()
                else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) removeBarSelection()
                else return false
                return true
            }

            // The desktop mode can also change from outside the editor
            // (Super+Alt+D), so the selection is cleared on the change itself.
            // The keys come back to the editor too: each mode has its own, and
            // a switch Tab reached in one mode must not keep them in the next.
            Connections {
                target: LayoutService
                function onDesktopModeChanged() {
                    editorRoot.selection = []
                    editorRoot.selectBar("", -1)
                    editorRoot.takeFocus()
                }
            }

            // Into the controls from the selection: the toolbar, the inspector,
            // the picker. Widgets and the bar keep Tab for their selection,
            // which left every control there out of reach of the keyboard;
            // Ctrl+Tab is Qt's way out of a place that keeps Tab for itself.
            // Once a control has the keys, Tab walks on from it (below), and
            // Escape hands them back (Keys.onEscapePressed).
            function walkControls(forward) {
                const next = editorRoot.nextItemInFocusChain(forward)
                if (next && next !== editorRoot) next.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason)
            }

            // Ctrl+Z and Enter mean the same in every mode, A wherever there
            // is a picker; the rest is the mode's. Notch mode has no keys of
            // its own - it is arranged with the pointer, on the notch - so
            // everything else goes on to the window: Tab then walks the option
            // cards and the toolbar, and Escape has its own handler above.
            // A control that has the keys (Ctrl+Tab took them there) keeps
            // them, Ctrl+Z and Enter aside: what it does not take goes on to
            // the window too, so Tab walks the controls instead of the
            // selection, and a letter or an arrow it ignores does not move or
            // remove what is selected.
            Keys.onPressed: event => {
                const ctrl = (event.modifiers & Qt.ControlModifier) !== 0
                const step = (event.modifiers & Qt.ShiftModifier) ? Metrics.gridSize : 1
                const tab = event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab
                const inControl = editorRoot.Window.activeFocusItem !== editorRoot
                event.accepted = true
                if (event.key === Qt.Key_Z && ctrl) LayoutService.undo()
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) LayoutService.editMode = false
                else if (inControl) event.accepted = false
                else if (tab && ctrl && !notchMode) walkControls(event.key === Qt.Key_Tab)
                else if (event.key === Qt.Key_A && !notchMode) pickerOpen = !pickerOpen
                else if (zonesMode) event.accepted = barKey(event)
                else if (notchMode) event.accepted = false
                else if (event.key === Qt.Key_G) gridEnabled = !gridEnabled
                else if (event.key === Qt.Key_Tab) cycleSelection(1)
                else if (event.key === Qt.Key_Backtab) cycleSelection(-1)
                else if (event.key === Qt.Key_Left) nudge(-step, 0)
                else if (event.key === Qt.Key_Right) nudge(step, 0)
                else if (event.key === Qt.Key_Up) nudge(0, -step)
                else if (event.key === Qt.Key_Down) nudge(0, step)
                else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) adjustScale(0.05)
                else if (event.key === Qt.Key_Minus) adjustScale(-0.05)
                else if (event.key === Qt.Key_S) cycleStyle()
                else if (event.key === Qt.Key_H && primary) change(() => LayoutService.updateItem(primary.id, { visible: !primary.visible }))
                else event.accepted = false
            }

            Rectangle { anchors.fill: parent; color: Colors.scrim }

            // Grid
            Repeater {
                model: editorRoot.gridEnabled ? Math.ceil(editorRoot.width / Metrics.gridSize) : 0
                Rectangle { required property int index; x: index * Metrics.gridSize; width: Metrics.guideWidth; height: editorRoot.height; color: Colors.border }
            }
            Repeater {
                model: editorRoot.gridEnabled ? Math.ceil(editorRoot.height / Metrics.gridSize) : 0
                Rectangle { required property int index; y: index * Metrics.gridSize; height: Metrics.guideWidth; width: editorRoot.width; color: Colors.border }
            }

            MouseArea {
                anchors.fill: parent
                onPressed: {
                    editorRoot.takeFocus()
                    editorRoot.selection = []
                    editorRoot.pickerOpen = false
                    editorRoot.selectBar("", -1)
                }
            }

            Repeater {
                id: cards
                model: editorRoot.widgetsMode ? LayoutService.placementIds(editorRoot.screenName, true) : []
                WidgetCard {
                    required property string modelData
                    placementId: modelData
                    editor: editorRoot
                }
            }

            // Desktop mode "Bar", or the dock: frames and drop targets on the
            // real bar or the real dock.
            BarEditOverlay {
                id: barOverlay
                visible: editorRoot.zonesMode
                editor: editorRoot
                target: editorRoot.zoneTarget
                anchors.fill: parent
            }

            // Desktop mode "Notch": the picker and the options below the
            // notch, and the frames and the drop marker on top of it.
            NotchEdit {
                visible: editorRoot.notchMode
                screenName: editorRoot.screenName
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: implicitHeight
                // Down to the hint line over the toolbar; its cards scroll
                // inside that rather than running under it.
                bottomLimit: editHint.y - Metrics.spaceXl
            }
            NotchEditOverlay {
                id: notchOverlay
                visible: editorRoot.notchMode
                editor: editorRoot
                anchors.fill: parent
            }

            Repeater {
                model: editorRoot.guides
                Rectangle {
                    required property var modelData
                    color: Colors.accent
                    x: modelData.orientation === "vertical" ? modelData.position : 0
                    y: modelData.orientation === "horizontal" ? modelData.position : 0
                    width: modelData.orientation === "vertical" ? Metrics.guideWidth : editorRoot.width
                    height: modelData.orientation === "horizontal" ? Metrics.guideWidth : editorRoot.height
                }
            }

            // Toolbar
            Rectangle {
                id: toolbar
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                // Above a bar at the bottom while the bar is edited, and above
                // a dock at the bottom (and a bar under it) while the dock is:
                // its own MouseArea took the clicks of the frames under it.
                anchors.bottomMargin: editorRoot.contentBottom
                width: toolbarRow.implicitWidth + Metrics.spaceMd * 2
                height: toolbarRow.implicitHeight + Metrics.spaceMd * 2
                radius: Metrics.radiusPanel
                color: Colors.panelFor("editor")
                border.width: Metrics.borderWidth
                border.color: Colors.panelBorder
                MouseArea { anchors.fill: parent }

                RowLayout {
                    id: toolbarRow
                    anchors.centerIn: parent
                    spacing: Metrics.spaceSm

                    ShellText { text: "Layout"; role: "title"; Layout.leftMargin: Metrics.spaceSm }
                    ShellText {
                        text: LayoutService.readOnly ? "Read-only" : window.modelData.name
                        role: "small"
                        color: LayoutService.readOnly ? Colors.warning : Colors.mutedText
                        Layout.rightMargin: Metrics.spaceSm
                    }
                    // Tab stops, left to right. Tab gets here where the mode
                    // leaves it free (notch mode); widgets and the bar use it
                    // to walk their own selection and get here with Ctrl+Tab.
                    // What this editor edits, one target at a time
                    // (editorRoot.chooseTarget): the desktop mode's surface,
                    // or the dock. The dock's segment says when a pick there
                    // switches the dock on first.
                    // Hidden since round 20: the editor edits what it was
                        // opened for - the widgets from Super+Alt+E, the dock
                        // or the notch's size from their Settings pages.
                        SegmentedControl {
                        visible: false
                        accessibleName: "What to edit"
                        style: "pill"
                        current: editorRoot.editing
                        options: [{ value: "widgets", label: "Widgets", icon: Icons.arrange },
                                  { value: "pills", label: "Bar", icon: "󰘔" },
                                  { value: "notch", label: "Notch", icon: "󱂩" },
                                  { value: "dock", label: "Dock", icon: Icons.dock,
                                    toolTip: editorRoot.dockOff ? "Switches the dock on to edit it" : "" },
                                  { value: "controlCenter", label: "Control center", icon: Icons.controlCenter,
                                    toolTip: "Opens the control center to arrange its tiles" },
                                  { value: "dashboard", label: "Dashboard", icon: "󰃭",
                                    toolTip: "Opens the dashboard to arrange its cards" },
                                  { value: "launcher", label: "Launcher", icon: Icons.search,
                                    toolTip: "Opens the launcher to arrange its blocks" }]
                        onSelected: value => editorRoot.chooseTarget(value)
                    }
                    ShellButton {
                        visible: !editorRoot.notchMode
                        icon: Icons.add; text: "Add"
                        variant: editorRoot.pickerOpen ? "accent" : "surface"
                        onClicked: editorRoot.pickerOpen = !editorRoot.pickerOpen
                    }
                    ShellButton {
                        visible: editorRoot.widgetsMode
                        icon: Icons.grid
                        variant: editorRoot.gridEnabled ? "accent" : "surface"
                        toolTip: editorRoot.gridEnabled ? "Stop snapping to the grid" : "Snap to the grid"
                        onClicked: editorRoot.gridEnabled = !editorRoot.gridEnabled
                    }
                    ShellButton {
                        icon: Icons.undo
                        enabledState: LayoutService.undoStack.length > 0
                        toolTip: "Undo"
                        onClicked: LayoutService.undo()
                    }
                    ShellButton { text: "Done"; variant: "accent"; onClicked: LayoutService.editMode = false }
                }
            }

            EditorCaption {
                id: editHint
                anchors.horizontalCenter: toolbar.horizontalCenter
                anchors.bottom: toolbar.top
                anchors.bottomMargin: Metrics.spaceSm
                // The toolbar's caption, no wider than the toolbar: the widget
                // line alone is some 1150 px and ran off a small screen on
                // one line. Centred, so a second line sits under the first.
                width: Math.min(toolbar.width, editorRoot.width - Metrics.spaceXl * 2)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                // One sentence for both surfaces: the bar leaves out what only
                // free placement can do rather than saying it differently.
                // The notch's line names keys only, and only keys that do
                // something: what the pointer does there is in the hint under
                // the notch's cards. Its "↑ ↓" read like arrow keys and were
                // the small buttons on the items.
                text: editorRoot.notchMode ? "Tab walks the controls · Ctrl+Z undoes · Enter done · Esc back"
                    : editorRoot.zonesMode ? "Drag or arrow keys · Tab selects · Ctrl+Tab walks the controls · A adds · S changes the look · Del removes · Ctrl+Z undoes · Esc back"
                    : "Drag or arrow keys · Alt disables snapping · Shift+Click multi-selects · Tab selects · Ctrl+Tab walks the controls · A adds · S changes the look · +/− resizes · G grid · Del removes · Ctrl+Z undoes · Esc back"
                role: "small"
            }

            // Widget and bar item picker
            EditorPanel {
                id: picker
                visible: editorRoot.pickerOpen && !editorRoot.notchMode
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: toolbar.top
                anchors.margins: Metrics.spaceXl
                // Clear of the zones while the bar is edited, whichever edge
                // it is on.
                anchors.topMargin: editorRoot.contentTop
                anchors.leftMargin: editorRoot.contentLeft
                width: Metrics.editorSidebarWidth

                title: "Add"
                contentSpacing: Metrics.spaceXs

                ColumnLayout {
                    visible: editorRoot.zonesMode
                    Layout.fillWidth: true
                    Layout.bottomMargin: Metrics.spaceSm
                    spacing: Metrics.spaceXs
                    SectionLabel { text: "Zone" }
                    SegmentedControl {
                        focusOnTab: false
                        Layout.fillWidth: true
                        current: editorRoot.addZone
                        options: [{ value: "left", label: "Left" }, { value: "center", label: "Center" }, { value: "right", label: "Right" }]
                        onSelected: value => { editorRoot.addZone = value; editorRoot.addToPill = false }
                    }
                    SegmentedControl {
                        focusOnTab: false
                        visible: editorRoot.barPill.length > 0
                        Layout.fillWidth: true
                        current: editorRoot.addToPill ? "pill" : "new"
                        options: [{ value: "new", label: "New " + editorRoot.barUnit },
                                  { value: "pill", label: "Selected " + editorRoot.barUnit }]
                        onSelected: value => editorRoot.addToPill = value === "pill"
                    }
                }
                Item { Layout.preferredHeight: editorRoot.zonesMode ? 0 : Metrics.spaceSm }

                Repeater {
                    // The dock's own pieces (its apps, the start button) only
                    // while the dock is edited; first there.
                    model: editorRoot.dockMode
                        ? WidgetRegistry.categories.filter(category => category.dockOnly).concat(
                              WidgetRegistry.categories.filter(category => !category.dockOnly))
                        : WidgetRegistry.categories.filter(category => !category.dockOnly)
                    ColumnLayout {
                        id: pickerCategory
                        required property var modelData
                        // A piece the dock holds once (WidgetRegistry `once`)
                        // is not offered again while it is there; a category
                        // left with nothing goes too.
                        readonly property var entries: WidgetRegistry.typesIn(modelData.id).filter(entry =>
                            !(editorRoot.dockMode && entry.once === true && Logic.dockHasType(LayoutService.dockLayout, entry.name)))
                        visible: entries.length > 0
                        Layout.fillWidth: true
                        spacing: Metrics.spaceXxs
                        SectionLabel { text: modelData.label; Layout.topMargin: Metrics.spaceSm; Layout.leftMargin: Metrics.spaceSm }
                        Repeater {
                            model: pickerCategory.entries
                            ListRow {
                                focusOnTab: false
                                required property var modelData
                                Layout.fillWidth: true
                                compact: true
                                icon: modelData.icon
                                title: modelData.label
                                trailingText: modelData.available ? "" : (modelData.note || "")
                                opacity: modelData.available ? 1 : Effects.disabledOpacity
                                onClicked: {
                                    if (!modelData.available) return
                                    if (editorRoot.zonesMode) {
                                        editorRoot.addToBar(modelData.name)
                                        return
                                    }
                                    editorRoot.change(() => {
                                        const id = LayoutService.addWidget(editorRoot.screenName, modelData.name)
                                        if (id.length) editorRoot.selection = [id]
                                    })
                                }
                            }
                        }
                    }
                }
            }

            // Options of the selected pill (desktop mode "Bar").
            BarInspector {
                editor: editorRoot
                // On the side of the selected pill's zone (the right zone's on
                // the right, the others' on the left, and on the right while
                // the picker takes the left), below the bar or beside it:
                // contentTop, contentLeft and contentRight keep it clear of
                // the bar, so it never covers the pill.
                x: editorRoot.pickerOpen || !editorRoot.barPlace || editorRoot.barPlace.zone === "right"
                    ? editorRoot.width - width - editorRoot.contentRight : editorRoot.contentLeft
                y: Math.max(editorRoot.contentTop, (toolbar.y - height) / 2)
                width: Metrics.editorSidebarWidth
                height: Math.min(implicitHeight, toolbar.y - editorRoot.contentTop - Metrics.spaceXl)
            }

            // Inspector
            EditorPanel {
                id: inspector
                visible: editorRoot.widgetsMode && editorRoot.selectedItems.length > 0
                // Vertically centred on the side away from the selection
                // (SnapEngine.inspectorOnLeft); it used to open on the
                // selected widget's own side, over it. A dragged widget takes
                // it across once it is dropped: the drop changes the stored
                // widget, and selectedRect is read again with it.
                readonly property var selectedRect: editorRoot.primary ? editorRoot.rects[editorRoot.primary.id] || null : null
                readonly property bool onLeft: Snap.inspectorOnLeft(selectedRect, editorRoot.width, editorRoot.pickerOpen)
                x: onLeft ? editorRoot.contentLeft : editorRoot.width - width - editorRoot.contentRight
                y: Math.max(editorRoot.contentTop, (toolbar.y - height) / 2)
                width: Metrics.editorSidebarWidth
                height: Math.min(implicitHeight, toolbar.y - Metrics.spaceXl * 2)

                title: editorRoot.primary === null ? editorRoot.selectedItems.length + " widgets selected" : editorRoot.primaryIsGroup ? "Group" : (WidgetRegistry.type(editorRoot.primary.type) || { label: editorRoot.primary.type }).label

                ColumnLayout {
                    visible: editorRoot.primary !== null
                    Layout.fillWidth: true
                    spacing: Metrics.spaceSm
                    SectionLabel { text: "Style" }
                    SegmentedControl {
                        Layout.fillWidth: true
                        accessibleName: "Style"
                        current: editorRoot.primary ? editorRoot.primary.style : "minimal"
                        options: [{ value: "minimal", label: "Minimal" }, { value: "capsule", label: "Capsule" }, { value: "card", label: "Card" }]
                        onSelected: value => editorRoot.change(() => LayoutService.updateItem(editorRoot.primary.id, { style: value }))
                    }
                }

                ColumnLayout {
                    visible: editorRoot.primary !== null && !editorRoot.primaryIsGroup
                        && (WidgetRegistry.type(editorRoot.primary.type) || { sizes: [] }).sizes.length > 1
                    Layout.fillWidth: true
                    spacing: Metrics.spaceSm
                    SectionLabel { text: "Size" }
                    SegmentedControl {
                        Layout.fillWidth: true
                        accessibleName: "Size"
                        current: editorRoot.primary && editorRoot.primary.size ? editorRoot.primary.size : "small"
                        options: (editorRoot.primary && WidgetRegistry.type(editorRoot.primary.type) ? WidgetRegistry.type(editorRoot.primary.type).sizes : [])
                            .map(size => ({ value: size, label: size === "small" ? "Small" : size === "medium" ? "Medium" : "Large" }))
                        onSelected: value => editorRoot.change(() => LayoutService.updateItem(editorRoot.primary.id, { size: value }))
                    }
                }

                ColumnLayout {
                    visible: editorRoot.primary !== null
                    Layout.fillWidth: true
                    spacing: Metrics.spaceSm
                    // Live while the slider is held (LayoutService.previewScale),
                    // stored on release; or typed in percent and Enter.
                    function storeScale(value) {
                        const scale = Math.max(Metrics.widgetScaleMin, Math.min(Metrics.widgetScaleMax, Math.round(value * 100) / 100))
                        LayoutService.previewScale = { id: "", scale: 1 }
                        editorRoot.change(() => LayoutService.updateItem(editorRoot.primary.id, { scale: scale }))
                    }
                    RowLayout {
                        SectionLabel { text: "Scale" }
                        Item { Layout.fillWidth: true }
                        ShellTextField {
                            id: scaleField
                            Layout.preferredWidth: Metrics.editorScaleField
                            focusOnTab: false
                            accessibleName: "Scale in percent"
                            text: editorRoot.primary ? String(Math.round((LayoutService.previewScale.id === editorRoot.primary.id
                                ? LayoutService.previewScale.scale : editorRoot.primary.scale) * 100)) : ""
                            onAccepted: {
                                const percent = parseFloat(text)
                                if (editorRoot.primary && isFinite(percent)) parent.parent.storeScale(percent / 100)
                            }
                        }
                        ShellText { text: "%"; role: "small"; muted: true }
                    }
                    ShellSlider {
                        Layout.fillWidth: true
                        from: Metrics.widgetScaleMin
                        to: Metrics.widgetScaleMax
                        value: editorRoot.primary ? editorRoot.primary.scale : 1
                        onMoved: value => { if (editorRoot.primary) LayoutService.previewScale = { id: editorRoot.primary.id, scale: value } }
                        onReleased: value => parent.storeScale(value)
                    }
                }

                RowLayout {
                    visible: editorRoot.primary !== null
                    Layout.fillWidth: true
                    ShellText { text: "Visible"; Layout.fillWidth: true }
                    ShellToggle {
                        checked: editorRoot.primary ? editorRoot.primary.visible : true
                        onToggled: value => editorRoot.change(() => LayoutService.updateItem(editorRoot.primary.id, { visible: value }))
                    }
                }

                ColumnLayout {
                    visible: editorRoot.primary !== null && Quickshell.screens.length > 1
                    Layout.fillWidth: true
                    spacing: Metrics.spaceSm
                    SectionLabel { text: "Display" }
                    Repeater {
                        model: Quickshell.screens.filter(screen => screen.name !== editorRoot.screenName)
                        ShellButton {
                            required property var modelData
                            Layout.fillWidth: true
                            icon: Icons.monitor
                            text: "Move to " + modelData.name
                            onClicked: {
                                const id = editorRoot.primary.id
                                editorRoot.change(() => LayoutService.moveToScreen(id, modelData.name))
                                editorRoot.selection = []
                            }
                        }
                    }
                }

                ColumnLayout {
                    visible: editorRoot.primaryIsGroup
                    Layout.fillWidth: true
                    spacing: Metrics.spaceXs
                    SectionLabel { text: "Order" }
                    Repeater {
                        model: editorRoot.primaryIsGroup ? LayoutService.members(editorRoot.primary.id) : []
                        ListRow {
                            focusOnTab: false
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            compact: true
                            // The buttons beside it move it; the row itself
                            // does nothing on a click.
                            interactive: false
                            icon: (WidgetRegistry.type(modelData.type) || { icon: "" }).icon
                            title: (WidgetRegistry.type(modelData.type) || { label: modelData.type }).label
                            RowLayout {
                                spacing: Metrics.spaceXxs
                                ShellButton { toolTip: "Move left in the group"; icon: Icons.back; compact: true; variant: "ghost"; focusOnTab: true
                                    onClicked: editorRoot.change(() => LayoutService.moveMember(editorRoot.primary.id, modelData.id, -1)) }
                                ShellButton { toolTip: "Move right in the group"; icon: Icons.forward; compact: true; variant: "ghost"; focusOnTab: true
                                    onClicked: editorRoot.change(() => LayoutService.moveMember(editorRoot.primary.id, modelData.id, 1)) }
                            }
                        }
                    }
                }

                ShellButton {
                    visible: editorRoot.selectedItems.length > 1 && editorRoot.selectedItems.every(entry => entry.members === undefined)
                    Layout.fillWidth: true
                    icon: Icons.group
                    text: "Group"
                    onClicked: editorRoot.change(() => {
                        const id = LayoutService.groupItems(editorRoot.selection)
                        if (id.length) editorRoot.selection = [id]
                    })
                }
                ShellButton {
                    visible: editorRoot.primaryIsGroup
                    Layout.fillWidth: true
                    icon: Icons.ungroup
                    text: "Ungroup"
                    onClicked: {
                        const id = editorRoot.primary.id
                        editorRoot.change(() => LayoutService.ungroup(id))
                        editorRoot.selection = []
                    }
                }
                ShellButton {
                    Layout.fillWidth: true
                    icon: Icons.remove
                    text: "Remove"
                    variant: "danger"
                    onClicked: editorRoot.removeSelection()
                }
            }
        }
    }
}
