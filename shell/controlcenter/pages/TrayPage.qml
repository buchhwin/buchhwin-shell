import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/tray/TrayLogic.js" as TrayLogic
import "../../components/WheelLogic.js" as Wheel

// StatusNotifier items, clicked as the tray widget's icons are (TrayLogic.clickAction): left
// click activates, middle click secondary action, right click opens the application's menu
// inside the shell, or activates an item without one.
ColumnLayout {
    id: root
    spacing: Metrics.pageGap
    property var menuItem: null

    // Escape's steps on this page (ControlCenter.escapeHandler): out of a
    // submenu, then out of the menu, before the page itself goes back.
    function stepBack() {
        if (root.menuItem === null) return false
        if (trayMenu.stack.length) trayMenu.stack = trayMenu.stack.slice(0, -1)
        else root.menuItem = null
        return true
    }

    // In a card, as the other pages' empty states are.
    CardSection {
        Layout.fillWidth: true
        visible: TrayService.items.length === 0
        EmptyState {
            Layout.fillWidth: true
            icon: "󰍜"
            title: "No background apps"
        }
    }

    Flow {
        Layout.fillWidth: true
        visible: root.menuItem === null
        spacing: Metrics.spaceSm
        Repeater {
            model: TrayService.items
            ShellCard {
                id: tile
                required property var modelData
                width: Metrics.trayIconCell
                height: Metrics.trayIconCell
                interactive: true
                hovered: tileMouse.containsMouse
                pressed: tileMouse.pressed && tileMouse.containsMouse
                readonly property string name: tile.modelData.tooltipTitle || tile.modelData.title || tile.modelData.id
                // A click with `button` ("left", "middle", "right"); Return does what the
                // left button does, the menu key what the right one does.
                function click(button) {
                    const action = TrayLogic.clickAction(button, tile.modelData.onlyMenu, tile.modelData.hasMenu)
                    if (action === "menu") root.menuItem = tile.modelData
                    else if (action === "secondary") tile.modelData.secondaryActivate()
                    else if (action === "activate") {
                        tile.modelData.activate()
                        PanelService.close()
                    }
                }
                function activate() { tile.click("left") }
                function openMenu() { tile.click("right") }
                // A stop for the panel's keys (NavLogic), like every tile.
                property bool focusOnTab: false
                activeFocusOnTab: focusOnTab
                Keys.onReturnPressed: tile.activate()
                Keys.onEnterPressed: tile.activate()
                Keys.onSpacePressed: tile.activate()
                Keys.onMenuPressed: tile.openMenu()
                Accessible.role: Accessible.Button
                Accessible.name: tile.name
                Accessible.onPressAction: tile.activate()
                FocusRing { active: tile.activeFocus; controlRadius: tile.radius }
                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width - Metrics.spaceSm * 2
                    spacing: Metrics.spaceXs
                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: Metrics.iconLg
                        Layout.preferredHeight: Metrics.iconLg
                        Image {
                            id: tileIcon
                            anchors.fill: parent
                            source: tile.modelData.icon
                            sourceSize.width: Metrics.iconLg * 2
                            sourceSize.height: Metrics.iconLg * 2
                            asynchronous: true
                        }
                        // An app whose icon does not resolve gets the generic one, as an
                        // app row of the audio widget does; not while it still loads.
                        ShellIcon {
                            anchors.centerIn: parent
                            visible: tileIcon.status === Image.Error || tileIcon.status === Image.Null
                            glyph: Icons.apps
                            size: Metrics.iconLg
                            color: Colors.mutedText
                        }
                    }
                    ShellText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.name
                        role: "caption"
                    }
                }
                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: event => tile.click(event.button === Qt.RightButton ? "right"
                        : event.button === Qt.MiddleButton ? "middle" : "left")
                    // In steps, as the tray widget's (WheelLogic).
                    property var wheelCarry: null
                    onWheel: event => {
                        wheelCarry = Wheel.step(wheelCarry, event.phase, event.angleDelta.y, event.pixelDelta.y)
                        if (wheelCarry.steps !== 0) tile.modelData.scroll(wheelCarry.steps * Wheel.NOTCH, false)
                    }
                }
            }
        }
    }

    TrayMenu {
        id: trayMenu
        Layout.fillWidth: true
        visible: root.menuItem !== null
        handle: root.menuItem ? root.menuItem.menu : null
        title: root.menuItem ? (root.menuItem.tooltipTitle || root.menuItem.title || root.menuItem.id) : ""
        onDone: root.menuItem = null
        onTriggered: PanelService.close()
    }
}
