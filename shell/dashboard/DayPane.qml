import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/calendar/CalendarLogic.js" as CalendarLogic

// The dashboard's day pane, beside the month (DashboardPanel): under the panel's time a card
// level with the month's, the day as its title - all of the day's
// events (it scrolls), or the event form (EventForm) an event or the + opens. The arrow goes
// back to the list. Built on the dashboard's first open, kept from then on; the form on its
// first use.
Item {
    id: root
    property date day: new Date()
    property bool isToday: false
    // Another day asked for from inside the pane (a free day's next event).
    signal dayWanted(date day)
    // The panel's header row, which the title lines up with, and the gap under it.
    property real headerHeight: Metrics.controlHeight
    property real gap: Metrics.panelGap
    // Fades a new mode in once the panel is open.
    property bool live: false
    // The dashboard is shown: closed, the kept pane's list holds still (EventList.live).
    property bool shown: true
    readonly property real cardTop: headerHeight + gap
    // "list" | "form"
    property string mode: "list"
    // Another view starts at its top.
    onModeChanged: {
        scroll.view.contentY = 0
        if (mode === "list") releaseFocus()
    }
    // A hidden form keeps the keyboard focus and still takes the keys: a second Return in
    // its title would save the event again, and what is typed would go into it. The card
    // takes the focus; Escape still reaches the panel from there.
    function releaseFocus() {
        for (let item = root.Window.activeFocusItem; item; item = item.parent) {
            if (item === formLoader) { card.forceActiveFocus(); return }
        }
    }
    property bool formBuilt: false
    readonly property var form: formLoader.item
    // As tall as the title, the card's padding and what is in it; the panel caps it.
    readonly property real wantedHeight: cardTop + Metrics.spaceMd * 2 + heading.height + Metrics.spaceSm
        + (mode === "form" ? (form ? form.implicitHeight : 0) : list.implicitHeight)

    // A key, not a text: never through the locale, whose digits may not be ASCII.
    function dayKey() { return CalendarLogic.dayKey(root.day) }

    function showList() {
        leaveForm(false)
        mode = "list"
    }
    // `discard`: thrown away (the arrow, Escape); otherwise kept for the same + or event.
    function leaveForm(discard) {
        if (form) form.leave(discard === true)
    }
    function back() {
        leaveForm(true)
        mode = "list"
    }
    function newEvent() {
        // Without a way to write, a new event is made in Merkuro (CalendarService.openEditor).
        if (CalendarService.writesBlocked) { CalendarService.openManager(); return }
        leaveForm(false)
        CalendarService.resetSave()
        formBuilt = true
        mode = "form"
        formLoader.item.begin({ mode: "new", day: dayKey() })
    }
    function editEvent(event) {
        if (!event) return
        leaveForm(false)
        CalendarService.resetSave()
        CalendarService.resolveEvent(event)
        formBuilt = true
        mode = "form"
        formLoader.item.begin({ mode: "details", event: event })
    }

    // ---- the day's events, or the form --------------------------------------------
    ShellCard {
        id: card
        y: root.cardTop
        width: parent.width
        height: Math.max(0, parent.height - root.cardTop)

        // The card's title, as every card has one: the day (today's in the accent, as the
        // month marks it), the + at the right; in the form the way back before it.
        RowLayout {
            id: heading
            x: Metrics.spaceMd
            y: Metrics.spaceMd
            width: parent.width - Metrics.spaceMd * 2
            height: Metrics.controlHeightSm
            spacing: Metrics.spaceXs
            ShellButton {
                focusOnTab: false
                visible: root.mode === "form"
                toolTip: "Back"
                icon: Icons.back
                variant: "ghost"
                compact: true
                onClicked: root.back()
            }
            ShellText {
                Layout.fillWidth: true
                Layout.leftMargin: root.mode === "form" ? 0 : Metrics.spaceXs
                text: SettingsService.locale.toString(root.day, "dddd, d MMMM")
                role: "title"
                color: root.isToday ? Colors.accentForeground : Colors.text
                elide: Text.ElideRight
            }
            ShellButton {
                focusOnTab: false
                visible: root.mode === "list"
                icon: Icons.add
                variant: "ghost"
                compact: true
                // Merkuro takes it while the shell cannot write.
                toolTip: CalendarService.writesBlocked ? "New event in Merkuro" : "New event"
                onClicked: root.newEvent()
            }
        }

        ScrollList {
            id: scroll
            anchors.fill: parent
            anchors.margins: Metrics.spaceMd
            anchors.topMargin: Metrics.spaceMd + heading.height + Metrics.spaceSm
            card: false
            maxHeight: height

            EventList {
                id: list
                width: parent.width
                visible: root.mode === "list"
                day: root.day
                isToday: root.isToday
                choosesHere: true
                live: root.shown
                onChosen: event => root.editEvent(event)
                onDayChosen: day => root.dayWanted(day)
            }
            Loader {
                id: formLoader
                width: parent.width
                visible: root.mode === "form"
                active: root.formBuilt
                sourceComponent: EventForm {
                    onFinished: root.mode = "list"
                }
            }
        }
        PageFade { target: scroll; key: root.mode; live: root.live }
    }
}
