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
Item {
    id: root
    required property var notch
    readonly property var bodyTypes: ["timer"]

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
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: Metrics.spaceXxs
                    ShellIcon {
                        Layout.alignment: Qt.AlignHCenter
                        glyph: "󰔛"
                        size: Metrics.iconSm
                        color: root.run ? Colors.notchAccent : Colors.notchMutedText
                    }
                    DigitText {
                        Layout.alignment: Qt.AlignHCenter
                        text: TimerLogic.remainingText(root.remaining)
                        color: Colors.notchText
                        opacity: root.run ? 1 : Effects.disabledOpacity
                        pixelSize: Typography.headlineSize * 1.4
                        weight: Typography.bold
                        bold: true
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
                        onClicked: TimerService.start(modelData * 60)
                    }
                }
                NotchPageButton {
                    glyph: Icons.stop
                    name: "Stop the timer"
                    enabledState: root.run !== null
                    onClicked: TimerService.stop("timer")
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
