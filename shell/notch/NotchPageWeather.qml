import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/weather/WeatherLogic.js" as WeatherLogic
import "../../services/appearance/TimeFormat.js" as TimeFormat

// The open notch's weather page (round 26): now, the next hours and three
// days, the glyphs coloured by what the sky does (Colors.weather*: the sun
// yellow, rain blue, snow ice, a storm violet; clouds stay white). Only
// what WeatherService already has - opening the page fetches nothing - and
// left out of the paging while it has nothing (Notch.qml `pageList`).
// Numbers and glyphs; the days' short names are the one word.
// The dashboard's HourlyStrip and DailyForecast are the panels' cards in
// their theme; this is the same data in the notch's inks.
Item {
    id: root
    required property var notch
    readonly property var bodyTypes: ["weather"]
    readonly property var current: WeatherService.current
    readonly property var hours: WeatherService.sampleHours(3, 8)
    readonly property var days: WeatherService.daily.slice(0, 3)

    function ink(code, icon) {
        const kind = WeatherLogic.conditionKind(code, icon)
        return kind === "sun" ? Colors.weatherSun : kind === "rain" ? Colors.weatherRain
            : kind === "snow" ? Colors.weatherSnow : kind === "storm" ? Colors.weatherStorm : Colors.notchText
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        anchors.rightMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        spacing: Metrics.spaceLg

        // Now, large, and the three days beside it.
        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceMd
            ShellIcon {
                Layout.alignment: Qt.AlignVCenter
                glyph: root.current ? root.current.icon : ""
                size: Metrics.iconXl
                color: root.current ? root.ink(root.current.code, root.current.icon) : Colors.notchText
            }
            DigitText {
                Layout.alignment: Qt.AlignVCenter
                text: root.current ? WeatherService.formatTemperature(root.current.temperature) : ""
                color: Colors.notchText
                pixelSize: Typography.headlineSize * 2
                weight: Typography.bold
                bold: true
            }
            Item { Layout.fillWidth: true }
            Repeater {
                model: root.days
                ColumnLayout {
                    id: day
                    required property var modelData
                    Layout.preferredWidth: Metrics.notchPageForecastDay
                    Layout.alignment: Qt.AlignVCenter
                    spacing: Metrics.spaceXxs
                    ShellText {
                        Layout.alignment: Qt.AlignHCenter
                        text: SettingsService.locale.toString(day.modelData.date, "ddd")
                        role: "caption"
                        color: Colors.notchMutedText
                    }
                    ShellIcon {
                        Layout.alignment: Qt.AlignHCenter
                        glyph: day.modelData.icon
                        size: Metrics.iconMd
                        color: root.ink(day.modelData.code, day.modelData.icon)
                    }
                    ShellText {
                        Layout.alignment: Qt.AlignHCenter
                        text: WeatherService.formatTemperature(day.modelData.max)
                        role: "small"
                        color: Colors.notchText
                        font.features: { "tnum": 1 }
                    }
                    ShellText {
                        Layout.alignment: Qt.AlignHCenter
                        text: WeatherService.formatTemperature(day.modelData.min)
                        role: "caption"
                        color: Colors.notchMutedText
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }

        // The next day in three-hour steps, as the dashboard's strip.
        RowLayout {
            id: hourRow
            Layout.fillWidth: true
            spacing: 0
            Repeater {
                model: root.hours
                ColumnLayout {
                    id: hour
                    required property var modelData
                    Layout.preferredWidth: Math.floor((root.width - (Metrics.notchExpandedPadding + Metrics.notchSimpleSide) * 2) / Math.max(1, root.hours.length))
                    spacing: Metrics.spaceXxs
                    ShellText {
                        Layout.alignment: Qt.AlignHCenter
                        text: TimeFormat.hourLabel(hour.modelData.time, SettingsService.twelveHourClock)
                        role: "caption"
                        color: Colors.notchMutedText
                        font.features: { "tnum": 1 }
                    }
                    ShellIcon {
                        Layout.alignment: Qt.AlignHCenter
                        glyph: hour.modelData.icon
                        size: Metrics.iconMd
                        color: root.ink(hour.modelData.code, hour.modelData.icon)
                    }
                    ShellText {
                        Layout.alignment: Qt.AlignHCenter
                        text: WeatherService.formatTemperature(hour.modelData.temperature)
                        role: "small"
                        color: Colors.notchText
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }
}
