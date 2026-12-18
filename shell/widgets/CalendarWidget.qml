import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/appearance/TimeFormat.js" as TimeFormat

// Next of today's remaining events. small: one line; medium: up to three
// events. Hidden when nothing else happens today.
ColumnLayout {
    id: root
    readonly property CalendarDemand calendarDemand: CalendarDemand {}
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
    // A surface that stays dark in both themes (the notch): a running event
    // takes the accent made for black, not the light theme's darker one.
    property bool onDark: false
    readonly property color accentInk: onDark ? Colors.notchAccent : Colors.accentForeground
    readonly property var remaining: CalendarService.remainingToday(WallClock.minute)
        .filter(event => !event.allDay)
    readonly property var shown: remaining.slice(0,
        sizeClass === "medium" && !inGroup ? 3 : 1)
    property bool hasData: shown.length > 0

    spacing: Metrics.spaceXxs * scaleFactor


    Repeater {
        model: root.shown
        RowLayout {
            id: row
            required property var modelData
            required property int index
            readonly property bool running: modelData.start <= WallClock.minute
            Layout.alignment: root.alignment === "left" ? Qt.AlignLeft
                : root.alignment === "center" ? Qt.AlignHCenter : Qt.AlignRight
            // WidgetBase's gap between the glyph and the value.
            spacing: Metrics.spaceXs * root.scaleFactor

            Text {
                visible: row.index === 0
                Layout.alignment: Qt.AlignVCenter
                text: "󰸗"
                color: row.running ? root.accentInk : root.textColor
                font.family: Typography.iconFamily
                font.pixelSize: Typography.titleSize * root.scaleFactor
                textFormat: Text.PlainText
                renderType: Typography.renderType
            }
            Text {
                Layout.alignment: Qt.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                text: row.running ? "Now"
                    : TimeFormat.time(row.modelData.start, SettingsService.twelveHourClock, ":")
                color: row.running ? root.accentInk : root.mutedTextColor
                font.family: Typography.family
                font.weight: Typography.regular
                font.pixelSize: Typography.bodySize * root.scaleFactor
                font.features: { "tnum": 1 }
                textFormat: Text.PlainText
                renderType: Typography.renderType
            }
            Text {
                visible: root.sizeClass !== "icon"
                Layout.maximumWidth: 220 * root.scaleFactor
                // Plain: an event title can come from whoever sent the
                // invitation, and the default format renders markup
                // (WidgetBase).
                text: row.modelData.title
                elide: Text.ElideRight
                color: root.textColor
                font.family: Typography.family
                font.weight: Typography.regular
                font.pixelSize: Typography.bodyLargeSize * root.scaleFactor
                textFormat: Text.PlainText
                renderType: Typography.renderType
            }
        }
    }
}
