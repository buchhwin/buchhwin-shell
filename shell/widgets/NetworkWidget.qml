import QtQuick
import qs.shell.widgets
import qs.shell.components
import qs.theme
import qs.services

WidgetBase {
    id: root
    icon: NetworkService.icon
    // No words: a wired connection is its drawn screen, Wi-Fi its glyph and a switch, as
    // the Bluetooth widget; the network's name is the detail of a large cell.
    label: ""
    detail: NetworkService.summary
    name: "Network"
    // An item may ask for bars (`options.glyph: "bars"`): four rising
    // bars in the accent, lit by signal strength, the rest in the muted ink.
    // Everywhere else the glyph stays the one the theme names.
    readonly property bool bars: instance !== null && instance.options !== undefined
        && instance.options !== null && instance.options.glyph === "bars"
    readonly property int barCount: 4
    readonly property int litBars: NetworkService.signalBars(barCount)
    // A wired connection is drawn: a screen on its stand, as Windows shows one (the font's
    // RJ45 jack and computer read as strangers).
    // Before the bars: a cable has no signal to show.
    readonly property bool wired: NetworkService.wiredConnected && !NetworkService.current
    glyph: wired ? wiredGlyph : bars ? barsGlyph : inGroup || iconOnly || !NetworkService.wifiAvailable ? null : wifiSwitched

    Component {
        id: wifiSwitched
        Row {
            spacing: Metrics.spaceSm * root.scaleFactor
            ShellIcon {
                anchors.verticalCenter: parent.verticalCenter
                glyph: NetworkService.icon
                size: Metrics.iconSm * root.scaleFactor
                color: root.iconColor
            }
            WidgetSwitch {
                anchors.verticalCenter: parent.verticalCenter
                scaleFactor: root.scaleFactor
                checked: NetworkService.wifiEnabled
                accessibleName: "Wi-Fi"
                onToggled: value => NetworkService.setWifiEnabled(value)
            }
        }
    }

    Component {
        id: wiredGlyph
        Item {
            implicitWidth: Metrics.wiredGlyphWidth * root.scaleFactor
            implicitHeight: Metrics.wiredGlyphHeight * root.scaleFactor
            readonly property real line: Math.max(1, Metrics.borderWidth * 1.5 * root.scaleFactor) // style: the glyph's stroke, as the battery's case
            // The screen.
            Rectangle {
                width: parent.width
                height: parent.height * 0.72
                radius: height / 5
                color: "transparent"
                border.width: parent.line
                border.color: root.iconColor
                // Connected without the internet: a "!" on the screen, as the Wi-Fi glyphs
                // and the bars carry one.
                Item {
                    visible: NetworkService.limited
                    anchors.centerIn: parent
                    width: parent.border.width
                    height: parent.height - parent.border.width * 2.5
                    Rectangle {
                        width: parent.width
                        height: parent.height - parent.width * 2
                        radius: width / 2
                        color: root.onDark ? Colors.warningOnDark : Colors.warning
                    }
                    Rectangle {
                        y: parent.height - height
                        width: parent.width
                        height: width
                        radius: width / 2
                        color: root.onDark ? Colors.warningOnDark : Colors.warning
                    }
                }
            }
            // Its neck and foot.
            Rectangle {
                x: (parent.width - width) / 2
                y: parent.height * 0.72
                width: parent.line
                height: parent.height * 0.16
                color: root.iconColor
            }
            Rectangle {
                x: (parent.width - width) / 2
                y: parent.height - height
                width: parent.width * 0.5
                height: parent.line
                radius: height / 2
                color: root.iconColor
            }
        }
    }

    Component {
        id: barsGlyph
        Row {
            spacing: Metrics.spaceXxs * root.scaleFactor
            Repeater {
                model: root.barCount
                Rectangle {
                    required property int index
                    anchors.bottom: parent.bottom
                    width: Metrics.signalBarWidth * root.scaleFactor
                    height: (Metrics.signalBarMin + index * Metrics.signalBarStep) * root.scaleFactor
                    radius: width / 3
                    // A level, so the accent made for a fill: the raw teal's
                    // lit bars were all but gone on a light pill.
                    color: index < root.litBars ? root.levelFill : root.mutedTextColor
                    opacity: index < root.litBars ? 1 : Effects.mutedOpacity
                }
            }
            // Connected without the internet: a "!" after the bars, where a
            // phone puts it - the glyphs carry their own (SignalLogic).
            Text {
                visible: NetworkService.limited
                anchors.bottom: parent.bottom
                text: "!"
                textFormat: Text.PlainText
                font.family: Typography.family
                font.weight: Typography.bold
                font.pixelSize: Typography.smallSize * root.scaleFactor
                color: root.onDark ? Colors.warningOnDark : Colors.warning
                renderType: Typography.renderType
            }
        }
    }
}
