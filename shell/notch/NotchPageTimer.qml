import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/timer/TimerLogic.js" as TimerLogic

// The open notch's timer page (round 26): the timer at the left - the time
// left and how much of it, started with a press on 5, 10 or 25 minutes and
// stopped with the square - and the stopwatch at the right, started, held
// and set back to nothing. Glyphs and numbers, no words.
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
        id: halves
        readonly property real half: Math.floor((width - spacing * 2 - Metrics.borderWidth) / 2)
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        anchors.rightMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        spacing: Metrics.spaceXl

        ColumnLayout {
            Layout.preferredWidth: halves.half
            Layout.maximumWidth: halves.half
            Layout.alignment: Qt.AlignVCenter
            spacing: Metrics.spaceMd
            ShellIcon {
                glyph: "󰔛"
                size: Metrics.iconMd
                color: root.run ? Colors.notchText : Colors.notchMutedText
            }
            DigitText {
                text: TimerLogic.remainingText(root.remaining)
                color: Colors.notchText
                opacity: root.run ? 1 : Effects.disabledOpacity
                pixelSize: Typography.headlineSize * 2
                weight: Typography.bold
                bold: true
            }
            // How much of it is left.
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Metrics.progressTrack
                radius: Metrics.pillRadius(height)
                color: Colors.notchTrack
                Rectangle {
                    width: parent.width * (root.run ? TimerLogic.fraction(root.remaining, root.run.total) : 0)
                    height: parent.height
                    radius: parent.radius
                    color: Colors.notchAccent
                }
            }
            RowLayout {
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
                    visible: root.run !== null
                    glyph: Icons.stop
                    name: "Stop the timer"
                    onClicked: TimerService.stop("timer")
                }
            }
        }

        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: Metrics.borderWidth
            color: Colors.notchFieldBorder
        }

        ColumnLayout {
            Layout.preferredWidth: halves.half
            Layout.maximumWidth: halves.half
            Layout.alignment: Qt.AlignVCenter
            spacing: Metrics.spaceMd
            ShellIcon {
                glyph: "󱎫"
                size: Metrics.iconMd
                color: TimerService.stopwatchRunning ? Colors.notchText : Colors.notchMutedText
            }
            DigitText {
                text: TimerLogic.stopwatchText(root.watched)
                color: Colors.notchText
                opacity: root.watched > 0 ? 1 : Effects.disabledOpacity
                pixelSize: Typography.headlineSize * 2
                weight: Typography.bold
                bold: true
            }
            // The timer's bar has its twin here, empty, so both halves stand
            // alike.
            Item { implicitHeight: Metrics.progressTrack }
            RowLayout {
                spacing: Metrics.spaceSm
                NotchPageButton {
                    solid: true
                    glyph: TimerService.stopwatchRunning ? Icons.pause : Icons.play
                    name: TimerService.stopwatchRunning ? "Hold the stopwatch" : "Start the stopwatch"
                    onClicked: TimerService.toggleStopwatch()
                }
                NotchPageButton {
                    glyph: Icons.reset
                    name: "Reset the stopwatch"
                    enabledState: root.watched > 0 || TimerService.stopwatchRunning
                    onClicked: TimerService.resetStopwatch()
                }
            }
        }
    }
}
