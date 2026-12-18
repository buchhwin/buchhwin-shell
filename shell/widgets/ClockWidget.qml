import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "../../services/appearance/TimeFormat.js" as TimeFormat
import "../../services/appearance/DateFormat.js" as DateFormat

// The clock, in 24 or 12 hours (SettingsService.twelveHourClock). small: time
// (date on hover), medium: time and short date,
// large: time, weekday and date.
Item {
    id: root
    property var instance: null
    property real scaleFactor: 1
    property string sizeClass: "small"
    property bool hovered: false
    property string alignment: "right"
    property bool inGroup: false
    // The surface decides the ink: the notch is black in both themes, so a
    // widget placed there is handed its colours instead of the theme's.
    property color textColor: Colors.text
    property color mutedTextColor: Colors.mutedText
    readonly property int textAlign: alignment === "left" ? Text.AlignLeft : alignment === "center" ? Text.AlignHCenter : Text.AlignRight
    readonly property bool showHoverDate: sizeClass === "small" && hovered && !inGroup
    // In groups and pills the clock is compact: "23:45", semibold.
    readonly property real timeSize: (inGroup ? Typography.bodyLargeSize + Metrics.spaceXxs
        : sizeClass === "large" ? Typography.clockLarge
        : sizeClass === "medium" ? Typography.clockMedium : Typography.clockSmall) * scaleFactor

    // Which lines are there, as their own conditions rather than read back from `visible`:
    // that is false under any hidden parent too, and the notch hides its content under a
    // fullscreen window - the clock's size would shrink behind the hidden surface and
    // spring back on the way out.
    readonly property bool detailShown: sizeClass !== "small" || detail.opacity > 0
    readonly property bool secondaryShown: sizeClass === "large"

    implicitWidth: Math.max(time.implicitWidth, detailShown ? detail.implicitWidth : 0,
                            secondaryShown ? secondary.implicitWidth : 0)
    implicitHeight: time.implicitHeight
        + (detailShown ? detail.implicitHeight + Metrics.spaceXxs * scaleFactor : 0)
        + (secondaryShown ? secondary.implicitHeight : 0)

    // A DigitText, not a Text: tabular figures.
    DigitText {
        id: time
        width: root.width
        horizontalAlignment: root.textAlign
        text: root.inGroup ? TimeFormat.time(WallClock.minute, SettingsService.twelveHourClock, ":")
            : TimeFormat.time(WallClock.minute, SettingsService.twelveHourClock, " : ")
        color: root.textColor
        pixelSize: root.timeSize
        weight: root.inGroup ? Typography.semibold : Typography.clockWeight
        letterSpacing: root.inGroup ? Typography.pillClockTracking : 0
    }

    Text {
        id: detail
        anchors.top: time.bottom
        anchors.topMargin: Metrics.spaceXxs * root.scaleFactor
        width: root.width
        horizontalAlignment: root.textAlign
        visible: root.detailShown
        opacity: root.sizeClass !== "small" || root.showHoverDate ? 1 : 0
        text: root.sizeClass === "medium"
            ? DateFormat.date(WallClock.minute, SettingsService.locale, "short")
            : root.sizeClass === "large" ? SettingsService.locale.toString(WallClock.minute, "dddd")
            : DateFormat.date(WallClock.minute, SettingsService.locale, "long")
        color: root.sizeClass === "large" ? root.textColor : root.mutedTextColor
        font.family: Typography.family
        font.pixelSize: (root.sizeClass === "large" ? Typography.headlineSize : Typography.bodySize) * root.scaleFactor
        font.weight: Typography.light
        textFormat: Text.PlainText
        renderType: Typography.renderType
        Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
    }

    Text {
        id: secondary
        anchors.top: detail.bottom
        width: root.width
        horizontalAlignment: root.textAlign
        visible: root.secondaryShown
        text: DateFormat.date(WallClock.minute, SettingsService.locale, "day")
        color: root.mutedTextColor
        font.family: Typography.family
        font.pixelSize: Typography.titleSize * root.scaleFactor
        font.weight: Typography.light
        textFormat: Text.PlainText
        renderType: Typography.renderType
    }
}
