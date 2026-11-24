import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.theme
import qs.services
import qs.shell.components
import "../notch" as NotchParts
import "../../services/notch/NotchLogic.js" as NotchLogic
import "../../services/lock/LockLogic.js" as LockLogic

// The lock screen's notch: where the desktop's notch is, in its size and its
// shape (attached with its ears, or the floating pill - which is also what a
// profile with a bar or with neither gets), and where the password goes.
// Closed it is the notch with a lock in it and nothing else. On the screen
// that takes the input it opens with the first key (or a click on it) into
// the field - the lock, the dots, the arrow - and grows downwards by whatever
// has to be said (Caps Lock, a locked account, the fingerprint). Every other screen keeps the closed one.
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

    readonly property bool attached: LockLogic.notchAttached(lockState.desktopMode, SettingsService.value("notch.shape"))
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
    // (`heldLength`), where the whole field shook under a line of words.
    readonly property int typedLength: showsInput ? Array.from(lockState.password).length : 0
    property int heldLength: 0
    readonly property int length: Math.max(typedLength, heldLength)
    // How far the dots stand from their place, mid-shake (LockTest reads it).
    readonly property real dotsShift: dotsOffset.x
    onTypedLengthChanged: if (typedLength > 0) heldLength = 0
    onShowsInputChanged: if (!showsInput) { shake.stop(); dotsOffset.x = 0; heldLength = 0; wanted = false }
    Connections {
        target: root.lockState
        // Before the password is cleared (LockScreen counts the shake first).
        function onShaking(dots) {
            if (!root.showsInput) return
            if (!Animations.motionEnabled) { dotsOffset.x = 0; return }
            root.heldLength = dots
            shake.restart()
        }
    }

    // Open: something is typed or checked, the key asks, something has to be
    // said, or the notch was clicked. The reader's plain "place your finger"
    // and the key's link open nothing - a lock that has them would never be
    // closed - and are there once it is open.
    property bool wanted: false
    readonly property bool speaking: lockState.status.length > 0 && !(lockState.fingerprintStage && lockState.fingerprint === "prompt")
    readonly property bool open: showsInput && (typedLength > 0 || heldLength > 0 || lockState.busy || lockState.keyPin
                                                || lockState.keyTouch || speaking || wanted)
    onOpenChanged: if (open) wantedRest.restart()
    // A notch opened by a click closes again when nothing came of it.
    Timer { id: wantedRest; interval: Animations.confirmTimeout * 3; onTriggered: root.wanted = false }
    readonly property bool hinting: open && hints.implicitHeight > 0
    // Closed it is a lock and its air, no wider.
    readonly property real closedWidth: Metrics.iconSm + sidePadding * 2
    readonly property real openWidth: Math.max(Metrics.lockFieldWidth, hints.implicitWidth) + sidePadding * 2
    NotchParts.NotchValue { id: bodyWidth; minimum: root.closedWidth; to: root.open ? root.openWidth : root.closedWidth }
    NotchParts.NotchValue { id: bodyHeight; minimum: root.restHeight
                 to: root.hinting ? root.restHeight + hints.implicitHeight + Metrics.spaceMd : root.restHeight }
    NotchParts.NotchValue { id: bodyRadius; minimum: root.restRadius; to: root.hinting ? Metrics.notchExpandedRadius : root.restRadius }
    readonly property var shape: NotchLogic.geometry(width / 2, bodyWidth.value, bodyHeight.value, Metrics.notchEar, bodyRadius.value)

    opacity: entrance
    transform: Translate { y: Animations.motionEnabled ? -(1 - root.entrance) * (root.restHeight + root.shapeTop) : 0 }

    Rectangle {
        visible: !root.attached
        x: root.shape.left
        y: root.shapeTop
        width: Math.max(0, root.shape.right - root.shape.left)
        height: Math.max(0, root.shape.bottom)
        radius: NotchLogic.pillRadius(height, root.restRadius, Metrics.notchExpandedRadius, root.hinting)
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

        // The lock: alone in the middle of a closed notch, the field's first
        // glyph in an open one.
        ShellIcon {
            id: lockGlyph
            anchors.verticalCenter: field.verticalCenter
            x: root.open ? root.sidePadding : (body.width - width) / 2
            // The reader waiting is said by its glyph in the closed notch.
            glyph: root.showsInput && root.lockState.keyStage ? Icons.securityKey
                : !root.open && root.showsInput && root.lockState.fingerprintStage ? "󰈷" : Icons.lock
            size: Metrics.iconSm
            color: Colors.notchMutedText
        }

        Item {
            id: field
            width: parent.width
            height: root.restHeight
            opacity: root.open ? 1 : 0
            visible: root.open || opacity > 0
            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }

            ShellText {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: root.sidePadding + Metrics.iconSm + Metrics.spaceSm
                anchors.rightMargin: root.sidePadding
                anchors.verticalCenter: parent.verticalCenter
                visible: root.open && root.length === 0
                // The key's conversation says what it waits for (LockScreen.keyStage):
                // typing the password into a PIN prompt costs one of the key's tries.
                // Short: the key's glyph stands before it.
                text: root.lockState.keyTouch ? "Touch the key"
                    : root.lockState.busy ? "Checking …"
                    : root.lockState.keyPin ? "PIN"
                    : "Enter password"
                role: "small"
                color: Colors.notchMutedText
            }

            ShellText {
                anchors.left: parent.left
                anchors.right: button.left
                anchors.leftMargin: root.sidePadding + Metrics.iconSm + Metrics.spaceSm
                anchors.rightMargin: Metrics.spaceSm
                anchors.verticalCenter: parent.verticalCenter
                visible: root.length > 0
                text: "•".repeat(Math.min(root.length, 24))
                color: Colors.notchText
                font.letterSpacing: Typography.captionTracking
                elide: Text.ElideLeft
                opacity: root.lockState.busy ? Effects.mutedOpacity : 1
                transform: Translate { id: dotsOffset }
            }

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
                opacity: root.typedLength > 0 && !root.lockState.busy ? 1 : 0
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
        }

        // The security key's way in and out, at the field's end while
        // nothing is typed: the lock while the key asks (to the password,
        // as Escape), the key after it (the key once more). A glyph, where
        // a row of words stood under the field. Only on a lock with a key.
        Rectangle {
            id: keySwitch
            objectName: "keySwitch"
            readonly property bool leaving: root.lockState.keyStage
            anchors.right: parent.right
            anchors.rightMargin: Metrics.spaceXs
            anchors.verticalCenter: field.verticalCenter
            width: field.height - Metrics.spaceXs * 2
            height: width
            radius: width / 2
            color: keyMouse.containsMouse ? Colors.lockButtonHover : "transparent"
            opacity: root.open && root.typedLength === 0 && !root.lockState.busy && (leaving || root.lockState.keyOffered) ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            ShellIcon {
                anchors.centerIn: parent
                glyph: keySwitch.leaving ? Icons.lock : Icons.securityKey
                size: Metrics.iconSm
                color: Colors.notchMutedText
            }
            MouseArea {
                id: keyMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: keySwitch.leaving ? root.lockState.leaveKey() : root.lockState.useKey()
            }
        }

        // A click opens the closed notch on the screen it is on (the click
        // brings the keyboard there too).
        MouseArea {
            anchors.fill: parent
            enabled: !root.open
            cursorShape: Qt.PointingHandCursor
            onClicked: { root.lockState.noteInput(root.screenName, true); root.wanted = true; wantedRest.restart() }
        }

        // What has to be said, under the field: nothing of it in red - a
        // wrong password is the dots' shake, and the rest is information.
        ColumnLayout {
            id: hints
            anchors.top: field.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Metrics.spaceXs
            opacity: root.hinting ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }

            // Status and Caps Lock, or the fingerprint's line (pam_fprintd).
            ShellText {
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: Metrics.lockMediaWidth
                visible: root.lockState.fingerprint.length === 0 && text.length > 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                // Nothing while the key asks: the field says PIN, then touch.
                text: root.lockState.keyStage ? ""
                    : root.lockState.status.length ? root.lockState.status : root.lockState.capsLock ? "Caps Lock is on" : ""
                color: Colors.notchMutedText
                role: "small"
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                visible: root.lockState.fingerprint.length > 0
                spacing: Metrics.spaceXs
                FingerprintGlyph {
                    Layout.preferredWidth: implicitWidth
                    Layout.preferredHeight: implicitHeight
                    size: Metrics.fingerprintLockGlyph
                    rippleCycles: Animations.fingerprintRippleCycles
                    mode: root.lockState.fingerprintStage ? "scanning" : "idle"
                    progress: root.lockState.fingerprintStage ? 1 : 0
                    retries: root.lockState.fingerprintMisses
                    color: Colors.notchText
                    trackColor: Colors.notchMutedText
                    errorColor: Colors.notchText
                    // After a timeout a click starts the reader again.
                    MouseArea {
                        anchors.fill: parent
                        enabled: !root.lockState.fingerprintStage
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.lockState.retryFingerprint()
                    }
                }
                ShellText {
                    Layout.maximumWidth: Metrics.lockMediaWidth - Metrics.fingerprintLockGlyph * 2
                    wrapMode: Text.Wrap
                    text: root.lockState.status
                    color: Colors.notchMutedText
                    role: "small"
                }
            }
            // Why the key is not asked, where its button would be
            // (LockScreen.keyNotice - few PIN tries left, or two wrong PINs).
            ShellText {
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: Metrics.lockMediaWidth
                visible: text.length > 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: root.lockState.keyNotice
                color: Colors.notchMutedText
                role: "small"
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
}
