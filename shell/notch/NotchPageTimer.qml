import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/timer/TimerLogic.js" as TimerLogic

// The open notch's timer page (round 26; its second look, 16.12. - the
// user: large and visual). Two rings side by side. The timer's empties as
// its time runs out, the time left large inside it, and beside it 5, 10
// and 25 minutes to start one and the square to stop it. The stopwatch's
// goes round once a minute, the time large inside it, and beside it start
// or hold and back to nothing. Glyphs and numbers, no words.
//
// The timer is TimerService's (the strip's chip, its end announced); a
// Focus session it may run beside is not this page's. The stopwatch is
// TimerService's too, in memory and without a clock of its own: this page
// reads it ten times a second while it runs and the page shows, and nothing
// at all otherwise.
//
// A time of its own (16.12., the user): a click on the timer's ring turns
// its number into a field - minutes, or m:ss (TimerLogic.fieldSeconds) -
// and Enter starts it, in place of a running one; a time that is none
// shakes. The keys are the notch's on that click as on the Notes page
// (Notch.qml `takesKeys`), `typing` while the field has them; Escape closes
// the notch, as anywhere on it, and a preset, the square or the keys going
// elsewhere end the field without starting anything.
Item {
    id: root
    required property var notch
    readonly property var bodyTypes: ["timer"]

    Binding {
        target: root.notch
        property: "typing"
        value: field.activeFocus
    }
    Component.onDestruction: root.notch.typing = false

    // The field gives the keys back to the page, whose parent hears Escape.
    function endField() { root.forceActiveFocus() }
    function startTimer(seconds) {
        endField()
        TimerService.start(seconds)
    }
    function takeField() {
        const seconds = TimerLogic.fieldSeconds(field.text)
        if (seconds > 0) startTimer(seconds)
        else if (field.text.trim().length === 0) endField()
        else refuse()
    }
    // A time that is none: the field shakes, or with motion off shows its
    // digits in the danger colour for a moment.
    property bool refused: false
    function refuse() {
        if (Animations.motionEnabled) shake.restart()
        else {
            refused = true
            refusedRest.restart()
        }
    }
    Timer {
        id: refusedRest
        interval: Animations.lockRefusedFlash
        onTriggered: root.refused = false
    }
    SequentialAnimation {
        id: shake
        NumberAnimation { target: fieldOffset; property: "x"; to: Metrics.shakeOffset / 2; duration: Animations.shakeOut; easing.type: Animations.easingShake }
        NumberAnimation { target: fieldOffset; property: "x"; to: -Metrics.shakeOffset / 2; duration: Animations.shakeSwing; easing.type: Animations.easingShake }
        NumberAnimation { target: fieldOffset; property: "x"; to: 0; duration: Animations.shakeSwing; easing.type: Animations.easingShake }
    }

    readonly property var run: TimerLogic.find(TimerService.runs, "timer")
    readonly property real remaining: run ? Math.max(0, run.endsAt - TimerService.now) : 0

    property real watched: TimerService.stopwatchElapsed()
    Connections {
        target: TimerService
        function onStopwatchChanged() { root.watched = TimerService.stopwatchElapsed() }
    }
    Timer {
        interval: 100
        repeat: true
        running: TimerService.stopwatchRunning
        onTriggered: root.watched = TimerService.stopwatchElapsed()
    }

    // The two halves, a hairline between them.
    RowLayout {
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        anchors.rightMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        spacing: Metrics.spaceXl

        // ---- the timer ---------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Metrics.spaceLg
            Item { Layout.fillWidth: true }
            NotchRing {
                implicitWidth: Metrics.notchRingLarge
                value: root.run ? TimerLogic.fraction(root.remaining, root.run.total) : 0
                // The whole ring is the press that opens the field: the I-beam
                // over it says it takes a time. A press held and moved still
                // turns the page (Notch.qml's DragHandler takes it).
                MouseArea {
                    anchors.fill: parent
                    enabled: !field.activeFocus
                    cursorShape: Qt.IBeamCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: "Set a time"
                    onClicked: {
                        field.text = ""
                        field.forceActiveFocus()
                    }
                }
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: Metrics.spaceXxs
                    ShellIcon {
                        Layout.alignment: Qt.AlignHCenter
                        glyph: "󰔛"
                        size: Metrics.iconSm
                        color: root.run || field.activeFocus ? Colors.notchAccent : Colors.notchMutedText
                    }
                    // The time left, or the field in its place - as large, so
                    // the number typed stands where the time will run.
                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: Math.max(timeLeft.implicitWidth, field.implicitWidth)
                        implicitHeight: timeLeft.implicitHeight
                        DigitText {
                            id: timeLeft
                            anchors.centerIn: parent
                            visible: !field.activeFocus
                            text: TimerLogic.remainingText(root.remaining)
                            color: Colors.notchText
                            opacity: root.run ? 1 : Effects.disabledOpacity
                            pixelSize: Typography.headlineSize * 1.4
                            weight: Typography.bold
                            bold: true
                        }
                        TextInput {
                            id: field
                            anchors.centerIn: parent
                            transform: Translate { id: fieldOffset }
                            opacity: activeFocus ? 1 : 0
                            validator: RegularExpressionValidator { regularExpression: TimerLogic.FIELD_PATTERN }
                            inputMethodHints: Qt.ImhPreferNumbers
                            horizontalAlignment: TextInput.AlignHCenter
                            color: root.refused ? Colors.dangerOnDark : Colors.notchText
                            selectionColor: Colors.notchAccent
                            selectedTextColor: Colors.notchAccentText
                            font.family: Typography.family
                            font.pixelSize: Typography.headlineSize * 1.4
                            font.weight: Typography.bold
                            font.features: { "tnum": 1 }
                            renderType: Typography.renderType
                            Accessible.role: Accessible.EditableText
                            Accessible.name: "Minutes"
                            onAccepted: root.takeField()
                            // The keys gone elsewhere (another window, the
                            // page turned) end the field: a later click on the
                            // notch must not find it still open.
                            onActiveFocusChanged: if (!activeFocus) {
                                focus = false
                                text = ""
                                shake.stop()
                                fieldOffset.x = 0
                            }
                        }
                    }
                }
            }
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: Metrics.spaceSm
                Repeater {
                    model: [5, 10, 25]
                    NotchPageButton {
                        required property int modelData
                        text: String(modelData)
                        name: modelData + " minutes"
                        onClicked: root.startTimer(modelData * 60)
                    }
                }
                NotchPageButton {
                    glyph: Icons.stop
                    name: "Stop the timer"
                    enabledState: root.run !== null
                    onClicked: {
                        root.endField()
                        TimerService.stop("timer")
                    }
                }
            }
            Item { Layout.fillWidth: true }
        }

        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: Metrics.borderWidth
            color: Colors.notchFieldBorder
        }

        // ---- the stopwatch -------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Metrics.spaceLg
            Item { Layout.fillWidth: true }
            NotchRing {
                implicitWidth: Metrics.notchRingLarge
                glides: false
                value: (root.watched % 60000) / 60000
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: Metrics.spaceXxs
                    ShellIcon {
                        Layout.alignment: Qt.AlignHCenter
                        glyph: "󱎫"
                        size: Metrics.iconSm
                        color: TimerService.stopwatchRunning ? Colors.notchAccent : Colors.notchMutedText
                    }
                    DigitText {
                        Layout.alignment: Qt.AlignHCenter
                        text: TimerLogic.stopwatchText(root.watched)
                        color: Colors.notchText
                        opacity: root.watched > 0 ? 1 : Effects.disabledOpacity
                        pixelSize: Typography.headlineSize * 1.4
                        weight: Typography.bold
                        bold: true
                    }
                }
            }
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: Metrics.spaceSm
                NotchPageButton {
                    large: true
                    solid: true
                    glyph: TimerService.stopwatchRunning ? Icons.pause : Icons.play
                    name: TimerService.stopwatchRunning ? "Hold the stopwatch" : "Start the stopwatch"
                    onClicked: TimerService.toggleStopwatch()
                }
                NotchPageButton {
                    Layout.alignment: Qt.AlignHCenter
                    glyph: Icons.reset
                    name: "Reset the stopwatch"
                    enabledState: root.watched > 0 || TimerService.stopwatchRunning
                    onClicked: TimerService.resetStopwatch()
                }
            }
            Item { Layout.fillWidth: true }
        }
    }
}
