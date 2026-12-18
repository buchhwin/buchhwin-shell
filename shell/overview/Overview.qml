import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets as QsWidgets
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/overview/OverviewLogic.js" as Logic
import "../../services/model/KeyedLogic.js" as Keyed
import "../../services/wallpaper/WallpaperLogic.js" as WallpaperLogic
import "SelectionLogic.js" as Selection

// Super+W: workspaces with live window previews. Type to filter, arrows to select a window
// or a workspace, Enter to focus or switch to it, Delete to close a window; click a
// workspace to switch to it, drag a window onto another workspace to move it there.
// A card as big as the workspaces it shows, out of the notch where the panels come out of
// it (NotchService.centrePlacement) and in the middle of the screen otherwise.
// Alt+Tab is deliberately *not* on ShellPanel (see Switcher.qml): it has to let go of the
// keyboard itself, or the Alt release never reaches the window underneath.
ShellPanel {
    id: window
    panelId: "overview"
    placement: NotchService.centrePlacement(screen ? screen.name : "")
    keyForward: search
    // As wide as its widest row and as tall as its rows; ShellPanel caps
    // both at the screen, and the rows scroll inside what is left.
    cardWidth: Math.max(Metrics.overviewSearchWidth, rowsWidth) + Metrics.panelPadding * 2
    cardHeight: content.implicitHeight + Metrics.panelPadding * 2
    // Grown to its size: the previews are taken then, not while the card grows out of the
    // notch, where a capture per window cost a frame or two.
    readonly property bool settledOpen: shown && openProgress >= 1
    property var workspaces: []
    // The monitors as `hyprctl` last described them, for the grouping.
    property var monitors: []
    readonly property var groups: Logic.groups(workspaces, monitors)
    // What the keys walk: the windows and, while nothing is typed, the
    // workspace cards (SelectionLogic.stops). `selected` is an index into
    // them and `selectedKey` the stop it is on, so the selection stays on a
    // window or a card while the list changes around it.
    readonly property var stops: Selection.stops(groups, search.text, liveTitles)
    // The windows' titles as they are now, while a search is typed: the batch's are from its
    // last read, and a title changing (a page loading) reads nothing again.
    readonly property var liveTitles: {
        const result = {}
        if (!wanted || !search.text.trim().length) return result
        for (const toplevel of Hyprland.toplevels.values)
            result[Logic.normalizeAddress(toplevel.address)] = String(toplevel.title || "")
        return result
    }
    property int selected: 0
    property string selectedKey: ""
    // Until a key moves the selection, it is on the window in front (the
    // focused monitor's, SelectionLogic.openingIndex), and on a search's first
    // match while one is typed: Enter then focuses that one.
    property bool navigated: false
    readonly property var selectedStop: stops.length ? stops[Selection.clamp(selected, stops.length)] : null
    readonly property var selectedWindow: selectedStop && selectedStop.kind === "window" ? selectedStop.window : null
    // The accent as text and outline: the card is a panel, so the panels'
    // accent ink.
    readonly property color accentInk: Colors.accentForeground
    // **One row per monitor.** A monitor's "New workspace" card belongs beside its
    // workspaces, so the widest row decides the column count and every row lines up with
    // it.
    // The cards shrink to fit rather than wrapping - down to `overviewCardMinWidth`, below
    // which a preview shows nothing at all and wrapping is the lesser evil.
    readonly property int widestRow: groups.reduce(
        (most, group) => Math.max(most, group.workspaces.length + (group.newCard ? 1 : 0)), 1)
    // The room the rows have: the screen less its margins and the card's padding (the whole
    // screen made the count one too high, and the last card wrapped).
    readonly property real cardsRoom: Math.max(0, screenW - Metrics.screenMargin * 2 - Metrics.panelPadding * 2)
    // The row with the most workspaces, without its plus, and whether any
    // row has one: the plus is a narrow tile (`plusWidth`), not a card.
    readonly property int widestCards: Math.max(1, Math.min(columns, groups.reduce((most, group) => Math.max(most, group.workspaces.length), 1)))
    readonly property bool anyNewCard: groups.some(group => !!group.newCard)
    readonly property real plusWidth: Metrics.controlHeight * 2
    // The plus is in sight beside a row that fits; a longer row scrolls it in.
    readonly property bool overflowing: groups.some(group => group.workspaces.length > columns)
    readonly property real plusRoom: anyNewCard && !overflowing ? Metrics.spaceXl + plusWidth : 0
    readonly property real rowsWidth: widestCards * (workspaceWidth + Metrics.spaceXl) - Metrics.spaceXl + plusRoom
    // Four cards in sight at most (Metrics.overviewColumns); a row with more
    // is walked along (rowFlick).
    readonly property int columns: Math.max(1, Math.min(widestRow, Metrics.overviewColumns,
        Math.floor((cardsRoom + Metrics.spaceXl) / (Metrics.overviewCardMinWidth + Metrics.spaceXl))))
    // Not `cardWidth`: that is the panel's own width. This is one workspace card inside it,
    // with room left for the plus beside a row that fits.
    readonly property real workspaceWidth: Math.min(Metrics.overviewCardWidth,
        (cardsRoom - plusRoom - Metrics.spaceXl * (columns - 1)) / columns)

    // The hyprctl batch carries all the overview draws; Quickshell's toplevels (the previews'
    // captures) follow the events by themselves, so no refreshToplevels (only lastIpcObject,
    // which nothing here reads, needs one).
    function refresh() {
        if (!loadProc.running) loadProc.running = true
    }
    function dispatch(command) {
        HyprCompat.dispatch(command)
        refreshTimer.restart()
    }
    // Dispatched after the overlay released keyboard focus; otherwise
    // Hyprland hands focus back to the previous window.
    property var pendingDispatch: null
    function afterClose(command) {
        pendingDispatch = command
        PanelService.close("overview")
        pendingTimer.restart()
    }
    function focusWindow(entry) {
        if (entry) afterClose(HyprCompat.commands.focusWindow(entry.address))
    }
    function select(index) {
        selected = Selection.clamp(index, stops.length)
        selectedKey = stops.length ? stops[selected].key : ""
        navigated = true
    }
    // Enter: a window is focused, a workspace (or the new one) switched to.
    function activate(stop) {
        if (!stop) return
        if (stop.kind === "window") focusWindow(stop.window)
        else afterClose(HyprCompat.commands.workspace(stop.workspace))
    }
    // Delete: a window is closed.
    function remove(stop) {
        if (stop && stop.kind === "window") dispatch(HyprCompat.commands.closeWindow(stop.window.address))
    }
    onWantedChanged: {
        if (!wanted) return
        search.text = ""
        navigated = false
        selected = Selection.openingIndex(stops, groups)
        selectedKey = stops.length ? stops[selected].key : ""
        refresh()
    }
    onStopsChanged: {
        // While a search is typed: its first match.
        selected = navigated ? Selection.indexOf(stops, selectedKey, selected)
            : Selection.openingIndex(stops, search.text.trim().length ? null : groups)
        selectedKey = stops.length ? stops[selected].key : ""
    }

    Timer { id: refreshTimer; interval: Animations.overviewRefresh; onTriggered: window.refresh() }
    Timer {
        id: pendingTimer
        interval: Animations.overviewDispatchDelay
        onTriggered: if (window.pendingDispatch) { HyprCompat.dispatch(window.pendingDispatch); window.pendingDispatch = null }
    }

    // One `hyprctl --batch` for the three answers: a shell and three hyprctl were ~35 ms of
    // CPU on every open and every event while open. A Hyprland whose batch answer is JSON but
    // not three documents gets the shell from then on, rather than an empty overview; an
    // error or empty answer (Hyprland busy or reloading) gets it for the next load only.
    property bool batchRefused: false
    property bool shellOnce: false
    Process {
        id: loadProc
        stderr: ErrorLog { label: "Overview.loadProc" }
        command: window.batchRefused || window.shellOnce
            ? ["sh", "-c", "printf '{\"clients\":'; hyprctl -j clients; printf ',\"monitors\":'; hyprctl -j monitors; printf ',\"workspaces\":'; hyprctl -j workspaces; printf '}'"]
            : ["hyprctl", "-j", "--batch", "clients; monitors; workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                let data = null
                if (window.shellOnce) window.shellOnce = false
                else if (!window.batchRefused) {
                    data = Logic.parseBatch(text, ["clients", "monitors", "workspaces"])
                    if (!data) {
                        if (Logic.batchIsJson(text)) window.batchRefused = true
                        else window.shellOnce = true
                        refreshTimer.restart()
                        return
                    }
                }
                try {
                    if (!data) data = JSON.parse(text)
                    const monitors = data.monitors || []
                    const workspaces = Logic.build(data.clients, data.monitors, data.workspaces)
                    // Only when something changed: a plain array assigned again rebuilds
                    // every card and preview, and most event answers are the same answer.
                    // Unchanged workspaces and windows are handed on as the same objects,
                    // which the keyed models need to match them
                    // (services/model/KeyedLogic.js).
                    if (JSON.stringify(monitors) !== JSON.stringify(window.monitors)) window.monitors = monitors
                    if (JSON.stringify(workspaces) !== JSON.stringify(window.workspaces))
                        window.workspaces = Keyed.keep(window.workspaces, workspaces, "id", { windows: "address" })
                } catch (error) {
                    window.monitors = []
                    window.workspaces = []
                }
            }
        }
    }

    Connections {
        target: Hyprland
        enabled: window.wanted
        function onRawEvent(event) {
            if (["openwindow", "closewindow", "movewindow", "movewindowv2", "workspace", "workspacev2", "createworkspacev2", "destroyworkspacev2",
                                  "moveworkspace", "moveworkspacev2", "monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2"].indexOf(event.name) >= 0)
                refreshTimer.restart()
        }
    }

    ColumnLayout {
        id: content
        // The panel gives the content its settled size; with five or more
        // workspaces the cards scroll inside the free height while the search
        // field and the hint line stay put.
        anchors.fill: parent
        spacing: Metrics.spaceXl

        ShellTextField {
            focusOnTab: false
            id: search
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Metrics.overviewSearchWidth
            icon: Icons.search
            accessibleName: "Search windows"
            // The picker's plain field: no fill and no outline on the card, and no focus
            // ring on the one field that holds the keys while the overview is open.
            color: "transparent"
            border.color: "transparent"
            focusOutline: false
            onAccepted: window.activate(window.selectedStop)
            onEscapePressed: if (!text.length) PanelService.close("overview")
            // Left and Right walk every stop in order; Up and Down go to the
            // card a line above or below, the next monitor's row included
            // (SelectionLogic.vertical).
            Keys.onLeftPressed: event => { if (text.length) { event.accepted = false; return } window.select(Selection.step(window.selected, -1, window.stops.length)) }
            Keys.onRightPressed: event => { if (text.length) { event.accepted = false; return } window.select(Selection.step(window.selected, 1, window.stops.length)) }
            Keys.onUpPressed: window.select(Selection.vertical(window.stops, window.selected, -1))
            Keys.onDownPressed: window.select(Selection.vertical(window.stops, window.selected, 1))
            onDeleteOnEmpty: window.remove(window.selectedStop)
        }

        // A search that matches nothing shows no cards: with a query the question is about
        // windows, and empty cards read as a broken overview. Without one the cards stay,
        // since switching to an empty workspace is a thing to do.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: Metrics.iconXl * 3
            visible: search.text.length > 0 && window.stops.length === 0
            spacing: Metrics.spaceSm

            Item { Layout.fillHeight: true }
            ShellIcon {
                Layout.alignment: Qt.AlignHCenter
                glyph: Icons.search
                size: Metrics.iconXl
                color: Colors.mutedText
            }
            Item { Layout.fillHeight: true }
        }

        Flickable {
            id: cardsFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: cards.implicitHeight
            visible: !(search.text.length > 0 && window.stops.length === 0)
            contentHeight: cards.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollFeel { view: cardsFlick }

            // One row per monitor, in the order the Displays page numbers them; the focused
            // one is marked, not moved (OverviewLogic.groups).
            Column {
                id: cards
                x: Math.max(0, (cardsFlick.width - width) / 2)
                width: Math.min(content.width, window.rowsWidth)
                spacing: Metrics.spaceXl

                // Cards (with a rounded image each) only while shown.
                // Keyed models all the way down (monitor, workspace id, window address):
                // only what came or went is built, the rest gets its new modelData in place
                // - plain arrays rebuilt every card and restarted every capture.
                Repeater {
                    model: ScriptModel { values: window.shown ? window.groups : []; objectProp: "monitor" }

                    ColumnLayout {
                        id: row
                        required property var modelData
                        width: cards.width
                        spacing: Metrics.spaceSm

                        // Only worth a heading when there is more than one
                        // screen to tell apart: a screen's glyph and its
                        // number, as Settings > Displays numbers them.
                        Row {
                            visible: window.groups.length > 1 && row.modelData.monitor.length > 0
                            spacing: Metrics.spaceXs
                            ShellIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                glyph: Icons.monitor
                                size: Metrics.iconSm
                                color: row.modelData.focused ? window.accentInk : Colors.mutedText
                            }
                            ShellText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(row.modelData.number)
                                role: "label"
                                color: row.modelData.focused ? window.accentInk : Colors.mutedText
                            }
                        }

                        // One line per monitor, four workspaces of it in sight
                        // (`columns`): a row with more is walked - the wheel over
                        // it, or the keys, whose selection is brought into sight.
                        // Not dragged: a drag here is a window's thumbnail on its
                        // way to another card.
                        Flickable {
                            id: rowFlick
                            Layout.fillWidth: true
                            Layout.preferredHeight: rowLine.implicitHeight
                            contentWidth: rowLine.implicitWidth
                            contentHeight: rowLine.implicitHeight
                            clip: contentWidth > width
                            interactive: false
                            boundsBehavior: Flickable.StopAtBounds
                            readonly property real reach: Math.max(0, contentWidth - width)
                            Behavior on contentX {
                                enabled: Animations.motionEnabled
                                NumberAnimation { duration: Animations.move(Animations.control); easing.type: Animations.easing }
                            }
                            // Before the row has its width every card is out of
                            // sight: the reveal waits for it (`waiting`).
                            property Item waiting: null
                            onWidthChanged: if (width > 0 && waiting) { const item = waiting; waiting = null; reveal(item) }
                            function reveal(item) {
                                if (!item) return
                                if (width <= 0) { waiting = item; return }
                                if (reach <= 0) return
                                if (item.x < contentX) contentX = Math.max(0, item.x)
                                else if (item.x + item.width > contentX + width) contentX = Math.min(reach, item.x + item.width - width)
                            }
                            // A notch of the wheel is a card, in either direction of
                            // the wheel; a row that fits hands the wheel on. A
                            // MouseArea under the cards, as ScrollFeel is under a
                            // list's rows: a WheelHandler here was never asked.
                            MouseArea {
                                parent: rowFlick.contentItem
                                x: rowFlick.contentX
                                width: rowFlick.width
                                height: rowFlick.height
                                z: -1
                                acceptedButtons: Qt.NoButton
                                onWheel: event => {
                                    if (rowFlick.reach <= 0) { event.accepted = false; return }
                                    const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
                                    const step = (window.workspaceWidth + Metrics.spaceXl) * delta / 120
                                    rowFlick.contentX = Math.max(0, Math.min(rowFlick.reach, rowFlick.contentX - step))
                                    event.accepted = true
                                }
                            }
                        Row {
                            id: rowLine
                            spacing: Metrics.spaceXl

                            Repeater {
                                // The row's "New workspace" card last, with
                                // the number its row offers (OverviewLogic.groups:
                                // its own block's next free one, or without
                                // blocks the focused row only).
                                model: ScriptModel {
                                    objectProp: "id"
                                    values: row.modelData.workspaces.concat(row.modelData.newCard ? [row.modelData.newCard] : [])
                                }

                            ColumnLayout {
                                id: card
                                required property var modelData
                                required property int index
                                // In one after another as the overview opens.
                                transform: Entrance { item: card; index: card.index; since: window.openedAt || 0; limit: window.columns * 2 }
                                readonly property bool placeholder: modelData.placeholder === true
                                // Where the keys are - on this card or on a window
                                // of it - and the workspace in use: brought into
                                // sight in a row that scrolls.
                                readonly property bool holdsSelection: !!window.selectedStop && window.selectedStop.row >= 0
                                    && window.selectedStop.workspace === modelData.id && window.navigated
                                onHoldsSelectionChanged: if (holdsSelection) rowFlick.reveal(card)
                                Component.onCompleted: if (active) Qt.callLater(() => { if (rowFlick && card) rowFlick.reveal(card) })
                                // A reopen keeps the cards and changes `active` in place.
                                readonly property bool active: modelData.active === true
                                onActiveChanged: if (active) rowFlick.reveal(card)
                                readonly property bool dropHover: drop.containsDrag
                                // The keys' selection on the card itself (an
                                // empty workspace, or past its windows).
                                readonly property bool isSelected: !!window.selectedStop && window.selectedStop.kind !== "window"
                                    && window.selectedStop.key === (placeholder ? "n:" + row.modelData.monitor : "c:" + modelData.id)
                                width: placeholder ? window.plusWidth : window.workspaceWidth
                                spacing: Metrics.spaceSm

                                RowLayout {
                                    Layout.fillWidth: true
                                    ShellText {
                                        // `label` and not `name`: with a block
                                        // per monitor the compositor's id can
                                        // be 23 while the card is that
                                        // monitor's third.
                                        text: card.placeholder ? "" : String(card.modelData.label)
                                        color: card.modelData.active ? window.accentInk : Colors.text
                                    }
                                    Item { Layout.fillWidth: true }
                                }

                                // The frame and, around it, the keys' selection: the shared
                                // ring with its gap (FocusRing), outside the frame, which
                                // clips.
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: (card.placeholder ? window.workspaceWidth : width) * card.modelData.aspect
                                    FocusRing { active: card.isSelected; controlRadius: frame.radius }
                                    Rectangle {
                                        id: frame
                                        anchors.fill: parent
                                        radius: Metrics.radiusCard
                                        color: card.dropHover ? Colors.accentSoft : Colors.panelFor("overview")
                                        // The active workspace and a drop
                                        // target wear the accent; the keys'
                                        // selection is the ring around it.
                                        border.width: card.modelData.active || card.dropHover ? Metrics.focusBorderWidth : Metrics.borderWidth
                                        border.color: card.modelData.active || card.dropHover ? window.accentInk : Colors.panelBorder
                                        clip: true

                                        // The wallpaper of the monitor this workspace is
                                        // on, behind the windows, so an empty workspace
                                        // does not read as a black screen.
                                        // `RoundedImage`, not `Image`: a Rectangle does not
                                        // clip its children to its radius, whatever `clip`
                                        // says, so a plain Image's square corners stuck
                                        // out. RoundedImage masks instead.
                                        RoundedImage {
                                            anchors.fill: parent
                                            // Inside the border rather than under it, so
                                            // the accent ring of the active workspace stays
                                            // a ring.
                                            anchors.margins: frame.border.width
                                            visible: !card.placeholder && status === Image.Ready
                                            // The picker's thumbnail where there is one: Qt
                                            // cannot decode a PNG at a reduced size, so
                                            // `sourceWidth` alone cost 160-180 ms and ~90
                                            // MB per card for a 6000 px wallpaper. The
                                            // thumbnails are 520 wide, enough for 480. An
                                            // image outside the folder has none and is read
                                            // as an encoded url (a "#" or "?" in its name
                                            // would read as a fragment or a query).
                                            source: card.placeholder ? ""
                                                : WallpaperService.thumbFor(WallpaperService.currentFor(card.modelData.monitor))
                                                  || WallpaperLogic.folderUrl(WallpaperService.currentFor(card.modelData.monitor))
                                            // Concentric with the card: the same radius
                                            // less the border it sits inside.
                                            radius: Metrics.radiusCard - frame.border.width
                                            // A card is a few hundred pixels wide and there
                                            // is one per workspace; decoding a 5120-wide
                                            // photograph that many times over is not worth
                                            // the sharpness nobody can see at this size.
                                            sourceWidth: Metrics.overviewCardSourceWidth
                                            // The windows sit above it; dimmed, so the
                                            // card's labels stay legible over it.
                                            opacity: Effects.overviewWallpaperOpacity
                                        }

                                        ShellIcon {
                                            anchors.centerIn: parent
                                            visible: card.placeholder
                                            glyph: Icons.add
                                            size: Metrics.iconXl
                                            color: Colors.mutedText
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: window.afterClose(HyprCompat.commands.workspace(card.modelData.id))
                                        }

                                        DropArea {
                                            id: drop
                                            anchors.fill: parent
                                            keys: ["buchhwin-window"]
                                            onDropped: drag => {
                                                if (drag.source.workspaceId !== card.modelData.id) {
                                                    window.dispatch(HyprCompat.commands.moveWindowSilent(card.modelData.id, drag.source.address))
                                                    drag.source.sent = true
                                                }
                                                drag.acceptProposedAction()
                                            }
                                        }

                                        Repeater {
                                            // Every window, with the ones the search rules
                                            // out hidden rather than filtered away: a
                                            // filtered array is a new model on every
                                            // keystroke, which threw the previews away and
                                            // captured them again. A hidden thumb keeps its
                                            // place - it is positioned from its own
                                            // window's geometry.
                                            model: ScriptModel { values: card.modelData.windows; objectProp: "address" }

                                            Rectangle {
                                                id: thumb
                                                required property var modelData
                                                visible: Logic.matches(modelData, search.text, window.liveTitles) && !sent
                                                readonly property string address: modelData.address
                                                readonly property int workspaceId: card.modelData.id
                                                // Dropped on another workspace: gone from
                                                // this card until the overview reads the
                                                // windows again, instead of springing back
                                                // home for the moment that takes. Back after
                                                // a while if the move never happened.
                                                property bool sent: false
                                                readonly property bool dragging: dragArea.drag.active
                                                readonly property bool isSelected: !!window.selectedWindow && window.selectedWindow.address === modelData.address
                                                // Kept through the close fade, not only
                                                // while wanted: without a source the
                                                // capture drops its frame at once and the
                                                // preview turns into the window glyph
                                                // mid-fade. `live` stops at the close, so
                                                // the last frame stays; the cards let every
                                                // capture go when the fade ends.
                                                readonly property var toplevel: window.shown ? HyprlandService.toplevelFor(modelData.address) : null
                                                property real homeX: modelData.x * frame.width
                                                property real homeY: modelData.y * frame.height
                                                x: homeX + Metrics.spaceXxs
                                                y: homeY + Metrics.spaceXxs
                                                width: Math.max(Metrics.iconXl, modelData.width * frame.width - Metrics.spaceXxs * 2)
                                                height: Math.max(Metrics.iconXl, modelData.height * frame.height - Metrics.spaceXxs * 2)
                                                z: dragArea.drag.active ? 10 : isSelected ? 2 : 1
                                                // Concentric with the card it sits in, a
                                                // gap of spaceXxs inside its border, so a
                                                // window that fills its workspace has its
                                                // corners right in the card's.
                                                radius: Math.max(0, Metrics.radiusCard - frame.border.width - Metrics.spaceXxs)
                                                color: Colors.surface2
                                                border.width: isSelected || hover.hovered ? Metrics.focusBorderWidth : Metrics.borderWidth
                                                border.color: isSelected ? Colors.accentForeground : hover.hovered ? Colors.borderStrong : Colors.border
                                                clip: true
                                                Drag.active: dragArea.drag.active
                                                Drag.keys: ["buchhwin-window"]
                                                Drag.source: thumb
                                                Drag.hotSpot.x: width / 2
                                                Drag.hotSpot.y: height / 2

                                                // While dragged it lives in `dragLayer`, above
                                                // every card: the card clips its windows, and a
                                                // thumbnail taken to another workspace vanished
                                                // the moment it left its own card. ParentChange
                                                // keeps it where it is on screen; the drag and
                                                // its own setX/setY end the position bindings,
                                                // which `rehome` puts back.
                                                states: State {
                                                    when: thumb.dragging
                                                    ParentChange { target: thumb; parent: dragLayer }
                                                }
                                                function rehome() {
                                                    x = Qt.binding(() => homeX + Metrics.spaceXxs)
                                                    y = Qt.binding(() => homeY + Metrics.spaceXxs)
                                                }
                                                onDraggingChanged: if (!dragging) Qt.callLater(rehome)
                                                Timer {
                                                    interval: Animations.overviewSentTimeout
                                                    running: thumb.sent
                                                    onTriggered: thumb.sent = false
                                                }
                                                Timer {
                                                    id: iconDelay
                                                    property bool passed: false
                                                    interval: Animations.previewIconDelay
                                                    running: true
                                                    onTriggered: passed = true
                                                }

                                                HoverHandler { id: hover }

                                                // The capture and the title bar inside the
                                                // thumbnail's rounding: a Rectangle does
                                                // not clip its children to its radius. The
                                                // inset stays the thin border's, so a hover
                                                // (the thick one) does not resize the
                                                // capture and start it again.
                                                QsWidgets.ClippingRectangle {
                                                    anchors.fill: parent
                                                    anchors.margins: Metrics.borderWidth
                                                    radius: Math.max(0, thumb.radius - Metrics.borderWidth)
                                                    color: "transparent"

                                                    ScreencopyView {
                                                        id: preview
                                                        anchors.fill: parent
                                                        // Its own window only (HyprlandService.captureFor).
                                                        captureSource: thumb.toplevel ? HyprlandService.captureFor(thumb.modelData.address) : null
                                                        // Live only under the pointer: every live
                                                        // view asks the compositor for every frame
                                                        // of its window and redraws the overview
                                                        // (measured nested with three busy
                                                        // windows: 9.4 % CPU all live, 8.0 one
                                                        // live, 0 none). The others are a picture
                                                        // taken as the overview opens, as they
                                                        // come back into sight or the keys choose
                                                        // them. Not for a preview the search
                                                        // hides: its last frame stays.
                                                        live: window.wanted && thumb.visible && hover.hovered
                                                        // Also asked a moment later (Qt.callLater): the overview may be
                                                        // let go meanwhile (PanelService releases a closed lazy panel),
                                                        // and `window` is gone then.
                                                        function snapshot() { if (window && captureSource && window.wanted && window.settledOpen && thumb.visible) captureFrame() }
                                                        onCaptureSourceChanged: Qt.callLater(snapshot)
                                                        Component.onCompleted: Qt.callLater(snapshot)
                                                        Connections {
                                                            target: window
                                                            function onSettledOpenChanged() { if (window.settledOpen) Qt.callLater(preview.snapshot) }
                                                        }
                                                        Connections {
                                                            target: thumb
                                                            function onVisibleChanged() { Qt.callLater(preview.snapshot) }
                                                            function onIsSelectedChanged() { if (thumb.isSelected) Qt.callLater(preview.snapshot) }
                                                        }
                                                        // Capture at preview size instead of the
                                                        // window's own resolution (the switcher
                                                        // does the same); a wall of full-size
                                                        // captures made the fade-in stutter.
                                                        constraintSize: Qt.size(width, height)
                                                    }

                                                    ShellIcon {
                                                        anchors.centerIn: parent
                                                        visible: !preview.hasContent && iconDelay.passed
                                                        glyph: Icons.window
                                                        size: Metrics.iconLg
                                                        color: Colors.mutedText
                                                    }

                                                    Rectangle {
                                                        anchors.left: parent.left
                                                        anchors.right: parent.right
                                                        anchors.bottom: parent.bottom
                                                        height: label.implicitHeight + Metrics.spaceXs * 2
                                                        visible: thumb.isSelected || hover.hovered
                                                        color: Colors.pill
                                                        ShellText {
                                                            id: label
                                                            anchors.fill: parent
                                                            anchors.margins: Metrics.spaceXs
                                                            text: (thumb.toplevel && thumb.toplevel.title) || thumb.modelData.title || thumb.modelData.appClass
                                                            role: "caption"
                                                            color: Colors.text
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    id: dragArea
                                                    anchors.fill: parent
                                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                                    cursorShape: Qt.PointingHandCursor
                                                    drag.target: thumb
                                                    drag.threshold: Metrics.dragThreshold
                                                    onReleased: {
                                                        if (drag.active) thumb.Drag.drop()
                                                    }
                                                    onClicked: event => {
                                                        if (event.button === Qt.MiddleButton) window.dispatch(HyprCompat.commands.closeWindow(thumb.address))
                                                        else window.focusWindow(thumb.modelData)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            }
                        }
                        }
                    }
                }
            }
        }

    }

    // A window thumbnail being dragged (see `thumb`): above every card and
    // outside the cards' and the flickable's clips.
    Item {
        id: dragLayer
        anchors.fill: content
        z: 1
    }
}
