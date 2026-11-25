import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.shell.components
import qs.services

// small: icon and temperature. medium: plus condition and today's range.
// icon (pill bar): condition icon only.
// Hidden until a forecast exists (no location, disabled, first load).
// On a bar that runs down the screen this stacks: the glyph above the temperature.
GridLayout {
    id: root
    property bool vertical: false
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
    // The glyph's ink, which the notch hands its accent to when asked
    // (notch.accentGlyphs), as every WidgetBase glyph beside it (round 22:
    // the weather's stayed white among accent glyphs).
    property color glyphInk: textColor
    readonly property var current: WeatherService.current
    property bool hasData: current !== null
    readonly property bool detailed: sizeClass !== "small" && !inGroup
    // The condition line ends in "…" rather than running on: "Thunderstorm
    // with hail" and the day's range went past the edge of a narrow cell. Capped
    // like WidgetBase's labels, and by the room a surface that sizes its cells
    // grants (`availableWidth`, below zero none) less the glyph beside it.
    property int maxLabelWidth: 220
    property real availableWidth: -1
    readonly property real detailRoom: availableWidth < 0 ? Infinity
        : Math.max(0, availableWidth - (vertical ? 0 : weatherGlyph.implicitWidth + columnSpacing))

    columns: vertical ? 1 : 1000
    columnSpacing: Metrics.spaceSm * scaleFactor
    rowSpacing: Metrics.spaceSm * scaleFactor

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
            // Label-sized, so bold dots as every label-sized number beside it
            // (WidgetBase.digitBold): this one is no WidgetBase and was the
            // one thin reading in the strip (round 23). A headline is heavy.
            bold: !root.detailed
        }
        Text {
            visible: root.detailed && root.current !== null
            Layout.maximumWidth: Math.min(root.maxLabelWidth * root.scaleFactor, root.detailRoom)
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
