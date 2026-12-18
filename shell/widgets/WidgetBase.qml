import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.shell.components

// Common widget contract (set by whoever loads the widget: a pill, the notch's strip, a
// panel's tile) plus an icon + label row.
// Four steps, and each one shows something the one below it did not, rather than the same
// thing larger (`scaleFactor` grows the type):
// icon    the glyph alone (a pill bar set to icon, a one-step grid cell)
// small   the glyph and the value: "42%", an SSID, a track
// medium  the name in front of it, readable without knowing the glyphs
// large   and the meter or the detail line, for a widget that has one
// A widget that has nothing more to say leaves `name`, `meter` and `detail` unset and stops
// growing; the registry says per type which sizes it offers.
GridLayout {
    id: root
    property var instance: null
    property real scaleFactor: 1
    property string sizeClass: "small"
    property bool hovered: false
    property string alignment: "right"
    property bool inGroup: false
    // "icon" (pill bar, icon only) hides the label.
    readonly property bool iconOnly: sizeClass === "icon"
    // Set to false when there is nothing to show; the frame then hides itself.
    property bool hasData: true
    // The surface a widget is drawn on decides its ink. The notch is black in both themes,
    // so a widget placed there is handed the notch's colours instead of inheriting text
    // that disappears into it in the light theme.
    property color textColor: Colors.text
    property color mutedTextColor: Colors.mutedText
    // The glyph's neutral ink: what `iconColor` is when there is no state to
    // show. The text's colour unless the surface says otherwise - the notch
    // hands its accent here. A widget whose
    // glyph shows a state (charging, low, unread) colours that state itself and
    // falls back to this, so a surface sets the ink and never `iconColor`:
    // setting that from outside would paint over a warning.
    property color glyphInk: textColor
    // The surface stays dark whatever the theme (the notch hands `true`): a state then
    // wears its on-dark colour, since the light theme's success, danger and accent inks are
    // made for light panels. The widgets colour their states with these instead of the
    // theme's tokens directly.
    property bool onDark: false
    // A good state (charging, a tunnel up) is the green.
    readonly property color successInk: onDark ? Colors.successOnDark : Colors.success
    readonly property color dangerInk: onDark ? Colors.dangerOnDark : Colors.danger
    readonly property color warningInk: onDark ? Colors.warningOnDark : Colors.warning
    readonly property color accentInk: onDark ? Colors.notchAccent : Colors.accentForeground
    // A level in the accent, and a level in a good state. On a light panel the accent as a
    // fill is its 3:1 line (Colors.accentFill): the shipped teal itself is 1.08:1 on a
    // light card. On the notch, the accent made for black. Every level widget draws in it.
    readonly property color levelFill: onDark ? Colors.notchAccent : Colors.accentFill
    readonly property color successFill: onDark ? Colors.successOnDark : Colors.success
    // The groove behind the meter. The theme's track is made to sit on a
    // panel; on the black notch it disappears, so the notch hands its own.
    property color trackColor: Colors.track
    property string icon: ""
    property color iconColor: glyphInk
    // A widget may draw its glyph instead of naming one - a signal strength
    // as rising bars, a battery lying down - when the item it is placed as
    // asks for it (`options.glyph`, read by the widget itself). It takes the
    // icon's place; the icon's colour is the widget's to use inside it.
    property Component glyph: null
    property string label: ""
    // A longer label (or detail line) ends in "…".
    property int maxLabelWidth: 220
    // What the widget is called, shown from `medium` up. Not the value.
    property string name: ""
    // A second line of value, shown at `large`: what is left, how long, where.
    property string detail: ""
    // A ratio between 0 and 1 drawn as a small bar from `medium` up. Below
    // zero there is none, which is most widgets.
    property real meter: -1
    property color meterColor: levelFill

    readonly property bool showsLabel: label.length > 0 && !iconOnly
    readonly property bool showsName: !iconOnly && !inGroup
        && (sizeClass === "medium" || sizeClass === "large") && name.length > 0
    readonly property bool showsMeter: !iconOnly && !inGroup
        && (sizeClass === "medium" || sizeClass === "large") && meter >= 0
    readonly property bool showsDetail: !iconOnly && !inGroup
        && sizeClass === "large" && detail.length > 0

    readonly property real labelCap: maxLabelWidth * scaleFactor

    // One line: a count nothing will reach.
    columns: 1000
    columnSpacing: Metrics.spaceXs * scaleFactor

    Loader {
        id: glyphSlot
        visible: root.glyph !== null
        active: root.glyph !== null
        Layout.alignment: Qt.AlignVCenter
        sourceComponent: root.glyph
    }
    Text {
        id: iconText
        visible: root.icon.length > 0 && root.glyph === null
        Layout.alignment: Qt.AlignVCenter
        text: root.icon
        color: root.iconColor
        font.family: Typography.iconFamily
        font.pixelSize: Typography.titleSize * root.scaleFactor
        textFormat: Text.PlainText
        renderType: Typography.renderType
    }
    // The name goes in front of the value, muted, so the value is still what
    // the eye lands on.
    Text {
        id: nameText
        visible: root.showsName
        Layout.alignment: Qt.AlignVCenter
        text: root.name
        color: root.mutedTextColor
        font.family: Typography.family
        font.weight: Typography.regular
        font.pixelSize: Typography.bodyLargeSize * root.scaleFactor
        textFormat: Text.PlainText
        renderType: Typography.renderType
    }
    Text {
        id: labelText
        visible: root.showsLabel
        Layout.alignment: Qt.AlignVCenter
        Layout.maximumWidth: root.labelCap
        text: root.label
        elide: Text.ElideRight
        color: root.textColor
        font.family: Typography.family
        font.weight: Typography.regular
        font.pixelSize: Typography.bodyLargeSize * root.scaleFactor
        font.features: { "tnum": 1 }
        // Plain, always: a label is often somebody else's string - a window title, an SSID,
        // a device name - and the default format renders one that looks like markup, <img
        // src=...> and all (a web page's title could make the shell fetch the address it
        // named).
        textFormat: Text.PlainText
        renderType: Typography.renderType
    }
    Rectangle {
        id: meterBar
        visible: root.showsMeter
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: Metrics.widgetMeterWidth * root.scaleFactor
        implicitHeight: Metrics.widgetMeterHeight * root.scaleFactor
        // Flattened with the shell's corners, as every level.
        radius: Metrics.pillRadius(height)
        color: root.trackColor
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, root.meter))
            height: parent.height
            radius: parent.radius
            color: root.meterColor
        }
    }
    Text {
        id: detailText
        visible: root.showsDetail
        Layout.alignment: Qt.AlignVCenter
        Layout.maximumWidth: root.labelCap
        text: root.detail
        elide: Text.ElideRight
        color: root.mutedTextColor
        font.family: Typography.family
        font.weight: Typography.regular
        font.pixelSize: Typography.smallSize * root.scaleFactor
        textFormat: Text.PlainText
        renderType: Typography.renderType
    }
}
