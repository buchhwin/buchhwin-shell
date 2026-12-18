import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Events of one day with a coloured bar, title and time range, all of them (the caller
// scrolls). A click opens the event in the dashboard's day pane, or says `chosen` to a list
// that is in that pane already.
ColumnLayout {
    id: root
    property date day: new Date()
    property bool isToday: false
    // Only today's events that have not ended (events popup); `day` is ignored.
    property bool remainingOnly: false
    // The day pane opens the event itself.
    property bool choosesHere: false
    signal chosen(var event)
    // The free day's way on (`nextAfter`): its day is asked for.
    signal dayChosen(date day)
    // False while nobody sees the list (the dashboard closed with its pane kept): it keeps
    // what it showed and works nothing out again, neither on the calendar's changes nor
    // every minute. The last values live in a holder, so reading them adds no dependency.
    property bool live: true
    property var held: ({ all: [], key: "", next: null, now: new Date() })
    readonly property date now: {
        if (!live) return held.now
        held.now = WallClock.minute
        return held.now
    }
    // An equal list (the calendar's changes come in bursts while it syncs) hands back the one
    // shown, so the rows stay built, hovered and focused.
    readonly property var all: {
        if (!live) return held.all
        const next = remainingOnly ? CalendarService.remainingToday(root.now) : CalendarService.eventsFor(day)
        const key = JSON.stringify(next)
        if (key === held.key) return held.all
        held.key = key
        held.all = next
        return next
    }
    readonly property string status: CalendarService.status
    spacing: Metrics.spaceSm

    // The one way a surface says it has nothing to show, like every other list in the
    // shell.
    EmptyState {
        Layout.fillWidth: true
        visible: root.all.length === 0
        row: true
        icon: root.status === "unavailable" ? Icons.warning : "󰃭"
        title: root.status === "sandbox" ? "No calendar in the test session"
            : root.status === "ok" && CalendarService.visibleCalendarCount === 0 && !CalendarService.calendarListMissing
                ? "All calendars are hidden"
            : root.status === "unavailable" ? "KDE calendars are unavailable"
            : root.status === "loading" ? "Loading events …"
            : root.remainingOnly ? (CalendarService.todayEvents.length ? "Nothing else today" : "No events today")
            : root.isToday ? "No events today" : "No events"
        description: root.status === "unavailable" ? "Is Akonadi running?" : ""
    }
    // The way there (a button), not a description of it. Only where there is somewhere to
    // go - a day with no events is not a problem to be solved.
    // Beside the empty state rather than in its action slot: the slot shows itself when it
    // has children, shown or not, so a hidden button there would keep an empty slot and its
    // spacing under every "No events today".
    ShellButton {
        focusOnTab: false
        visible: root.all.length === 0 && root.status === "ok" && CalendarService.visibleCalendarCount === 0
            && !CalendarService.calendarListMissing
        icon: Icons.settings
        text: "Calendar settings"
        compact: true
        onClicked: PanelService.open("settings", { page: "calendar" })
    }

    // A free day in the pane: the next event of the month shown, a click goes to its day.
    readonly property var next: {
        if (!live) return held.next
        held.next = root.choosesHere && root.all.length === 0 ? CalendarService.nextAfter(root.day) : null
        return held.next
    }
    ListRow {
        Layout.fillWidth: true
        visible: root.next !== null
        focusOnTab: false
        icon: Icons.forward
        title: root.next ? root.next.event.title : ""
        subtitle: root.next ? SettingsService.locale.toString(root.next.day, "ddd d MMM") + "  " + CalendarService.formatRange(root.next.event) : ""
        onClicked: root.dayChosen(root.next.day)
    }

    Repeater {
        model: root.all
        // Not a `ListRow`: the colour bar down its side has no equivalent there. The hover
        // and press tokens are ListRow's own.
        Rectangle {
            id: eventRow
            required property var modelData
            readonly property bool past: !modelData.allDay && modelData.end <= root.now
            readonly property bool down: rowMouse.pressed && rowMouse.containsMouse
            Layout.fillWidth: true
            implicitHeight: rowLayout.implicitHeight + Metrics.spaceXs * 2
            opacity: past ? Effects.mutedOpacity : 1
            radius: Metrics.radiusCard
            // The card's own steps, not the control's: the list sits on a card
            // (the dashboard's section, the popup's ScrollList), and `hover`
            // at 0.06 is invisible on `surface1` at 0.07.
            color: down ? Colors.surface1Pressed : rowMouse.containsMouse ? Colors.surface1Hover : "transparent"
            scale: down ? Effects.pressScaleWide : 1
            Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            Behavior on scale { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }

            // ListRow's keyboard half as well: a stop for the panel's keys (NavLogic stops
            // on `focusOnTab`), Return or Space opens the event as the click does, and a
            // name for the screen reader.
            property bool focusOnTab: false
            activeFocusOnTab: focusOnTab
            function activate() {
                if (root.choosesHere) root.chosen(eventRow.modelData)
                else CalendarService.openEvent(eventRow.modelData)
            }
            Keys.onReturnPressed: eventRow.activate()
            Keys.onEnterPressed: eventRow.activate()
            Keys.onSpacePressed: eventRow.activate()
            Accessible.role: Accessible.Button
            Accessible.name: eventRow.modelData.title
            Accessible.description: CalendarService.formatRange(eventRow.modelData)
            Accessible.onPressAction: eventRow.activate()
            FocusRing { active: eventRow.activeFocus; controlRadius: eventRow.radius }

            // Under the row's content, so the Join button in it takes its own
            // clicks; the texts and the glyph take none and the row still
            // opens on them.
            MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: eventRow.activate()
            }

            RowLayout {
                id: rowLayout
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Metrics.spaceXs
                anchors.rightMargin: Metrics.spaceXs
                spacing: Metrics.spaceMd

                Rectangle {
                    readonly property color base: CalendarService.colorFor(eventRow.modelData)
                    Layout.fillHeight: true
                    Layout.preferredWidth: Metrics.spaceXs
                    radius: width / 2
                    color: eventRow.modelData.allDay ? Qt.rgba(base.r, base.g, base.b, Effects.eventAllDayFill) : base // style: an event keeps its calendar's colour
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    // Title first, the time under it, as the notch's calendar page and
                    // the free day's next-event row read.
                    ShellText { Layout.fillWidth: true; text: eventRow.modelData.title }
                    ShellText {
                        text: CalendarService.formatRange(eventRow.modelData)
                        role: "small"
                        muted: true
                        font.features: { "tnum": 1 }
                    }
                }
                // An online meeting's way in, for an event with a meeting link until it
                // ends - built only then: a hidden button in every row is some twenty
                // objects each. The condition is the button's own
                // (MeetingJoinButton.visible, which a list asks without `soon`); hidden
                // while inactive, the Loader takes no gap in the row.
                Loader {
                    active: CalendarService.meetingFor(eventRow.modelData) !== null
                        && CalendarService.listJoin(eventRow.modelData, root.now)
                    visible: active
                    sourceComponent: MeetingJoinButton {
                        focusOnTab: eventRow.focusOnTab
                        event: eventRow.modelData
                        now: root.now
                    }
                }
                ShellIcon {
                    glyph: Icons.forward
                    size: Metrics.iconSm
                    color: Colors.subtleText
                    opacity: rowMouse.containsMouse || eventRow.activeFocus ? 1 : 0
                }
            }
        }
    }
}
