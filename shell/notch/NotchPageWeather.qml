import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/weather/WeatherLogic.js" as WeatherLogic

// The open notch's weather page. Now at the left, large: the sky's glyph and the
// temperature, today's highest and lowest under it. At the right the next four days: the
// day, its glyph, its lowest and highest, and between them its range as a bar on one scale
// for all four - cold blue to warm yellow - with today's now as a dot on it. The glyphs are
// coloured by what the sky does (Colors.weather*). Only what WeatherService has - the
// notch asks for a forecast older than ten minutes as it opens (Notch.qml) - and left out
// of the paging while it has nothing (Notch.qml `pageList`). The days are today's and on,
// whenever the forecast was fetched; today is the bold one with the dot for now, and only
// while the forecast is a few hours old at most. The days' short names are the one word.
Item {
    id: root
    required property var notch
    readonly property var bodyTypes: ["weather"]
    readonly property var current: WeatherService.current
    readonly property date now: WallClock.minute
    readonly property real todayStart: new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
    // A forecast kept from days ago (the cache has no age limit) starts at today, not at the
    // day it was fetched.
    readonly property var days: WeatherService.daily.filter(day => day && day.date instanceof Date
                                                            && day.date.getTime() >= todayStart).slice(0, 4)
    readonly property var span: WeatherLogic.tempSpan(days)
    function isToday(day) { return !!day && day.date instanceof Date && day.date.getTime() < todayStart + 86400000 }
    // The figure for now is a reading of the fetch's hour: on today's bar only while that
    // is recent.
    readonly property bool currentFresh: current !== null && WeatherService.updated !== null
        && now.getTime() - WeatherService.updated.getTime() < 2 * 3600000

    function ink(code, icon) {
        const kind = WeatherLogic.conditionKind(code, icon)
        return kind === "sun" ? Colors.weatherSun : kind === "rain" ? Colors.weatherRain
            : kind === "snow" ? Colors.weatherSnow : kind === "storm" ? Colors.weatherStorm : Colors.notchText
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        anchors.rightMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        spacing: Metrics.spaceXxl

        // ---- now ---------------------------------------------------------
        ColumnLayout {
            Layout.preferredWidth: Metrics.notchPageWeatherNow
            Layout.alignment: Qt.AlignVCenter
            spacing: Metrics.spaceXs
            ShellIcon {
                glyph: root.current ? root.current.icon : ""
                size: Metrics.notchPageWeatherIcon
                color: root.current ? root.ink(root.current.code, root.current.icon) : Colors.notchText
            }
            DigitText {
                text: root.current ? WeatherService.formatTemperature(root.current.temperature) : ""
                color: Colors.notchText
                pixelSize: Typography.headlineSize * 2.4
                weight: Typography.bold
            }
            RowLayout {
                visible: root.current !== null && root.current.max !== null
                spacing: Metrics.spaceSm
                ShellIcon { glyph: "󰁝"; size: Metrics.iconSm; color: Colors.notchMutedText }
                ShellText {
                    text: root.current ? WeatherService.formatTemperature(root.current.max) : ""
                    color: Colors.notchText
                    font.features: { "tnum": 1 }
                }
                ShellIcon { glyph: "󰁅"; size: Metrics.iconSm; color: Colors.notchMutedText }
                ShellText {
                    text: root.current ? WeatherService.formatTemperature(root.current.min) : ""
                    color: Colors.notchMutedText
                    font.features: { "tnum": 1 }
                }
            }
        }

        // ---- four days ---------------------------------------------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            Repeater {
                model: root.days
                RowLayout {
                    id: day
                    required property var modelData
                    required property int index
                    readonly property bool today: root.isToday(modelData)
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Metrics.spaceMd
                    ShellText {
                        Layout.preferredWidth: Metrics.notchPageWeatherDay
                        text: SettingsService.locale.toString(day.modelData.date, "ddd")
                        color: day.today ? Colors.notchText : Colors.notchMutedText
                        font.weight: day.today ? Typography.semibold : Typography.regular
                    }
                    ShellIcon {
                        Layout.preferredWidth: Metrics.iconLg
                        glyph: day.modelData.icon
                        size: Metrics.iconMd
                        color: root.ink(day.modelData.code, day.modelData.icon)
                    }
                    ShellText {
                        Layout.preferredWidth: Metrics.notchPageWeatherTemp
                        horizontalAlignment: Text.AlignRight
                        text: WeatherService.formatTemperature(day.modelData.min)
                        color: Colors.notchMutedText
                        font.features: { "tnum": 1 }
                    }
                    // The day's range on the four days' scale.
                    Item {
                        id: bar
                        Layout.fillWidth: true
                        implicitHeight: Metrics.notchPageMeter
                        readonly property real from: WeatherLogic.spanPart(day.modelData.min, root.span)
                        readonly property real to: WeatherLogic.spanPart(day.modelData.max, root.span)
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: Colors.notchTrack
                        }
                        // At least round: a narrow range at the warm end is
                        // moved in, not drawn past the track's end.
                        Rectangle {
                            width: Math.max(height, bar.width * (bar.to - bar.from))
                            x: Math.max(0, Math.min(bar.width - width, bar.width * bar.from))
                            height: parent.height
                            radius: height / 2
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: Colors.weatherRain }
                                GradientStop { position: 1; color: Colors.weatherSun }
                            }
                        }
                        // Now, on today's bar.
                        Rectangle {
                            visible: day.today && root.currentFresh
                            readonly property real at: root.current ? WeatherLogic.spanPart(root.current.temperature, root.span) : 0
                            width: bar.height + Metrics.spaceXs
                            height: width
                            radius: width / 2
                            x: Math.max(0, Math.min(bar.width - width, bar.width * at - width / 2))
                            anchors.verticalCenter: parent.verticalCenter
                            color: Colors.notchText
                            border.width: Metrics.spaceXxs
                            border.color: Colors.notch
                        }
                    }
                    ShellText {
                        Layout.preferredWidth: Metrics.notchPageWeatherTemp
                        text: WeatherService.formatTemperature(day.modelData.max)
                        color: Colors.notchText
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }
}
