import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.services
import qs.shell.components
import "../notch" as NotchParts
import "../../services/notch/NotchLogic.js" as NotchLogic
import "../../services/lock/LockLogic.js" as LockLogic
import "../../services/dock/DockLogic.js" as DockLogic

// The lock screen's notch: where the desktop's notch is, in its size and its
// shape (attached with its ears, or the floating pill - which is also what a
// profile with a bar or with neither gets, and a screen notch.screens leaves
// out), and where the password goes.
//
// It says everything in signs and nothing in words. Closed it is the notch
// with one glyph in it: a lock, the fingerprint while the reader waits, the
// key while the security key asks for its PIN or its touch. On the screen
// that takes the input it opens with the first key (or a click on it) and
// draws a dot per character in its middle. A wrong password is those dots
// shaking, a finger or a key that was refused the glyph shaking (with motion
// Reduced or Off they flash in the danger colour instead). Something else
// that went wrong - no PAM, no key found - is the glyph in the warning colour
// while it holds; a key the lock does not ask now is its switch so. The one
// thing told in a figure is a locked account's minutes (pam_faillock): the
// right password fails for that long, and nothing else would say why.
//
// Drawn here rather than by shell/notch: the lock is a process of its own and
// reads the settings, never NotchService, whose layout half belongs to the
// shell (LockScreen.readLayout says why).
Item {
    id: root
    required property var lockState
    // Whether this screen draws the field (LockLogic.showsInput).
    property bool showsInput: false
    property string screenName: ""
    // 0 → 1 as the lock screen comes in (LockFace.topIn).
    property real entrance: 1

    // Attached only on a screen the desktop's notch stands on (notch.screens,
    // as NotchService.notchScreens); a pill on the others.
    readonly property bool onNotchScreen: !screenName.length
        || DockLogic.screensFor(SettingsService.value("notch.screens"), lockState.screenNames).indexOf(screenName) >= 0
    readonly property bool attached: onNotchScreen && LockLogic.notchAttached(lockState.desktopMode, SettingsService.value("notch.shape"))
    readonly property real sizeScale: NotchLogic.sizeScale(NotchLogic.sizeName(SettingsService.value("notch.size")))
    readonly property int restHeight: Math.round(NotchLogic.bodySize(SettingsService.value("notch.bodyHeight"),
                                                                     NotchLogic.BODY_HEIGHT, Metrics.notchHeight) * sizeScale)
    readonly property real restRadius: NotchLogic.collapsedRadius(
        Math.round(NotchLogic.bodySize(SettingsService.value("notch.bodyRadius"), NotchLogic.BODY_RADIUS, Metrics.notchRadius)
                   * Metrics.cornerScale * sizeScale), restHeight)
    readonly property int shapeTop: NotchLogic.pillTop(attached ? "notch" : "pill", Metrics.notchPillMargin)
    readonly property int sidePadding: Metrics.spaceLg

    // What is typed, on the screen that draws it. A wrong password is
    // answered by its own dots: they stay for the shake and go after it
    // (`heldLength`).
    readonly property int typedLength: showsInput ? Array.from(lockState.password).length : 0
    property int heldLength: 0
    readonly property int length: Math.max(typedLength, heldLength)
    // The dots drawn (LockTest reads it), and how far they stand from their
    // place mid-shake.
    readonly property int dotCount: Math.min(length, Metrics.lockDotLimit)
    readonly property real dotsShift: dotsOffset.x
    onTypedLengthChanged: if (typedLength > 0) heldLength = 0
    onShowsInputChanged: if (!showsInput) { shake.stop(); dotsOffset.x = 0; heldLength = 0; wanted = false; refused = false }
    Connections {
        target: root.lockState
        // Before the password is cleared (LockScreen counts the shake first).
        function onShaking(dots) {
            if (!root.showsInput) return
            root.heldLength = dots
            if (!Animations.motionEnabled) { dotsOffset.x = 0; root.flash(); return }
            shake.restart()
        }
        // A finger or a key that was refused has no dots to shake: its glyph does.
        function onFingerprintMissesChanged() { root.nudge() }
        function onStatusIsErrorChanged() { if (root.lockState.statusIsError && root.length === 0) root.nudge() }
    }
    function nudge() {
        if (!showsInput) return
        if (Animations.motionEnabled) glyphShake.restart()
        else flash()
    }
    // Reduced and Off: no shake, the refused dots (or the glyph) in the danger
    // colour for a moment instead.
    property bool refused: false
    function flash() {
        refused = true
        refusedRest.restart()
    }
    Timer {
        id: refusedRest
        interval: Animations.lockRefusedFlash
        onTriggered: { root.refused = false; root.heldLength = 0 }
    }
    // Something went wrong that is not a lockout (no PAM, no key found, a
    // refused finger or key): the glyph in the warning colour while it holds.
    readonly property bool alert: showsInput && lockState.statusIsError && lockedMinutes < 0

    // A locked account's minutes, or -1 (LockLogic.lockoutMinutes).
    readonly property int lockedMinutes: showsInput ? lockState.lockoutLeft : -1
    // Open: something is typed or checked, the account is locked, or the
    // notch was clicked. The reader and the key open nothing - their glyph in
    // the closed notch says who is asking.
    property bool wanted: false
    readonly property bool open: showsInput && (length > 0 || lockState.busy || lockedMinutes >= 0 || wanted)
    onOpenChanged: if (open) wantedRest.restart()
    // A notch opened by a click closes again when nothing came of it.
    Timer { id: wantedRest; interval: Animations.confirmTimeout * 3; onTriggered: root.wanted = false }

    // Closed it is a glyph and its air, no wider.
    readonly property real closedWidth: Metrics.iconSm + sidePadding * 2
    NotchParts.NotchValue { id: bodyWidth; minimum: root.closedWidth; to: root.open ? Metrics.lockFieldWidth : root.closedWidth }
    readonly property var shape: NotchLogic.geometry(width / 2, bodyWidth.value, restHeight, Metrics.notchEar, restRadius)

    opacity: entrance
    transform: Translate { y: Animations.motionEnabled ? -(1 - root.entrance) * (root.restHeight + root.shapeTop) : 0 }

    Rectangle {
        visible: !root.attached
        x: root.shape.left
        y: root.shapeTop
        width: Math.max(0, root.shape.right - root.shape.left)
        height: Math.max(0, root.shape.bottom)
        radius: NotchLogic.pillRadius(height, root.restRadius, Metrics.notchExpandedRadius, false)
        color: Colors.notch
        border.width: Metrics.borderWidth
        border.color: Colors.notchPillOutline
    }
    Loader {
        anchors.fill: parent
        active: root.attached
        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                id: outline
                readonly property var shape: root.shape
                fillColor: Colors.notch
                strokeWidth: -1
                strokeColor: "transparent"
                startX: outline.shape.left - outline.shape.ear
                startY: 0
                PathArc {
                    x: outline.shape.left; y: outline.shape.ear
                    radiusX: outline.shape.ear; radiusY: outline.shape.ear
                    direction: PathArc.Clockwise
                }
                PathLine { x: outline.shape.left; y: outline.shape.bottom - outline.shape.radius }
                PathArc {
                    x: outline.shape.left + outline.shape.radius; y: outline.shape.bottom
                    radiusX: outline.shape.radius; radiusY: outline.shape.radius
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: outline.shape.right - outline.shape.radius; y: outline.shape.bottom }
                PathArc {
                    x: outline.shape.right; y: outline.shape.bottom - outline.shape.radius
                    radiusX: outline.shape.radius; radiusY: outline.shape.radius
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: outline.shape.right; y: outline.shape.ear }
                PathArc {
                    x: outline.shape.right + outline.shape.ear; y: 0
                    radiusX: outline.shape.ear; radiusY: outline.shape.ear
                    direction: PathArc.Clockwise
                }
            }
        }
    }

    // What the body holds, cut at its edge while it grows.
    Item {
        id: body
        x: root.shape.left
        y: root.shapeTop
        width: Math.max(0, root.shape.right - root.shape.left)
        height: Math.max(0, root.shape.bottom)
        clip: true

        // Who is asking, in the middle while nothing is typed: the lock, the
        // reader, the key (which breathes while it waits for its touch).
        ShellIcon {
            id: stateGlyph
            objectName: "stateGlyph"
            anchors.centerIn: parent
            visible: opacity > 0
            opacity: root.length === 0 && root.lockedMinutes < 0 ? (keyBreath.running ? keyBreath.level : 1) : 0
            glyph: root.showsInput && root.lockState.keyStage ? Icons.securityKey
                : root.showsInput && root.lockState.fingerprintStage ? "󰈷" : Icons.lock
            size: Metrics.iconSm
            color: root.refused ? Colors.dangerOnDark : root.alert ? Colors.warningOnDark
                : root.lockState.busy ? Colors.notchSubtleText : Colors.notchMutedText
            transform: Translate { id: glyphOffset }
            Behavior on opacity { enabled: !keyBreath.running; NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
        }
        SequentialAnimation {
            id: keyBreath
            property real level: 1
            running: root.showsInput && root.lockState.keyTouch && Animations.motionEnabled
            loops: Animation.Infinite
            NumberAnimation { target: keyBreath; property: "level"; to: Effects.mutedOpacity; duration: Animations.lockBreath / 2; easing.type: Animations.easingBreathe }
            NumberAnimation { target: keyBreath; property: "level"; to: 1; duration: Animations.lockBreath / 2; easing.type: Animations.easingBreathe }
            onRunningChanged: if (!running) level = 1
        }

        // A locked account: how long, in the one figure this notch draws.
        Row {
            anchors.centerIn: parent
            visible: root.lockedMinutes >= 0 && root.length === 0
            spacing: Metrics.spaceXs
            ShellIcon { anchors.verticalCenter: parent.verticalCenter; glyph: Icons.busy; size: Metrics.iconSm; color: Colors.notchMutedText }
            DigitText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.lockedMinutes > 0
                text: String(root.lockedMinutes)
                pixelSize: Typography.smallSize
                color: Colors.notchMutedText
            }
        }

        // Caps Lock, while something is typed: its key's glyph at the left end.
        ShellIcon {
            anchors.left: parent.left
            anchors.leftMargin: root.sidePadding
            anchors.verticalCenter: parent.verticalCenter
            visible: root.typedLength > 0 && root.lockState.capsLock
            glyph: "󰘲"
            size: Metrics.iconSm
            color: Colors.notchMutedText
        }

        // The dots, in the middle: a fixed row of Metrics.lockDotLimit, each
        // shown or not. A Repeater over the count made every dot anew on each
        // key - all of them popped out of nothing again, the flicker. Now a
        // new dot fades and grows in at its place, a removed one goes the same
        // way, and the row glides to its new middle (its own half-width
        // eases, so the notch's growing body does not drag it). Emptied - a
        // refused password after its shake, Escape - the dots fade where
        // they stand, and the next first dot starts in the middle.
        Item {
            id: dots
            readonly property real step: Metrics.lockDot + Metrics.lockDotGap
            width: Math.max(0, root.dotCount * step - Metrics.lockDotGap)
            height: Metrics.lockDot
            property real half: 0
            property bool glide: false
            onWidthChanged: {
                if (width <= 0) { glide = false; return }
                // The first dot: in place at once (glide is still false).
                half = width / 2
                glide = true
            }
            Behavior on half { enabled: Animations.motionEnabled && dots.glide; NumberAnimation { duration: Animations.lockPop; easing.type: Animations.easing } }
            x: parent.width / 2 - half
            y: (parent.height - height) / 2
            opacity: root.lockState.busy ? Effects.mutedOpacity : 1
            transform: Translate { id: dotsOffset }
            Repeater {
                model: Metrics.lockDotLimit
                Rectangle {
                    required property int index
                    readonly property bool shown: index < root.dotCount
                    x: index * dots.step
                    width: Metrics.lockDot
                    height: width
                    radius: width / 2
                    color: root.refused ? Colors.dangerOnDark : Colors.lockDot
                    opacity: shown ? 1 : 0
                    scale: shown ? 1 : 0.5
                    visible: opacity > 0
                    Behavior on opacity { enabled: Animations.motionEnabled; NumberAnimation { duration: Animations.lockPop; easing.type: Animations.easing } }
                    Behavior on scale { enabled: Animations.motionEnabled; NumberAnimation { duration: Animations.lockPop; easing.type: Animations.easing } }
                }
            }
        }

        // Enter, for the pointer: an arrow at the right end once something is typed.
        Rectangle {
            id: button
            anchors.right: parent.right
            anchors.rightMargin: Metrics.spaceXs
            anchors.verticalCenter: parent.verticalCenter
            width: parent.height - Metrics.spaceXs * 2
            height: width
            radius: width / 2
            color: submitMouse.containsMouse ? Colors.lockButtonHover : Colors.notchButton
            scale: Animations.motionEnabled && submitMouse.pressed ? Effects.pressScale : 1
            opacity: root.open && root.typedLength > 0 && !root.lockState.busy ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            Behavior on scale { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }
            ShellIcon { anchors.centerIn: parent; glyph: "󰁔"; size: Metrics.iconSm; color: Colors.notchText }
            MouseArea {
                id: submitMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.lockState.submit()
            }
        }

        // The security key's way in and out, at the right end of an open
        // notch while nothing is typed: the lock while the key asks (to the
        // password, as Escape), the key after it (the key once more). Only on
        // a lock with a key. A key the lock does not ask now (few PIN tries,
        // two wrong PINs, tries unread: keyNotice) is its glyph in the warning
        // colour, and takes no click.
        Rectangle {
            id: keySwitch
            objectName: "keySwitch"
            readonly property bool leaving: root.lockState.keyStage
            readonly property bool held: !leaving && !root.lockState.keyOffered && root.lockState.keyNotice.length > 0
            anchors.right: parent.right
            anchors.rightMargin: Metrics.spaceXs
            anchors.verticalCenter: parent.verticalCenter
            width: parent.height - Metrics.spaceXs * 2
            height: width
            radius: width / 2
            color: keyMouse.containsMouse ? Colors.lockButtonHover : "transparent"
            opacity: root.open && root.typedLength === 0 && !root.lockState.busy && (leaving || held || root.lockState.keyOffered) ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            ShellIcon {
                anchors.centerIn: parent
                glyph: keySwitch.leaving ? Icons.lock : Icons.securityKey
                size: Metrics.iconSm
                color: keySwitch.held ? Colors.warningOnDark : Colors.notchMutedText
            }
            MouseArea {
                id: keyMouse
                anchors.fill: parent
                enabled: !keySwitch.held
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: keySwitch.leaving ? root.lockState.leaveKey() : root.lockState.useKey()
            }
        }

        // A click opens the closed notch on the screen it is on (the click
        // brings the keyboard there too); on the reader's glyph after a
        // timeout it starts the reader again.
        MouseArea {
            anchors.fill: parent
            enabled: !root.open
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.lockState.noteInput(root.screenName, true)
                if (root.lockState.fingerprint === "ended") root.lockState.retryFingerprint()
                root.wanted = true
                wantedRest.restart()
            }
        }
    }

    // Three fast swings at full amplitude, then back to rest (~0.4 s) - and
    // the dots that swung go with it.
    SequentialAnimation {
        id: shake
        NumberAnimation { target: dotsOffset; property: "x"; to: Metrics.shakeOffset; duration: Animations.shakeOut; easing.type: Animations.easingShake }
        NumberAnimation { target: dotsOffset; property: "x"; to: -Metrics.shakeOffset; duration: Animations.shakeSwing; easing.type: Animations.easingShake }
        NumberAnimation { target: dotsOffset; property: "x"; to: Metrics.shakeOffset; duration: Animations.shakeSwing; easing.type: Animations.easingShake }
        NumberAnimation { target: dotsOffset; property: "x"; to: 0; duration: Animations.shakeSwing; easing.type: Animations.easingShake }
        ScriptAction { script: root.heldLength = 0 }
    }
    SequentialAnimation {
        id: glyphShake
        NumberAnimation { target: glyphOffset; property: "x"; to: Metrics.shakeOffset / 2; duration: Animations.shakeOut; easing.type: Animations.easingShake }
        NumberAnimation { target: glyphOffset; property: "x"; to: -Metrics.shakeOffset / 2; duration: Animations.shakeSwing; easing.type: Animations.easingShake }
        NumberAnimation { target: glyphOffset; property: "x"; to: 0; duration: Animations.shakeSwing; easing.type: Animations.easingShake }
    }
}
