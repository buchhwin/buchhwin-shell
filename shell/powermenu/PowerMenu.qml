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
    // When the question was put: the answer counts from half a second on.
    // The confirmation stands where the button was clicked, so a double
    // click would otherwise end the session at once (the old page put its
    // red button right under the pointer, 15.12.).
    property real armedAt: 0
    readonly property int answerAfter: 500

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
        const asked = actions.findIndex(action => action.id === pendingAction)
        focusIndex = Math.max(0, asked)
    }

    function run(actionId) {
        PanelService.close("powerMenu")
        SessionService.run(actionId)
    }

    // What ends the session asks first, in its own button (the user,
    // 15.12.): the first press turns it red with a tick and the others
    // step back; a second press - or Enter - on it answers, Escape or a
    // press beside it takes the question back. No sentence, no page.
    function request(action) {
        if (!action.confirm) { run(action.id); return }
        if (pendingAction === action.id) {
            if (Date.now() - armedAt >= answerAfter) run(action.id)
            return
        }
        pendingAction = action.id
        armedAt = Date.now()
    }

    Item {
        id: keyHandler
        width: parent.width
        height: column.implicitHeight
        focus: true
        Keys.onLeftPressed: root.focusIndex = Math.max(0, root.focusIndex - 1)
        Keys.onRightPressed: root.focusIndex = Math.min(root.actions.length - 1, root.focusIndex + 1)
        Keys.onReturnPressed: root.request(root.actions[root.focusIndex])
        Keys.onEnterPressed: root.request(root.actions[root.focusIndex])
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
                // The time where the name stood (25.11., the user): the
                // control center's header clock, the same size and weight.
                leading: DigitText {
                    id: menuClock
                    Layout.alignment: Qt.AlignVCenter
                    text: NotchLogic.timeText(WallClock.minute, SettingsService.twelveHourClock)
                    color: Colors.text
                    opacity: root.clockFlying ? 0 : Effects.notchClockGlass
                    pixelSize: Typography.headlineSize
                    weight: Typography.bold
                    bold: true
                    letterSpacing: Typography.pillClockTracking
                }
            }

            // Round buttons with their name below, not cards (the user,
            // 15.12.: the tiles looked clumsy).
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: Metrics.powerMenuTileHeight
                spacing: Metrics.cardGridGap

                Repeater {
                    model: root.actions
                    delegate: Item {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool asking: root.pendingAction === modelData.id
                        readonly property bool focused: root.focusIndex === index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        // In one after another as the menu opens, as the
                        // launcher's rows come in (Entrance sets the tile's
                        // own opacity, so the stepping back is its face's).
                        transform: Entrance { item: tile; index: tile.index; since: root.openedAt }

                        Item {
                            id: face
                            anchors.fill: parent
                            // The others step back while one asks.
                            opacity: root.pending && !tile.asking ? 0.35 : 1
                            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }

                            Rectangle {
                                id: disc
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Metrics.spaceSm
                                width: Metrics.powerMenuButton
                                height: width
                                radius: width / 2
                                color: tile.asking
                                    ? (tileMouse.pressed ? Colors.dangerSoftPressed : Colors.dangerSoftHover)
                                    : tileMouse.pressed ? Colors.surface2Pressed
                                    : tileMouse.containsMouse || tile.focused ? Colors.surface2Hover : Colors.surface2
                                Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                                // The keys' place: a ring, as on every other
                                // focused control.
                                border.width: tile.focused && !tile.asking ? Metrics.borderWidth * 2 : 0
                                border.color: Colors.focusRing
                                scale: tileMouse.pressed ? 0.94 : 1
                                Behavior on scale { NumberAnimation { duration: Animations.press; easing.type: Animations.easing } }

                                ShellIcon {
                                    anchors.centerIn: parent
                                    glyph: tile.asking ? Icons.check : tile.modelData.icon
                                    size: Metrics.powerMenuIcon
                                    color: tile.asking ? Colors.dangerOnSoft
                                        : tile.modelData.id === "poweroff" ? Colors.danger : Colors.text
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
                            ShellText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: disc.bottom
                                anchors.topMargin: Metrics.spaceSm
                                text: tile.modelData.label
                                role: "body"
                                color: tile.asking ? Colors.dangerOnSoft : Colors.text
                            }
                        }
                    }
                }
            }
        }
    }
}
