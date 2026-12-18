import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.shell.components
import qs.services

// small: icon and temperature. medium: plus condition and today's range.
// icon (pill bar): condition icon only.
// Hidden until a forecast exists (no location, disabled, first load).
RowLayout {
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
    // The glyph's ink, which the notch hands its accent to, as every
    // WidgetBase glyph beside it.
    property color glyphInk: textColor
    readonly property var current: WeatherService.current
    property bool hasData: current !== null
    readonly property bool detailed: sizeClass !== "small" && !inGroup
    // The condition line ends in "…" rather than running past the edge of a narrow cell,
    // capped like WidgetBase's labels.
    property int maxLabelWidth: 220

    // WidgetBase's gap between the glyph and the value, so the strip's readouts sit alike.
    spacing: Metrics.spaceXs * scaleFactor

    Component.onCompleted: WeatherService.track()
    Component.onDestruction: WeatherService.untrack()

    Text {
        id: weatherGlyph
        text: root.current ? root.current.icon : ""
        color: root.glyphInk
        font.family: Typography.iconFamily
        font.pixelSize: (root.detailed ? Typography.headlineSize : Typography.titleSize) * root.scaleFactor
        textFormat: Text.PlainText
        renderType: Typography.renderType
    }

    ColumnLayout {
        spacing: 0
        visible: root.sizeClass !== "icon"
        DigitText {
            text: root.current ? WeatherService.formatTemperature(root.current.temperature) : ""
            color: root.textColor
            pixelSize: (root.detailed ? Typography.headlineSize : Typography.bodyLargeSize) * root.scaleFactor
            weight: root.detailed ? Typography.light : Typography.regular
        }
        Text {
            visible: root.detailed && root.current !== null
            Layout.maximumWidth: root.maxLabelWidth * root.scaleFactor
            elide: Text.ElideRight
            text: root.current ? root.current.label + " · " + WeatherService.formatTemperature(root.current.max)
                + " / " + WeatherService.formatTemperature(root.current.min) : ""
            color: root.mutedTextColor
            font.family: Typography.family
            font.weight: Typography.regular
            font.pixelSize: Typography.smallSize * root.scaleFactor
            font.features: { "tnum": 1 }
            textFormat: Text.PlainText
            renderType: Typography.renderType
        }
    }
}
