import Quickshell
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/arrange/ArrangeLogic.js" as Arrange
import "../../services/lock/LockLogic.js" as LockLogic
import "../../services/appearance/DateFormat.js" as DateFormat

// One screen of the lock screen: the blurred capture of this screen, the
// stored blocks (the clock and the date) in its middle, the password in the
// notch at the top (LockNotch) and the power buttons. Keys go to the shared
// state in LockScreen; the field is drawn only on the screen that has the
// keyboard.
Item {
    id: root
    required property var lockState
    required property string screenName
    focus: true

    // Staggered entrance: backdrop, then the blocks and the notch, then the power buttons.
    // Unlocking reverses everything at once.
    readonly property real topIn: Math.max(0, Math.min(1, (lockState.fade * (1 + staggerSpan) - stagger(1)) ))
    readonly property real bottomIn: Math.max(0, Math.min(1, (lockState.fade * (1 + staggerSpan) - stagger(2)) ))
    readonly property real staggerSpan: Animations.lockEnter > 0 ? 2 * Animations.lockStagger / Animations.lockEnter : 0
    function stagger(step) { return lockState.unlocking ? 0 : step * Animations.lockStagger / Math.max(1, Animations.lockEnter) }
    readonly property real travel: Animations.motionEnabled ? Metrics.spaceXl * 2 : 0

    readonly property string backdrop: lockState.dir.length && screenName.length
        ? "file://" + lockState.dir + "/" + screenName.replace(/[^A-Za-z0-9._-]/g, "_") + ".png" : ""
    property string confirmAction: ""
    // When it was armed: the second click counts from half a second on
    // (Animations.confirmGuard), as in the power menu, so a double click cannot restart or
    // shut down at once.
    property real armedAt: 0

    // Which screen draws the password (LockLogic.showsInput). One surface has
    // the keyboard at a time and Qt marks its window active (the session lock
    // surface here, the preview's layer window in nested screenshots), so the
    // face reports that, and every key it is given as well: a key can only
    // arrive where the keyboard is, so the dots follow the keys even if the
    // window's active state lags behind a focus change.
    readonly property bool hasKeyboard: Window.active
    onHasKeyboardChanged: lockState.noteInput(screenName, hasKeyboard)
    onScreenNameChanged: if (hasKeyboard) lockState.noteInput(screenName, true)
    Component.onCompleted: lockState.noteInput(screenName, hasKeyboard)
    readonly property bool showsInput: LockLogic.showsInput(screenName, lockState.inputScreen, lockState.screenNames)

    Keys.onPressed: event => {
        lockState.noteInput(root.screenName, true)
        lockState.keyActivity(event.key)
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) lockState.submit()
        else if (event.key === Qt.Key_Backspace) lockState.erase(event.modifiers & Qt.ControlModifier)
        else if (event.key === Qt.Key_Escape) lockState.pressEscape()
        // type() keeps out control characters (Delete gives "\x7f").
        else if (event.text.length) lockState.type(event.text)
        event.accepted = true
    }

    // Background: a tiny blurred capture scaled up and smoothed, slightly darker
    // and more saturated. The base colour of the surface shows until it loads.
    Image {
        id: shot
        anchors.fill: parent
        visible: false
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        source: root.backdrop
    }
    MultiEffect {
        id: backdropGlass
        anchors.fill: parent
        source: shot
        visible: shot.status === Image.Ready
        opacity: Math.min(1, root.lockState.fade * 1.6)
        scale: Animations.motionEnabled ? 1 + Effects.lockZoom * (1 - root.lockState.fade) : 1
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1
        blurMax: Effects.lockBlurMax
        saturation: Effects.lockSaturation
        brightness: Effects.lockBrightness
        // Into a layer: the blur of a 4K capture is a full-screen shader pass, and the lock
        // screen repaints every frame while the fingerprint ring and the pulse animate. The
        // layer is drawn once, when the capture arrives; the fade and the zoom above apply
        // to the finished texture. `smooth` because the zoom scales that texture.
        // A quarter of the screen's size: the capture is at most 64 pixels wide and blurred
        // (scripts/lock-backdrop.py), so a full-size layer held 9-33 MB per screen for
        // nothing. Without `textureSize` it is item-sized again.
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(Math.ceil(width / 4), Math.ceil(height / 4))
    }
    Rectangle { anchors.fill: parent; color: Colors.lockShade }

    Item {
        id: content
        anchors.fill: parent


        // The stored list, above the login block: a grid like the control center's and the
        // dashboard's, on the same ArrangeArea, never dragged. The whole grid yields to the
        // login block when it comes to the centre.
        ArrangeArea {
            id: lockGrid
            anchors.horizontalCenter: parent.horizontalCenter
            // In the middle of the screen, and never under the notch.
            y: Math.max(Metrics.lockClockTop, (parent.height - height) / 2)
            width: Math.min(parent.width - Metrics.spaceXl * 2, Metrics.lockGridWidth)
            height: implicitHeight
            columns: Arrange.columnsFor(width, Metrics.lockGridCell, Metrics.lockGridColumns)
            unit: Metrics.lockGridUnit
            gap: Metrics.spaceLg
            model: root.lockState.lockItems.map(item => ({ id: item.id, w: item.w, h: item.h }))

            opacity: root.topIn
            transform: Translate { y: -root.travel * (1 - root.topIn) }

            Repeater {
                model: root.lockState.lockItems
                LockSlot {
                    required property var modelData
                    area: lockGrid
                    blockId: modelData.id
                    type: modelData.type
                    content: root.blockFor(modelData.type)
                }
            }
        }

        // The password, where the desktop's notch is (LockNotch): the field
        // on the screen that takes the input, the closed notch on the others.
        LockNotch {
            anchors.fill: parent
            lockState: root.lockState
            showsInput: root.showsInput
            screenName: root.screenName
            entrance: root.topIn
        }

        // Power buttons: a second click confirms. The armed one turns red with a tick and
        // the others step back, as in the power menu.
        RowLayout {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Metrics.spaceXl
            opacity: root.bottomIn
            spacing: Metrics.spaceLg
            Repeater {
                model: [
                    { id: "suspend", glyph: Icons.suspend, label: "Sleep" },
                    { id: "reboot", glyph: Icons.reboot, label: "Restart" },
                    { id: "poweroff", glyph: Icons.poweroff, label: "Shut down" }
                ]
                ColumnLayout {
                    id: powerButton
                    required property var modelData
                    readonly property bool confirming: root.confirmAction === modelData.id
                    spacing: Metrics.spaceXs
                    opacity: root.confirmAction.length && !confirming ? 0.35 : 1
                    Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: Metrics.controlHeight + Metrics.spaceSm
                        implicitHeight: implicitWidth
                        radius: width / 2
                        color: powerButton.confirming ? Colors.lockDanger : powerMouse.containsMouse ? Colors.lockButton : Colors.lockField
                        Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                        ShellIcon { anchors.centerIn: parent; glyph: powerButton.confirming ? Icons.check : powerButton.modelData.glyph; size: Metrics.iconMd; color: Colors.lockText }
                        MouseArea {
                            id: powerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!powerButton.confirming) {
                                    root.confirmAction = powerButton.modelData.id
                                    root.armedAt = Date.now()
                                    confirmReset.restart()
                                } else if (Date.now() - root.armedAt >= Animations.confirmGuard) {
                                    root.confirmAction = ""
                                    root.lockState.power(powerButton.modelData.id)
                                }
                            }
                        }
                    }
                    LockLabel {
                        Layout.alignment: Qt.AlignHCenter
                        // Armed, the button's own glyph turns into the tick; the word stays.
                        text: powerButton.modelData.label
                        color: Colors.lockMuted
                        role: "caption"
                    }
                }
            }
        }
        Timer { id: confirmReset; interval: Animations.confirmTimeout; onTriggered: root.confirmAction = "" }
    }

    // ---- the blocks the grid can draw -------------------------------------
    // One per catalogue type, and each draws for the cell it was given rather
    // than being cut off at its edge. Nothing here is interactive.

    function blockFor(type) {
        switch (type) {
        case "clock": return clockBlock
        case "date": return dateBlock
        }
        return null
    }

    component LockLabel: ShellText {
        color: Colors.lockText
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Colors.lockBase
            shadowOpacity: Effects.lockClockShadow
            shadowBlur: 0.5
            shadowVerticalOffset: Effects.shadowOffset / 3
        }
    }

    Component {
        id: clockBlock
        Item {
            // The digits only: the date is a block of its own.
            LockClock {
                anchors.centerIn: parent
                backdrop: backdropGlass
                frame: lockGrid
                time: WallClock.minute
                pixelSize: LockLogic.clockSize(parent.width, parent.height)
            }
        }
    }

    Component {
        id: dateBlock
        Item {
            LockLabel {
                anchors.centerIn: parent
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: DateFormat.date(WallClock.minute, SettingsService.locale, gridW >= 2 ? "long" : "short")
                font.pixelSize: Typography.lockDateSize
                font.weight: Typography.semibold
            }
        }
    }
}
