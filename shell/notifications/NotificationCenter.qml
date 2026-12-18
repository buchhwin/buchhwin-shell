import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/notifications/NotificationLogic.js" as Logic

// Super+N notification history with Do Not Disturb.
ShellPanel {
    id: root
    keyNavigation: true
    // The search field while there is something to search: with an empty history the field
    // is hidden, and keys going into it would search for words nobody can see.
    keyForward: NotificationService.history.length > 0 ? search : null
    // The first notification while the centre is open brings the field, and the panel's own
    // key holder lets go as it does (ShellPanel hands the focus over only as it opens): the
    // field takes it then, or Escape and the arrow keys would reach nothing.
    onKeyForwardChanged: if (wanted && keyForward) Qt.callLater(focusEntry)
    panelId: "notifications"
    placement: "top-right"
    // The corner, always: following the clock would open it in the middle of the screen
    // under the notch.
    followClock: false
    cardWidth: Metrics.notificationListWidth
    // As tall as what it holds (-1 follows the content), the list up to `listRoom` and
    // scrolling past it. The cap is never more than the room there is: down to the dock
    // (ShellPanel's bottomOffset), or up to the notch.
    cardHeight: -1
    readonly property real cardCap: Math.min(roomBelowTop, Metrics.notificationListMaxHeight)
    // What the list may take: the cap less the padding and the rows above it.
    readonly property real listRoom: Math.max(Metrics.iconXl * 2,
        cardCap - Metrics.panelPadding * 2 - header.height - tile.height - Metrics.panelGap * 2
            - (search.visible ? search.height + Metrics.panelGap : 0))

    // Group keys the user expanded ("N more"), for this open: the next one starts collapsed.
    property var expanded: ({})
    property string query: ""
    // The clock the cards' "5 min" is read against, while the centre shows.
    property real now: Date.now()
    Timer {
        interval: 30000
        repeat: true
        triggeredOnStart: true
        running: root.shown
        onTriggered: root.now = Date.now()
    }
    // Searched and grouped while shown, like the list below, so a hidden panel does not
    // work over the whole history for each new notification. `shown` turns true in the same
    // turn the window maps (ShellPanel), so the first frame of an open already has the
    // list. Nothing while Clear all lets the history go: the list is emptied once rather
    // than worked out again for each notification it dismisses; nor an app's own while its
    // Dismiss all does (NotificationService.leaving).
    readonly property var matching: shown && !NotificationService.clearing
        ? Logic.search(NotificationService.history, query, NotificationService.leaving) : []
    readonly property var groups: Logic.group(matching)
    // What the list below is keyed by, and how a key finds its group.
    readonly property var groupKeys: groups.map(entry => entry.key)
    readonly property var groupIndex: Logic.groupIndex(groups)
    readonly property int matchCount: matching.length

    // The field, not the query: the panel is built once and keeps its field, so clearing
    // only `query` would reopen it with the old words over an unfiltered list. The field
    // drives the query, so clearing it clears both.
    onWantedChanged: if (wanted) { NotificationService.markRead(); search.text = ""; expanded = ({}) }

    ColumnLayout {
        width: parent.width
        height: implicitHeight
        spacing: Metrics.panelGap

        PanelHeader {
            id: header
            Layout.fillWidth: true
            title: "Notifications"

            // A glyph like every other header action, and at once: what it clears is
            // notifications already read.
            ShellButton {
                focusOnTab: false
                visible: NotificationService.history.length > 0
                icon: Icons.remove; variant: "ghost"; iconSize: Metrics.iconMd
                toolTip: "Clear all"
                onClicked: NotificationService.clearAll()
            }
        }

        ShellTextField {
            focusOnTab: false
            id: search
            Layout.fillWidth: true
            visible: NotificationService.history.length > 0
            icon: Icons.search
            placeholder: "Search notifications …"
            onTextChanged: root.query = text
        }

        QuickTile {
            id: tile
            Layout.fillWidth: true
            icon: NotificationService.dndActive ? "󰂛" : "󰂚"
            title: "Do Not Disturb"
            // Its end when it has one, never "Off": the circle says that.
            subtitle: NotificationService.dndActive && NotificationService.dndTimed ? NotificationService.dndLabel : ""
            checked: NotificationService.dndActive
            showChevron: true
            onToggled: value => NotificationService.setDnd(value ? "manual" : "off")
            // Over this panel, as the control center's tiles open theirs: closing the page
            // comes back here.
            onDetailsRequested: PanelService.openOver("controlCenter", { page: "dnd" }, {})
        }

        Item {
            Layout.fillWidth: true
            // The empty state's room, or the list's up to `listRoom`.
            implicitHeight: root.matchCount === 0 ? empty.implicitHeight + Metrics.spaceXl * 2
                : Math.min(groupColumn.implicitHeight, root.listRoom)

            EmptyState {
                id: empty
                // A search only while there is something to search: words typed before
                // Clear all stay in the hidden field.
                readonly property bool searching: root.query.length > 0 && NotificationService.history.length > 0
                anchors.centerIn: parent
                visible: root.matchCount === 0
                icon: searching ? Icons.search : "󰂚"
                title: searching ? "No notification matches" : "No notifications"
            }

            Flickable {
                id: list
                anchors.fill: parent
                visible: root.matchCount > 0
                clip: true
                contentHeight: groupColumn.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollFeel { view: list }

                ColumnLayout {
                    id: groupColumn
                    width: list.width
                    spacing: Metrics.spaceLg

                    // Built while shown. Keyed by the group keys, strings, which a
                    // ScriptModel compares by value: a group that is still there keeps its
                    // delegate and its cards, hover and focus included. On the group
                    // objects themselves (new ones on every change) every card was rebuilt
                    // for each notification, and Clear all of a hundred blocked for over
                    // three seconds.
                    Repeater {
                        model: ScriptModel { values: root.shown ? root.groupKeys : [] }

                        ColumnLayout {
                            id: groupItem
                            required property string modelData
                            // Looked up by its key. For the evaluation in which its
                            // group has just gone the entry is missing, and an
                            // empty one stands in until the delegate goes too.
                            readonly property var group: root.groupIndex[modelData]
                                || ({ key: modelData, name: "", icon: "", items: [] })
                            readonly property bool isExpanded: root.expanded[modelData] === true
                            readonly property var shown: Logic.visibleItems(group, isExpanded)
                            Layout.fillWidth: true
                            spacing: Metrics.spaceSm

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: Metrics.spaceXs
                                spacing: Metrics.spaceSm
                                Image {
                                    visible: groupItem.group.icon.length > 0 && status === Image.Ready
                                    // A file off the GUI thread, as the card's: a sender
                                    // names any path it likes. A theme icon on it.
                                    asynchronous: !String(source).startsWith("image://")
                                    Layout.preferredWidth: Metrics.iconSm
                                    Layout.preferredHeight: Metrics.iconSm
                                    // An icon name, an absolute path or a file://
                                    // URI, by the card's own route.
                                    source: Logic.iconSource(groupItem.group.icon, name => Quickshell.iconPath(name, true))
                                    sourceSize.width: Metrics.iconSm * 2
                                }
                                // Elides rather than pushing the buttons out of
                                // the card: grows to its own width and no
                                // further, the spacer after it takes the rest.
                                SectionLabel {
                                    id: appName
                                    Layout.fillWidth: true
                                    Layout.maximumWidth: appName.implicitWidth
                                    text: groupItem.group.name
                                }
                                // The count reads as part of its label: the
                                // label's tracking.
                                ShellText { text: String(groupItem.group.items.length); role: "caption"; font.letterSpacing: Typography.captionTracking }
                                Item { Layout.fillWidth: true }
                                ShellButton {
                                    focusOnTab: false
                                    visible: groupItem.group.items.length > groupItem.shown.length || groupItem.isExpanded && groupItem.group.items.length > 3
                                    text: groupItem.isExpanded ? "Show less" : (groupItem.group.items.length - groupItem.shown.length) + " more"
                                    compact: true; variant: "ghost"
                                    onClicked: {
                                        const next = Object.assign({}, root.expanded)
                                        next[groupItem.group.key] = !groupItem.isExpanded
                                        root.expanded = next
                                    }
                                }
                                ShellButton {
                                    focusOnTab: false
                                    icon: Icons.close; compact: true; variant: "ghost"
                                    toolTip: "Dismiss all from this app"
                                    onClicked: NotificationService.dismissGroup(groupItem.group.items)
                                }
                            }

                            Repeater {
                                // The notification objects themselves, which the
                                // server keeps for a notification's whole life: a
                                // card that stays is the same card.
                                model: ScriptModel { values: groupItem.shown }
                                NotificationCard {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    notification: modelData
                                    receivedAt: NotificationService.arrivalOf(modelData)
                                    now: root.now
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
