import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/notch/NotchLogic.js" as NotchLogic

ShellPanel {
    id: root
    keyForward: keyHandler
    panelId: "powerMenu"
    placement: NotchService.centrePlacement(screen ? screen.name : "")
    cardWidth: Metrics.powerMenuWidth
    scrimColor: Colors.scrimStrong

    // Plain, not a binding: request() assigns to it, which would destroy a
    // binding for good and leave a confirmation armed across opens. The open
    // handler below is the single place that decides its value.
    property string pendingAction: ""
    property int focusIndex: 0
    readonly property var actions: [
        { id: "lock", label: "Lock", icon: Icons.lock, confirm: false },
        { id: "suspend", label: "Sleep", icon: Icons.suspend, confirm: false },
        { id: "logout", label: "Log out", icon: Icons.logout, confirm: true },
        { id: "reboot", label: "Restart", icon: Icons.reboot, confirm: true },
        { id: "poweroff", label: "Shut down", icon: Icons.poweroff, confirm: true }
    ]
    readonly property var pending: actions.find(action => action.id === pendingAction) || null
    // When the question was put: the answer counts from half a second on
    // (Animations.confirmGuard). The confirmation stands where the button was clicked, so a
    // double click would otherwise end the session at once.
    property real armedAt: 0

    // The header's time is the notch's one clock (ShellPanel.clockItem), as
    // in the control center's header: it flies in out of the notch (or the
    // panel before) and back into it.
    clockItem: menuClock

    // ShellPanel focuses `keyForward` itself, so there is no second focus owner
    // here. A menu always opens on the menu; only an explicit `confirm`
    // argument opens it on a confirmation.
    onWantedChanged: if (wanted) {
        pendingAction = String(PanelService.args.confirm || "")
        armedAt = Date.now()
        if (pendingAction.length) disarm.restart()
        else disarm.stop()
        const asked = actions.findIndex(action => action.id === pendingAction)
        focusIndex = Math.max(0, asked)
    }

    function run(actionId) {
        PanelService.close("powerMenu")
        SessionService.run(actionId)
    }

    // What ends the session asks first, in its own button: the first press turns it red
    // with a tick and the others step back; a second press - or Enter - on it answers,
    // Escape or a press beside it takes the question back, and so does leaving it alone
    // (Animations.confirmTimeout), as every other armed button does. No sentence, no page.
    function request(action) {
        if (!action.confirm) { run(action.id); return }
        if (pendingAction === action.id) {
            if (Date.now() - armedAt >= Animations.confirmGuard) run(action.id)
            return
        }
        pendingAction = action.id
        armedAt = Date.now()
        disarm.restart()
    }
    Timer { id: disarm; interval: Animations.confirmTimeout; onTriggered: root.pendingAction = "" }

    Item {
        id: keyHandler
        width: parent.width
        height: column.implicitHeight
        focus: true
        // Tab and Backtab walk the row as the arrows do, and Space answers as Return does,
        // as on every other panel's buttons.
        Keys.onLeftPressed: root.focusIndex = Math.max(0, root.focusIndex - 1)
        Keys.onRightPressed: root.focusIndex = Math.min(root.actions.length - 1, root.focusIndex + 1)
        Keys.onTabPressed: root.focusIndex = Math.min(root.actions.length - 1, root.focusIndex + 1)
        Keys.onBacktabPressed: root.focusIndex = Math.max(0, root.focusIndex - 1)
        Keys.onReturnPressed: root.request(root.actions[root.focusIndex])
        Keys.onEnterPressed: root.request(root.actions[root.focusIndex])
        Keys.onSpacePressed: root.request(root.actions[root.focusIndex])
        Keys.onEscapePressed: root.pending ? root.pendingAction = "" : PanelService.close("powerMenu")

        // A press beside the buttons takes a question back.
        MouseArea {
            anchors.fill: parent
            enabled: root.pending !== null
            onClicked: root.pendingAction = ""
        }

        ColumnLayout {
            id: column
            width: parent.width
            spacing: Metrics.panelGap

            PanelHeader {
                Layout.fillWidth: true
                title: ""
                // The time where the name stood: the control center's header clock, the
                // same size and weight.
                leading: DigitText {
                    id: menuClock
                    Layout.alignment: Qt.AlignVCenter
                    text: NotchLogic.timeText(WallClock.minute, SettingsService.twelveHourClock)
                    color: Colors.text
                    opacity: root.clockFlying ? 0 : menuClockMouse.pressed ? Effects.mutedOpacity : Effects.notchClockGlass
                    pixelSize: Typography.headlineSize
                    weight: Typography.bold
                    letterSpacing: Typography.pillClockTracking
                    // A click on the time sends the menu back where it came from, the time
                    // flying home, as the dashboard's does.
                    MouseArea {
                        id: menuClockMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: PanelService.close("powerMenu")
                    }
                }
            }

            // The cards, with the question in the card itself: the asked one turns red with
            // a tick, the others step back.
            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.cardGridGap

                Repeater {
                    model: root.actions
                    delegate: Item {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool asking: root.pendingAction === modelData.id
                        Layout.fillWidth: true
                        Layout.preferredHeight: Metrics.powerMenuTileHeight
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.label
                        Accessible.onPressAction: root.request(modelData)
                        // In one after another as the menu opens, as the
                        // launcher's rows come in (Entrance sets the tile's
                        // own opacity, so the stepping back is the card's).
                        transform: Entrance { item: tile; index: tile.index; since: root.openedAt }

                        ShellCard {
                            id: card
                            anchors.fill: parent
                            interactive: true
                            hovered: tileMouse.containsMouse
                            pressed: tileMouse.pressed && tileMouse.containsMouse
                            highlighted: root.focusIndex === tile.index && !tile.asking
                            // The others step back while one asks.
                            opacity: root.pending && !tile.asking ? 0.35 : 1
                            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }

                            // The question: the card turns red.
                            Rectangle {
                                anchors.fill: parent
                                radius: card.radius
                                color: tileMouse.pressed ? Colors.dangerSoftPressed : Colors.dangerSoftHover
                                opacity: tile.asking ? 1 : 0
                                visible: opacity > 0
                                Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                            }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: Metrics.spaceSm
                                ShellIcon {
                                    Layout.alignment: Qt.AlignHCenter
                                    glyph: tile.asking ? Icons.check : tile.modelData.icon
                                    size: Metrics.powerMenuIcon
                                    color: tile.asking ? Colors.dangerOnSoft
                                        : tile.modelData.id === "poweroff" ? Colors.danger : Colors.accentForeground
                                }
                                ShellText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: tile.modelData.label
                                    role: "bodyLarge"
                                    color: tile.asking ? Colors.dangerOnSoft : Colors.text
                                }
                            }

                            MouseArea {
                                id: tileMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: root.focusIndex = tile.index
                                onClicked: root.request(tile.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
