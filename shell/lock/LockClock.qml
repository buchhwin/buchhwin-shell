import Quickshell
import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.shell.components
import "../../services/appearance/TimeFormat.js" as TimeFormat

// Large lock screen clock: rolling digits (or the look's dot matrix) with a
// soft glow behind and a deep shadow, so it stands out from any backdrop.
Item {
    id: root
    required property date time
    // The digits' size: the cell's (LockLogic.clockSize), the theme's without one.
    property int pixelSize: Typography.lockClockSize
    implicitWidth: digits.implicitWidth
    implicitHeight: digits.implicitHeight

    // Hour and minute apart, not cut out of the whole time by position: a
    // 12-hour clock writes "9:05 PM", whose third character is the colon, and
    // the lock read "9::5" for nine hours a day and dropped the PM. The hour
    // has one or two digits there, the suffix is its own smaller label.
    readonly property bool twelve: SettingsService.twelveHourClock
    readonly property string hour: TimeFormat.hour(time, twelve)
    readonly property string minute: TimeFormat.minute(time)
    readonly property string suffix: TimeFormat.suffix(time, twelve)
    // The font clock is Nunito at its heaviest (SIL Open Font License,
    // theme/fonts/OFL-Nunito.txt): round, fat digits that carry the
    // wallpaper showing through them (Colors.lockClockGlassTop/Bottom). Shipped with
    // the shell, loaded only here and only for a look that draws the font;
    // the interface font stands in until it is there. One file for every
    // weight, so the weight is its axis, not `weight`. In a LazyLoader: a
    // FontLoader with an empty source (the dot matrix) logs "Cannot load font".
    LazyLoader {
        id: roundFont
        active: Typography.digitStyle !== "dots"
        FontLoader { source: Qt.resolvedUrl("../../theme/fonts/Nunito.ttf") }
    }
    readonly property bool roundReady: !!roundFont.item && roundFont.item.status === FontLoader.Ready
    readonly property font clockFont: Qt.font({
        family: roundReady ? roundFont.item.name : Typography.family, pixelSize: root.pixelSize, weight: Typography.bold,
        variableAxes: roundReady ? { "wght": 900 } : ({}),
        letterSpacing: -Typography.clockTracking * 2, features: { "tnum": 1 }
    })
    readonly property font suffixFont: Qt.font({
        family: Typography.family, pixelSize: Typography.lockDateSize, weight: Typography.semibold
    })
    FontMetrics { id: clockMetrics; font: root.clockFont }
    FontMetrics { id: suffixMetrics; font: root.suffixFont }

    // The digits as the look draws them (Typography.digitStyle): rolling
    // digits in the interface font, or the dot-matrix font switching on the
    // minute (DigitText, heavy - as Nothing's own large clocks are). One of
    // the two exists at a time.
    component Digits: Item {
        implicitWidth: face.item ? face.item.implicitWidth : 0
        implicitHeight: face.item ? face.item.implicitHeight : 0
        Loader {
            id: face
            sourceComponent: Typography.digitStyle === "dots" ? dotFace : fontFace
        }
        Component {
            id: fontFace
            Row {
                // The tens slot only exists for a two-digit hour: always on a
                // 24-hour clock, so that one looks exactly as it did.
                LockDigit { visible: root.hour.length > 1; value: root.hour.length > 1 ? root.hour.charAt(0) : ""; font: root.clockFont }
                LockDigit { value: root.hour.charAt(root.hour.length - 1); font: root.clockFont }
                Text {
                    text: ":"
                    font: root.clockFont
                    color: Colors.lockClock
                    textFormat: Text.PlainText
                    renderType: Typography.renderType
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -Metrics.spaceSm
                }
                LockDigit { value: root.minute.charAt(0); font: root.clockFont }
                LockDigit { value: root.minute.charAt(1); font: root.clockFont }
                // AM/PM on the digits' baseline: both sit on the row's bottom,
                // lifted by the difference of their descents.
                Text {
                    visible: root.suffix.length > 0
                    leftPadding: Metrics.spaceSm
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: clockMetrics.descent - suffixMetrics.descent
                    text: root.suffix
                    font: root.suffixFont
                    color: Colors.lockClock
                    textFormat: Text.PlainText
                    renderType: Typography.renderType
                }
            }
        }
        Component {
            id: dotFace
            Row {
                spacing: Metrics.spaceMd
                DigitText {
                    text: root.hour + ":" + root.minute
                    pixelSize: root.pixelSize
                    heavy: true
                    color: Colors.lockClock
                }
                Text {
                    visible: root.suffix.length > 0
                    anchors.bottom: parent.bottom
                    text: root.suffix
                    font: root.suffixFont
                    color: Colors.lockClock
                    textFormat: Text.PlainText
                    renderType: Typography.renderType
                }
            }
        }
    }

    // The font's digits are glass and nothing else: flat, no shadow and no
    // glow (both made them look smeared), nearly white at the top and let
    // through more and more towards the bottom, as on the shots the user
    // showed. A mask over the digits' layer does it: a gradient's alpha,
    // drawn once. The dot matrix keeps what it had - its glow and its
    // shadow are what hold thin dots on a bright capture.
    readonly property bool glass: Typography.digitStyle !== "dots"

    Rectangle {
        id: glassMask
        visible: false
        width: digits.width
        height: digits.height
        layer.enabled: root.glass
        gradient: Gradient {
            GradientStop { position: 0; color: Colors.lockClockGlassTop }
            GradientStop { position: 1; color: Colors.lockClockGlassBottom }
        }
    }

    // Glow: a blurred copy of the dots right behind them. The layer renders
    // at half resolution - a 24 px blur cannot show the difference.
    Loader {
        anchors.centerIn: digits
        active: !root.glass
        sourceComponent: Digits {
            id: glow
            opacity: Effects.lockClockGlow
            layer.enabled: true
            layer.smooth: true
            layer.textureSize: Qt.size(Math.max(1, glow.width * Effects.glowResolution),
                                       Math.max(1, glow.height * Effects.glowResolution))
            layer.effect: MultiEffect {
                autoPaddingEnabled: true
                blurEnabled: true
                blur: 1
                blurMax: Effects.shadowBlur
                brightness: 0.4
            }
        }
    }

    Component {
        id: glassEffect
        MultiEffect {
            maskEnabled: true
            maskSource: glassMask
            // The gradient's alpha is how much of the digit shows, all the
            // way from none to all of it: MultiEffect's lower edge is
            // min x (1 + spread) - spread and its upper min x (1 + spread),
            // so 0.5 and 1 make the ramp run from 0 to 1 (at 0 and 1 every
            // alpha above nothing showed the digit whole).
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
    }
    Component {
        id: shadowEffect
        MultiEffect {
            autoPaddingEnabled: true
            shadowEnabled: true
            shadowColor: Colors.lockBase
            shadowOpacity: Effects.lockClockShadow
            shadowBlur: Effects.shadowBlurSm
            shadowVerticalOffset: Effects.shadowOffset
        }
    }

    Digits {
        id: digits
        opacity: root.glass ? 1 : Effects.lockClockGlassDots
        layer.enabled: true
        layer.effect: root.glass ? glassEffect : shadowEffect
    }
}
