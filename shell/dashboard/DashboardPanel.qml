import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import qs.shell.editor
import "../../services/arrange/ArrangeLogic.js" as Arrange
import "../../services/dashboard/DashboardLogic.js" as Dash
import "../../services/arrange/FitLogic.js" as Fit
import "../../services/appearance/TimeFormat.js" as TimeFormat
import "../../services/appearance/DateFormat.js" as DateFormat
import "../../services/notch/NotchLogic.js" as NotchLogic

// The dashboard (Super+K or a click on the clock): the stored cards, the month alone unless
// layout.json says more, with the day pane at the card's left (DayPane): the chosen day's
// events and the event form, today's on every open. Events come from the KDE calendars.
ShellPanel {
    id: root
    keyNavigation: true
    readonly property CalendarDemand calendarDemand: CalendarDemand { active: root.shown }
    panelId: "dashboard"
    placement: "top-right"
    // The header's time is the notch's one clock (ShellPanel.clockItem), as the control
    // center's and the session menu's: it flies in out of the notch, the band or the panel
    // before, and a click on it sends the dashboard back where it came from, the time
    // flying home with it.
    clockItem: headerClock
    // The dashboard is a fixed grid of the stored cards, as many columns wide as its widest
    // card (one for the month). Its height follows the cards, or the day pane where that is
    // taller.
    readonly property int cardColumns: Math.max(1, Math.min(Metrics.dashboardGridColumns,
        Math.max.apply(null, [1].concat(LayoutService.dashboardItems.map(item => item.w)))))
    readonly property real minPanelHeight: header.height + Metrics.dashboardGridUnit
        + Metrics.panelPadding * 2 + Metrics.panelGap
    sizeBounds: ({ minWidth: Metrics.dashboardMinWidth,
                                         maxWidth: Metrics.dashboardMaxWidth,
                                         minHeight: minPanelHeight,
                                         room: roomBelowTop })
    readonly property var box: Arrange.panelBox(cardColumns * Metrics.dashboardGridCell
        + (cardColumns - 1) * Metrics.cardGridGap + Metrics.panelPadding * 2, 0, sizeBounds)
    cardWidth: box.width
    cardHeight: box.height
    // Set on every open (`onWantedChanged`). Not bound to the clock: that moved the day
    // every minute before the first open.
    property date selectedDay: new Date()
    readonly property bool selectedIsToday: selectedDay.toDateString() === today.toDateString()
    // The day, not the minute: bound to the minute clock the month grid's 42 cells were
    // worked out again every minute, behind a closed panel too. Moved on when the day
    // changes and on every open.
    property date today: new Date()
    function takeToday(now) {
        const date = now || clock.date
        if (date.toDateString() !== today.toDateString()) today = date
    }

    // ---- the day pane --------------------------------------------------------------
    // Open with the dashboard, on today (or the day it was asked for); a day clicked in the
    // month moves it there. Built on the first open and kept (`paneBuilt`).
    property bool paneOpen: false
    property bool paneBuilt: false
    readonly property var pane: paneLoader.item
    sideWidth: paneOpen ? Metrics.dayPaneWidth + Metrics.cardGridGap : 0
    sideReserve: Metrics.dayPaneWidth + Metrics.cardGridGap
    // Escape in the form goes back to the list (the form thrown away), else it closes the
    // dashboard.
    escapeHandler: () => {
        if (!root.pane || root.pane.mode !== "form") return false
        root.pane.back()
        return true
    }
    function openPane(day) {
        showDay(day)
        paneBuilt = true
        paneOpen = true
        paneLoader.item.showList()
    }
    function dayClicked(day) { openPane(day) }
    // What the panel was opened with: a day (`day`), and its pane with the list (`pane:
    // "day"`), a new event (`"new"`) or an event (`"event"`, `event`); CalendarService's
    // openEditor and openEvent come here. Without a day, today's list.
    function takeArgs(args) {
        const asked = Dash.paneArgs(args)
        openPane(asked.day || selectedDay)
        if (!asked.pane.length) return
        if (asked.pane === "new") pane.newEvent()
        else if (asked.pane === "event") pane.editEvent(asked.event)
    }
    Connections {
        target: root.wanted ? PanelService : null
        function onArgsChanged() { root.takeArgs(PanelService.args || {}) }
    }

    // Only while the dashboard is shown, so a closed panel does not wake once a minute.
    // Enabled again it reads the time at once, but it may still be paused in the turn the
    // panel opens in, so the open below asks the time itself.
    SystemClock { id: clock; precision: SystemClock.Minutes; enabled: root.shown && WallClock.ticking; onDateChanged: root.takeToday() }

    // The month grid is one of the cards and may not be on the dashboard, so it is held by
    // reference rather than by an id, and every path to it copes without.
    property Item monthGrid: null

    // The calendar service reads the six-week grid of one month.
    function syncMonth() {
        if (monthGrid) {
            CalendarService.showMonth(monthGrid.year, monthGrid.month)
        } else {
            // No month grid on the dashboard: the day's events still need the
            // month around the day that is selected.
            CalendarService.showMonth(selectedDay.getFullYear(), selectedDay.getMonth())
        }
    }

    // Puts the month grid, whenever there is one, on a given day.
    function showDay(day) {
        selectedDay = day
        if (!monthGrid) return
        monthGrid.year = day.getFullYear()
        monthGrid.month = day.getMonth()
        monthGrid.selectedDate = day
    }

    onWantedChanged: {
        if (wanted) {
            // The cards are built now, on the first open, and kept from then
            // on (see `cardsWanted`); a month built here is there to reset.
            cardsWanted = true
            const now = new Date()
            takeToday(now)
            if (monthGrid) monthGrid.reset()
            selectedDay = now
            takeArgs(PanelService.args || {})
            syncMonth()
            CalendarService.syncRemote()
            WeatherService.track()
        } else {
            WeatherService.untrack()
            // A dry run (`calendar editorPreview`) lasts until the dashboard closes.
            CalendarService.editorPreview = false
        }
    }

    ColumnLayout {
        id: column
        width: parent.width
        spacing: Metrics.panelGap

        // The header over the month: the pane's day, large, with the way to a new event and
        // to Merkuro. The time stands over the pane (`headerClock` below).
        PanelHeader {
            id: header
            Layout.fillWidth: true
            leading: RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: Metrics.spaceSm
                // Today's number in the accent, as the month marks it.
                DigitText {
                    Layout.alignment: Qt.AlignVCenter
                    text: String(root.selectedDay.getDate())
                    color: root.selectedIsToday ? Colors.accentForeground : Colors.text
                    pixelSize: Typography.headlineSize
                    weight: Typography.bold
                }
                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 0
                    ShellText {
                        text: SettingsService.locale.toString(root.selectedDay, "dddd")
                        role: "small"
                        font.weight: Typography.semibold
                    }
                    ShellText {
                        text: SettingsService.locale.toString(root.selectedDay, "MMMM")
                        role: "small"
                        muted: true
                    }
                }
                Item { implicitWidth: Metrics.spaceSm }
                ShellButton {
                    focusOnTab: false
                    visible: !root.pane || root.pane.mode === "list"
                    icon: Icons.add
                    variant: "ghost"
                    compact: true
                    // Merkuro takes it while the shell cannot write.
                    toolTip: CalendarService.writesBlocked ? "New event in Merkuro" : "New event"
                    onClicked: if (root.pane) root.pane.newEvent()
                }
                ShellButton {
                    focusOnTab: false
                    icon: "󰃭"
                    variant: "ghost"
                    compact: true
                    toolTip: "Open in Merkuro"
                    onClicked: CalendarService.openManager()
                }
            }
        }

        // What does not fit the stored height scrolls rather than being cut off. The
        // granted height may only be read when one is stored: without one the card measures
        // its own content, and reading it back would be a binding loop. The list takes all
        // the card leaves under the header, as the control center's does, so a grid that
        // fits does not scroll.
        ScrollList {
            Layout.fillWidth: true
            card: false
            maxHeight: Math.max(Metrics.dashboardGridUnit,
                (root.cardHeight > 0 ? root.cardTargetHeight : root.roomBelowTop)
                - header.height - Metrics.panelPadding * 2 - Metrics.panelGap)

            ColumnLayout {
                width: parent.width
                spacing: Metrics.spaceLg

                // The cards place themselves from ArrangeLogic rather than from
                // a layout: a layout owns its children's geometry and cannot
                // let them glide aside.
                ArrangeArea {
                    id: cardArea
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    columns: Arrange.columnsFor(width, Metrics.dashboardGridCell, Metrics.dashboardGridColumns)
                    // The control center's gap between cards, so the same card sits the
                    // same distance apart on every surface.
                    gap: Metrics.cardGridGap
                    unit: Metrics.dashboardGridUnit
                    animated: !root.landing
                    model: root.cardCells

                    // Matched by id, not rebuilt: the card list is new on every write of
                    // the layout file, and on a plain array every card was thrown away and
                    // built again.
                    // The model is the ids themselves, not the cards with `objectProp:
                    // "id"`: Quickshell 0.3.2's ScriptModel stops comparing keys after one
                    // in-place update and hands later rows the next entry by position, so
                    // after a card taken out of the middle each slot below showed its
                    // neighbour. Strings are equal by value, so the ids diff as they
                    // should, and a slot reads its card by its id.
                    Repeater {
                        model: ScriptModel { values: root.cardsWanted ? LayoutService.dashboardItems.map(item => item.id) : [] }
                        TileSlot {
                            required property string modelData
                            // Gone from the table in the same turn as the slot
                            // itself when its card goes; empty, it unloads rather than build a
                            // card on its way out.
                            readonly property var card: root.cardById[modelData] || null
                            area: cardArea
                            surface: "dashboard"
                            itemId: modelData
                            type: card ? card.type : ""
                            content: card ? root.cardFor(card.type) : null
                        }
                    }
                }
            }
        }
    }

    // The day pane at the card's left: the card stands out by `sideWidth` there (ShellPanel)
    // and the pane slides out from under the month with it, clipped to the part already out.
    Item {
        id: paneClip
        x: -root.sideShown
        width: Math.max(0, root.sideShown - Metrics.cardGridGap)
        height: root.paneOpen && root.pane
            ? Math.max(column.height, Math.min(root.pane.wantedHeight, root.paneRoom)) : column.height
        visible: width > 0
        clip: true
        Loader {
            id: paneLoader
            x: paneClip.width - width
            width: Metrics.dayPaneWidth
            height: parent.height
            active: root.paneBuilt
            sourceComponent: DayPane {
                onDayWanted: day => root.openPane(day)
                day: root.selectedDay
                isToday: root.selectedIsToday
                headerHeight: header.height
                gap: Metrics.panelGap
                live: root.openProgress === 1
            }
        }
    }
    // The time, over the pane's top left: the notch's one clock (ShellPanel.clockItem), as
    // the control center's and the session menu's - it flies in out of the notch, the band
    // or the panel before, and a click on it sends the dashboard back where it came from.
    DigitText {
        id: headerClock
        x: -root.sideShown
        y: (header.height - height) / 2
        visible: root.sideShown > 0
        text: NotchLogic.timeText(WallClock.minute, SettingsService.twelveHourClock)
        color: Colors.text
        opacity: root.clockFlying ? 0 : headerClockMouse.pressed ? Effects.mutedOpacity : Effects.notchClockGlass
        pixelSize: Typography.headlineSize
        weight: Typography.bold
        letterSpacing: Typography.pillClockTracking
        MouseArea {
            id: headerClockMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: PanelService.close("dashboard")
        }
    }

    // The most the pane may be tall: the room below the panel's top.
    readonly property real paneRoom: Math.max(0, root.roomBelowTop - Metrics.panelPadding * 2)

    // The cards wait for the first open: a session that never opens the dashboard would
    // hold its clock, forecasts and the month's 42 cells. Built
    // in the turn the panel is asked for, they are on its first frame, and they stay for
    // the rest of the session.
    property bool cardsWanted: false

    // The slots' cards by id (the Repeater runs on the ids alone).
    readonly property var cardById: {
        const table = {}
        for (const item of LayoutService.dashboardItems) table[item.id] = item
        return table
    }

    // The cells the area places, handed over by hand rather than bound: kept cards whose
    // cell moved on a write would otherwise glide there and start springs. So a write lands
    // at once (the glide is off before the new cells reach the area and back on after that
    // turn); a new width moves the cells without a write and glides. Bound, the order
    // between the area's binding and the handler would be the engine's to pick.
    property bool landing: false
    property var cardCells: []
    // Each at its stored size, but never below its card's minimum
    // (DashboardLogic.shownSize): a stored month of four rows would cut off its sixth week.
    // The file keeps what it says.
    function takeCells() {
        landing = true
        cardCells = LayoutService.dashboardItems.map(item => {
            const shown = Dash.shownSize(item.type, item.w, item.h)
            return { id: item.id, w: shown.w, h: shown.h }
        })
        Qt.callLater(root.landed)
    }
    function landed() { landing = false }
    Connections {
        target: LayoutService
        function onDashboardItemsChanged() { root.takeCells() }
    }
    Component.onCompleted: takeCells()

    function cardFor(type) {
        switch (type) {
        case "clock": return clockCard
        case "weather": return weatherCard
        case "calendar": return calendarCard
        case "media": return mediaCard
        case "system": return systemCard
        case "notes": return notesCard
        }
        // Not one of the dashboard's own cards: a desktop widget it accepts.
        return WidgetRegistry.isAvailable(type) ? widgetCardItem : null
    }

    // Every card is an Item with its real content anchored to the top. The card fills its
    // cell (`Math.max` of the two heights, so the column of cards ends level instead of
    // ragged), and a shorter cell cuts it off at its own edge (TileSlot clips). `shown` is
    // the contract TileSlot reads: a card the chosen view has no use for holds no place.
    Component {
        id: clockCard
        Item {
            id: clockBody
            readonly property bool shown: true
            // 84 px of time needs two grid rows to itself and four to sit over a long date.
            // Below that the clock steps down rather than being cut off at its baseline,
            // and the date shortens with it, the same ladder the date widget has.
            readonly property bool tiny: fitClass === "icon"
            readonly property bool compact: fitClass === "small" || fitClass === "wide"
            CardSection {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Math.max(implicitHeight, parent.height)
                spacing: 0
                // A DigitText, not ShellText: the clock needs tabular figures
                // so the digits do not shift every minute.
                DigitText {
                    id: cardTime
                    // The plain colon the notch and the lock have.
                    text: TimeFormat.time(clock.date, SettingsService.twelveHourClock, ":")
                    color: Colors.text
                    pixelSize: clockBody.tiny ? Typography.headlineSize
                        : clockBody.compact ? Typography.displaySize : Typography.dashboardClockSize
                    weight: Typography.light
                }
                ShellText {
                    Layout.fillWidth: true
                    visible: !clockBody.tiny
                    text: DateFormat.date(clock.date, SettingsService.locale,
                        clockBody.compact ? "short" : "long")
                    role: clockBody.compact ? "small" : "headline"
                    font.weight: Typography.light
                }
            }
        }
    }

    Component {
        id: weatherCard
        Item {
            readonly property bool shown: true
            WeatherCard {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Math.max(implicitHeight, parent.height)
                fillsCell: true
                rows: gridH
                cellHeight: parent.height
                // A card pulled two columns wide puts the seven days beside the hourly
                // strip instead of under it.
                wide: fitClass === "wide" || fitClass === "large"
                // Side by side, both halves fit in half the height.
                showHourly: gridH >= (wide ? 2 : 3)
                showDaily: gridH >= (wide ? 3 : 4)
                showLocation: gridH >= (wide ? 3 : 5)
            }
        }
    }

    Component {
        id: calendarCard
        Item {
            readonly property bool shown: true
            CardSection {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Math.max(implicitHeight, parent.height)
                padding: Metrics.spaceMd

                CalendarMonth {
                    id: grid
                    Layout.fillWidth: true
                    today: root.today
                    selectable: true
                    eventDays: CalendarService.eventDays
                    onYearChanged: CalendarService.showMonth(year, month)
                    onMonthChanged: CalendarService.showMonth(year, month)
                    // The pane's day is marked.
                    markSelected: root.paneOpen
                    onDaySelected: day => root.selectedDay = day
                    onDayClicked: day => root.dayClicked(day)
                    // The panel reaches for the grid rather than the other way
                    // round, because this card can be hidden or removed.
                    Component.onCompleted: root.monthGrid = grid
                    Component.onDestruction: if (root.monthGrid === grid) root.monthGrid = null
                }
            }
        }
    }

    // The control center wraps this exact card the same way; the two surfaces differ only
    // in the size they start it at.
    Component {
        id: mediaCard
        Item {
            id: mediaBody
            readonly property bool shown: true
            // The player's position is read again only while someone counts as watching it
            // (MprisService.trackers, a tick a second): while the dashboard is open, and
            // only with this card on it.
            readonly property bool watching: root.shown
            property bool tracked: false
            onWatchingChanged: syncTracking()
            Component.onCompleted: syncTracking()
            Component.onDestruction: if (tracked) MprisService.trackers = Math.max(0, MprisService.trackers - 1)
            function syncTracking() {
                if (watching === tracked) return
                tracked = watching
                if (tracked) MprisService.trackers += 1
                else MprisService.trackers = Math.max(0, MprisService.trackers - 1)
            }
            MediaCard {
                anchors.fill: parent
                // The card centres its content in whatever height it is given and steps its
                // own form down from the cell's shape.
                shape: fitClass
            }
        }
    }

    // CPU, memory and disk together, as the system popup shows them.
    Component {
        id: systemCard
        Item {
            id: systemBody
            readonly property bool shown: true
            // Sampling runs only while something is watching; without it the meters sit at
            // zero and look broken. While the dashboard is open, not while the card exists,
            // so /proc and `df` are not read for the whole session behind a closed panel.
            // Opening samples at once, like the system popup.
            readonly property bool sampling: root.shown
            property bool tracked: false
            onSamplingChanged: syncTracking()
            Component.onCompleted: syncTracking()
            Component.onDestruction: if (tracked) SystemStatsService.untrack()
            function syncTracking() {
                if (sampling === tracked) return
                tracked = sampling
                if (tracked) SystemStatsService.track()
                else SystemStatsService.untrack()
            }

            // A meter is a glyph, a name, a figure and a bar. How many fit is a question of
            // pixels, not grid steps, the same arithmetic the notch's event list uses.
            readonly property real rowHeight: Typography.bodySize + Metrics.meterHeight + Metrics.spaceXs
            readonly property int rows: Math.min(3, Fit.rowsFor(
                systemBody.height - Metrics.spaceLg * 2 - Typography.titleSize - Metrics.spaceMd,
                rowHeight, Metrics.spaceMd))
            // One column has no room for the figures beside the names.
            readonly property bool roomForDetail: gridW > 1

            CardSection {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Math.max(implicitHeight, parent.height)
                title: fitClass === "icon" ? "" : "System"

                SystemMeters {
                    Layout.fillWidth: true
                    maxRows: systemBody.rows
                    showDetail: systemBody.roomForDetail
                }
            }
        }
    }

    // One plain text file, saved as it is typed (NotesCard).
    Component {
        id: notesCard
        Item {
            id: notesBody
            readonly property bool shown: true
            // The Loader's, under a name the card does not have itself:
            // `fitClass: fitClass` inside it would read its own.
            readonly property string cellFit: fitClass
            NotesCard {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Math.max(implicitHeight, parent.height)
                cellHeight: notesBody.height
                fitClass: notesBody.cellFit
                active: root.shown
            }
        }
    }

    // Anything not in the catalogue is a desktop widget - the same file the notch loads -
    // on a card like every other. The control center has the twin of this.
    Component {
        id: widgetCardItem
        Item {
            id: widgetBody
            readonly property string typeName: tileType
            readonly property var entry: WidgetRegistry.type(typeName)
            readonly property string action: entry ? entry.action : ""
            readonly property bool hasData: widget.item ? widget.item.hasData !== false : false
            readonly property bool shown: true

            // A plain card with the widget inset by the card padding, not a CardSection:
            // that one stacks its content from the top at its implicit height, so a
            // `fillHeight` item in it is 0 px tall.
            ShellCard {
                anchors.fill: parent
                interactive: widgetBody.action.length > 0
                hovered: widgetMouse.containsMouse
                pressed: widgetMouse.pressed && widgetMouse.containsMouse
                Item {
                    anchors.fill: parent
                    anchors.margins: Metrics.spaceLg

                    Loader {
                        id: widget
                        anchors.centerIn: parent
                        visible: widgetBody.hasData
                        source: WidgetRegistry.source(widgetBody.typeName)
                        onLoaded: {
                            // Which readout this is: three registry types
                            // share one file and are told apart by
                            // `options.metric`.
                            // `screen` as well as `type`; see OverviewPage.
                            item.instance = Qt.binding(() => ({
                                id: widgetBody.typeName, type: widgetBody.typeName,
                                screen: PanelService.screen ? PanelService.screen.name : "",
                                options: widgetBody.entry && widgetBody.entry.options
                                    ? widgetBody.entry.options : {} }))
                            // A readout samples while the dashboard is open,
                            // not for as long as the card exists.
                            if (item.sampling !== undefined) item.sampling = Qt.binding(() => root.shown)
                        }
                    }
                    // A binding, not a line in `onLoaded`: the cell keeps
                    // changing after the widget is loaded.
                    Binding {
                        target: widget.item
                        property: "sizeClass"
                        value: Fit.widgetSize(widgetBody.width, widgetBody.height)
                        when: widget.item !== null
                    }

                    Row {
                        anchors.centerIn: parent
                        visible: !widgetBody.hasData
                        spacing: Metrics.spaceSm
                        ShellIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: widgetBody.entry ? widgetBody.entry.icon : ""
                            size: Metrics.iconMd
                            color: Colors.mutedText
                        }
                        ShellText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: widgetBody.entry ? widgetBody.entry.label : widgetBody.typeName
                            muted: true
                        }
                    }

                    MouseArea {
                        id: widgetMouse
                        anchors.fill: parent
                        anchors.margins: -Metrics.spaceLg
                        hoverEnabled: true
                        enabled: widgetBody.action.length > 0
                        cursorShape: Qt.PointingHandCursor
                        // See the control center's twin: `actionArgs` says
                        // where in a panel the widget means.
                        onClicked: PanelService.open(widgetBody.action,
                                                     widgetBody.entry && widgetBody.entry.actionArgs
                                                         ? widgetBody.entry.actionArgs : {})
                    }
                }
            }
        }
    }
}
