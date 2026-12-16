import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/weather/WeatherLogic.js" as WeatherLogic

// The open notch's weather page (round 26; its second look, 16.12. - the
// user: large and visual). Now at the left, large: the sky's glyph and the
// temperature, today's highest and lowest under it. At the right the next
// four days as a phone's forecast has them: the day, its glyph, its lowest
// and highest, and between them its range as a bar on one scale for all
// four - cold blue to warm yellow - with today's now as a dot on it.
// The glyphs are coloured by what the sky does (Colors.weather*: the sun
// yellow, rain blue, snow ice, a storm violet; clouds stay white). Only
// what WeatherService already has - opening the page fetches nothing - and
// left out of the paging while it has nothing (Notch.qml `pageList`).
// Numbers and glyphs; the days' short names are the one word.
Item {
    id: root
    required property var notch
    readonly property var bodyTypes: ["weather"]
    readonly property var current: WeatherService.current
    readonly property var days: WeatherService.daily.slice(0, 4)
    readonly property var span: WeatherLogic.tempSpan(days)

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
                bold: true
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
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Metrics.spaceMd
                    ShellText {
                        Layout.preferredWidth: Metrics.notchPageWeatherDay
                        text: SettingsService.locale.toString(day.modelData.date, "ddd")
                        color: day.index === 0 ? Colors.notchText : Colors.notchMutedText
                        font.weight: day.index === 0 ? Typography.semibold : Typography.regular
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
                        Rectangle {
                            x: bar.width * bar.from
                            width: Math.max(height, bar.width * (bar.to - bar.from))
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
                            visible: day.index === 0 && root.current !== null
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
