import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/weather/WeatherLogic.js" as WeatherLogic

// Seven-day forecast: weekday, icon, rain chance and a min/max bar scaled to
// the whole week.
CardSection {
    id: root
    // The place's day now (its UTC offset when the forecast has one, else this computer's):
    // the minute is read, the key changes once a day.
    readonly property string today: {
        const now = WallClock.minute
        const offset = WeatherService.model ? WeatherService.model.utcOffset : null
        if (typeof offset !== "number") return dayKey(now)
        const there = new Date(now.getTime() + offset * 1000)
        return dayKey(new Date(there.getUTCFullYear(), there.getUTCMonth(), there.getUTCDate()))
    }
    function dayKey(date) {
        return date.getFullYear() * 10000 + (date.getMonth() + 1) * 100 + date.getDate() + ""
    }
    // From today on: a forecast kept from an earlier day (offline, or read from the cache)
    // starts with days that are over.
    readonly property var days: WeatherService.daily.filter(day => !(day.date instanceof Date) || dayKey(day.date) >= today)
    function dayLabel(day) {
        return day.date instanceof Date && dayKey(day.date) === today ? "Today" : SettingsService.locale.toString(day.date, "ddd")
    }
    readonly property real weekMin: days.reduce((low, day) => day.min === null ? low : Math.min(low, day.min), Infinity)
    readonly property real weekMax: days.reduce((high, day) => day.max === null ? high : Math.max(high, day.max), -Infinity)
    readonly property real span: Math.max(1, weekMax - weekMin)
    visible: days.length > 0
    padding: Metrics.spaceMd
    spacing: Metrics.spaceXxs

    // Beside the hourly strip the forecast is half as wide, and the rain
    // chance is the one column that can go: the bar carries the day's shape.
    readonly property bool narrow: width > 0 && width < Metrics.forecastNarrowWidth
    // How many days the card has room for, from the first (-1: all of them, the popup), so
    // a short dashboard cell does not clip the card (WeatherCard.dailyRows); the bars stay
    // scaled to the whole week.
    property int maxRows: -1
    // One day's row as drawn, for the caller that counts how many fit: read
    // from the first row, which is there whenever the card shows, so it does
    // not depend on how many rows are shown.
    property real rowPitch: 0

    Repeater {
        model: root.maxRows < 0 ? root.days : root.days.slice(0, root.maxRows)
        RowLayout {
            id: dayRow
            required property var modelData
            required property int index
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            onImplicitHeightChanged: if (dayRow.index === 0) root.rowPitch = dayRow.implicitHeight
            Component.onCompleted: if (dayRow.index === 0) root.rowPitch = dayRow.implicitHeight

            ShellText {
                Layout.minimumWidth: Metrics.forecastDayWidth
                text: root.dayLabel(dayRow.modelData)
                role: "small"
            }
            ShellIcon { Layout.preferredWidth: Metrics.iconLg; glyph: dayRow.modelData.icon; size: Metrics.iconSm; color: Colors.text }
            ShellText {
                visible: !root.narrow
                Layout.minimumWidth: Metrics.iconXl + Metrics.spaceMd
                text: WeatherLogic.rainChanceText(dayRow.modelData.precipitation)  // digits: font - a row of a list
                role: "caption"
                color: Colors.accentForeground
                font.features: { "tnum": 1 }
            }
            ShellText {
                Layout.minimumWidth: Metrics.iconXl
                horizontalAlignment: Text.AlignRight
                text: WeatherService.formatTemperature(dayRow.modelData.min)
                role: "small"
                muted: true
                font.features: { "tnum": 1 }
            }
            Item {
                Layout.fillWidth: true
                Layout.minimumWidth: Metrics.forecastTempWidth
                implicitHeight: Metrics.progressTrack
                Rectangle {
                    anchors.fill: parent
                    radius: Metrics.pillRadius(height)
                    color: Colors.track
                }
                Rectangle {
                    visible: dayRow.modelData.min !== null && dayRow.modelData.max !== null
                    x: parent.width * (dayRow.modelData.min - root.weekMin) / root.span
                    width: Math.max(height, parent.width * (dayRow.modelData.max - dayRow.modelData.min) / root.span)
                    height: parent.height
                    radius: Metrics.pillRadius(height)
                    color: Colors.accentFill
                }
            }
            ShellText {
                Layout.minimumWidth: Metrics.iconXl
                text: WeatherService.formatTemperature(dayRow.modelData.max)
                role: "small"
                font.features: { "tnum": 1 }
            }
        }
    }
}
