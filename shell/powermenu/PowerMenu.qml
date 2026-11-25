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

    // The header's time is the notch's one clock (ShellPanel.clockItem), as
    // in the control center's header: it flies in out of the notch (or the
    // panel before) and back into it. A question stands in its place.
    clockItem: pending ? null : menuClock

    // ShellPanel focuses `keyForward` itself, so there is no second focus owner
    // here. A menu always opens on the menu; only an explicit `confirm`
    // argument opens it on a confirmation.
    onWantedChanged: if (wanted) {
        focusIndex = 0
        pendingAction = String(PanelService.args.confirm || "")
    }

    function run(actionId) {
        PanelService.close("powerMenu")
        SessionService.run(actionId)
    }

    function request(action) {
        if (action.confirm) pendingAction = action.id
        else run(action.id)
    }

    Item {
        id: keyHandler
        width: parent.width
        height: column.implicitHeight
        focus: true
        Keys.onLeftPressed: root.focusIndex = Math.max(0, root.focusIndex - 1)
        Keys.onRightPressed: root.focusIndex = Math.min(root.actions.length - 1, root.focusIndex + 1)
        Keys.onReturnPressed: root.pending ? root.run(root.pending.id) : root.request(root.actions[root.focusIndex])
        Keys.onEnterPressed: root.pending ? root.run(root.pending.id) : root.request(root.actions[root.focusIndex])
        Keys.onEscapePressed: root.pending ? root.pendingAction = "" : PanelService.close("powerMenu")

        ColumnLayout {
            id: column
            width: parent.width
            spacing: Metrics.panelGap
            // The menu and its question fade into each other while the card's
            // height glides (ShellPanel).
            PageFade { target: column; key: root.pendingAction; live: root.openProgress === 1 }

            // A confirmation is answered here. No key caps (round 24): the
            // shortcut sheet has them, the header is a title like the others.
            PanelHeader {
                Layout.fillWidth: true
                title: root.pending ? root.pending.label + "?" : ""
                // The time where the name stood (25.11., the user): the
                // control center's header clock, the same size and weight.
                showLeading: !root.pending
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

            // The gap of every grid of cards (the control center's tiles, the
            // dashboard's cards), not one of its own.
            RowLayout {
                Layout.fillWidth: true
                visible: !root.pending
                spacing: Metrics.cardGridGap

                Repeater {
                    model: root.actions
                    delegate: ShellCard {
                        id: tile
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: Metrics.powerMenuTileHeight
                        interactive: true
                        hovered: tileMouse.containsMouse
                        pressed: tileMouse.pressed && tileMouse.containsMouse
                        highlighted: root.focusIndex === index
                        // In one after another as the menu opens, as the
                        // launcher's rows come in.
                        transform: Entrance { item: tile; index: tile.index; since: root.openedAt }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: Metrics.spaceSm
                            ShellIcon {
                                Layout.alignment: Qt.AlignHCenter
                                glyph: tile.modelData.icon
                                size: Metrics.powerMenuIcon
                                color: tile.modelData.id === "poweroff" ? Colors.danger : Colors.accentForeground
                            }
                            ShellText { Layout.alignment: Qt.AlignHCenter; text: tile.modelData.label; role: "bodyLarge" }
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

            ShellText {
                Layout.fillWidth: true
                visible: root.pending !== null
                text: root.pendingAction === "logout"
                    ? "All open apps in this session will be closed."
                    : "Unsaved changes may be lost."
                muted: true
                wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.fillWidth: true
                visible: root.pending !== null
                spacing: Metrics.spaceSm
                Item { Layout.fillWidth: true }
                ShellButton { text: "Cancel"; onClicked: root.pendingAction = "" }
                // Danger, like every other second click that destroys
                // something in the shell (ShellButton's armed state): only
                // what ends the session asks first, and it closes every app.
                ShellButton {
                    text: root.pending ? root.pending.label : ""
                    variant: "danger"
                    onClicked: root.run(root.pendingAction)
                }
            }
        }
    }
}
