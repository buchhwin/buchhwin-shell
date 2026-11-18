import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "../../services/time/DayLogic.js" as Day

// How far the day has gone: a row of 24 dots, one an hour, lit up to the one
// running, and under it the share and what is left ("62 % · 9h 07m left").
// It reads a minute clock (the wall clock's jump detector keeps it right
// after a suspend) and draws nothing in between.
Item {
    id: root
    property var instance: null
    property real scaleFactor: 1
    property string sizeClass: "small"
    property bool hovered: false
    property string alignment: "right"
    property bool inGroup: false
    property bool vertical: false
    property color textColor: Colors.text
    property color mutedTextColor: Colors.mutedText
    property color trackColor: Colors.track

    SystemClock { id: clock; precision: SystemClock.Minutes; enabled: WallClock.ticking }
    readonly property int lit: Day.hoursLit(clock.date)
    readonly property real dot: Metrics.dayProgressDot * scaleFactor
    readonly property bool showsText: !inGroup && sizeClass !== "icon"

    implicitWidth: dots.implicitWidth
    implicitHeight: dots.implicitHeight + (showsText ? caption.implicitHeight + Metrics.spaceXs : 0)

    Accessible.role: Accessible.ProgressBar
    Accessible.name: "Day " + Day.percentText(clock.date) + ", " + Day.remainingText(clock.date) + " left"

    Row {
        id: dots
        spacing: Math.round(root.dot * 0.5)
        Repeater {
            model: Day.HOURS
            Rectangle {
                required property int index
                width: root.dot
                height: root.dot
                radius: width / 2
                color: index < root.lit ? root.textColor : root.trackColor
            }
        }
    }
    ShellText {
        id: caption
        visible: root.showsText
        anchors.top: dots.bottom
        anchors.topMargin: Metrics.spaceXs
        text: "Day " + Day.percentText(clock.date) + " · " + Day.remainingText(clock.date) + " left"
        color: root.mutedTextColor
        role: "caption"
        font.pixelSize: Typography.captionSize * root.scaleFactor
    }
}
