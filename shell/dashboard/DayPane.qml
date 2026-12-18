import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The dashboard's day pane, beside the month (DashboardPanel): under the panel's time a card
// level with the month's - all of the day's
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
    readonly property real cardTop: headerHeight + gap
    // "list" | "form"
    property string mode: "list"
    // Another view starts at its top.
    onModeChanged: scroll.view.contentY = 0
    property bool formBuilt: false
    readonly property var form: formLoader.item
    // As tall as the title, the card's padding and what is in it; the panel caps it.
    readonly property real wantedHeight: cardTop + Metrics.spaceMd * 2
        + (mode === "form" ? (form ? form.implicitHeight : 0) : list.implicitHeight)

    function dayKey() { return SettingsService.locale.toString(root.day, "yyyy-MM-dd") }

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

    // ---- over the card: the way back from the form, at the right (the panel's time
    // stands at the left) -----------------------------------------------------------
    RowLayout {
        width: parent.width
        height: root.headerHeight
        Item { Layout.fillWidth: true }
        ShellButton {
            focusOnTab: false
            visible: root.mode === "form"
            toolTip: "Back"
            icon: Icons.back
            variant: "ghost"
            compact: true
            onClicked: root.back()
        }
    }

    // ---- the day's events, or the form --------------------------------------------
    ShellCard {
        id: card
        y: root.cardTop
        width: parent.width
        height: Math.max(0, parent.height - root.cardTop)

        ScrollList {
            id: scroll
            anchors.fill: parent
            anchors.margins: Metrics.spaceMd
            card: false
            maxHeight: height

            EventList {
                id: list
                width: parent.width
                visible: root.mode === "list"
                day: root.day
                isToday: root.isToday
                choosesHere: true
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
