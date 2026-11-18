import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "../../services/appearance/DateFormat.js" as DateFormat

Item {
    id: root
    property var instance: null
    property real scaleFactor: 1
    property string sizeClass: "small"
    property bool hovered: false
    property string alignment: "right"
    property bool inGroup: false
    // A bar that runs down the screen. "Sat, Sep 20" is three times wider
    // than a strip a pill wide, and there is no way to set it in one line
    // that is not a lie - so it becomes two, and the month is what goes.
    // On any day you are reading a bar you already know the month; the
    // weekday and the date are what you look at. The weekday sits above,
    // small and muted, with the day's number under it, which is what a date
    // on a vertical taskbar has always been.
    property bool vertical: false

    // The surface decides the ink: the notch is black in both themes, so a
    // widget placed there is handed its colours instead of the theme's.
    property color textColor: Colors.text
    property color mutedTextColor: Colors.mutedText
    // Black under it (the notch): the weekend's red takes its on-dark ink.
    property bool onDark: false

    // The look's date card (Typography.digitStyle "dots", a medium or large
    // cell lying across): the day's number large in dots, the weekday above
    // it at the right - in the danger ink on a weekend, as a calendar marks
    // Sundays - and the month as a small caption under it.
    readonly property bool cardFace: !vertical && Typography.digitStyle === "dots" && (sizeClass === "medium" || sizeClass === "large")
    readonly property bool weekend: clock.date.getDay() === 0 || clock.date.getDay() === 6
    implicitWidth: vertical ? stack.implicitWidth : cardFace ? card.implicitWidth : label.implicitWidth
    implicitHeight: vertical ? stack.implicitHeight : cardFace ? card.implicitHeight : label.implicitHeight

    SystemClock { id: clock; precision: SystemClock.Minutes; enabled: WallClock.ticking }

    Column {
        id: card
        visible: root.cardFace
        spacing: Metrics.spaceXs
        Text {
            anchors.right: parent.right
            text: SettingsService.locale.toString(clock.date, "ddd")
            color: root.weekend ? (root.onDark ? Colors.dangerOnDark : Colors.danger) : root.mutedTextColor
            font.family: Typography.labelFamily
            font.pixelSize: Typography.captionSize * root.scaleFactor
            font.weight: Typography.semibold
            font.capitalization: Font.AllUppercase
            font.letterSpacing: Typography.captionTracking
            textFormat: Text.PlainText
            renderType: Typography.renderType
        }
        DigitText {
            text: SettingsService.locale.toString(clock.date, "d")
            color: root.textColor
            pixelSize: (root.sizeClass === "large" ? Typography.dateCardLarge : Typography.dateCard) * root.scaleFactor
            gapRatio: Typography.dotGapHeavy
        }
        Text {
            text: SettingsService.locale.toString(clock.date, "MMMM")
            color: root.mutedTextColor
            font.family: Typography.labelFamily
            font.pixelSize: Typography.captionSize * root.scaleFactor
            font.capitalization: Font.AllUppercase
            font.letterSpacing: Typography.captionTracking
            textFormat: Text.PlainText
            renderType: Typography.renderType
        }
    }

    Text {
        id: label
        visible: !root.vertical && !root.cardFace
        text: DateFormat.date(clock.date, SettingsService.locale, (root.sizeClass === "small" || root.sizeClass === "icon") ? "short" : "long", SettingsService.dateOrder, SettingsService.shortDateNumbers)
        color: root.textColor
        font.family: Typography.family
        font.pixelSize: (root.sizeClass === "large" ? Typography.headlineSize
            : root.sizeClass === "medium" ? Typography.titleSize : Typography.bodyLargeSize) * root.scaleFactor
        font.weight: Typography.light
        textFormat: Text.PlainText
        renderType: Typography.renderType
    }

    Column {
        id: stack
        visible: root.vertical
        // No gap: the two lines are one date, and a row's worth of air
        // between them reads as two separate readouts.
        spacing: 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: SettingsService.locale.toString(clock.date, "ddd")
            color: root.mutedTextColor
            font.family: Typography.family
            font.pixelSize: Typography.smallSize * root.scaleFactor
            textFormat: Text.PlainText
            renderType: Typography.renderType
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: SettingsService.locale.toString(clock.date, "d")
            color: root.textColor
            font.family: Typography.family
            font.pixelSize: Typography.bodyLargeSize * root.scaleFactor
            font.weight: Typography.semibold
            font.features: { "tnum": 1 }
            textFormat: Text.PlainText
            renderType: Typography.renderType
        }
    }
}
