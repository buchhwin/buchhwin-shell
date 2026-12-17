import Quickshell
import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.shell.components
import "../../services/appearance/TimeFormat.js" as TimeFormat

// Large lock screen clock: rolling digits of frosted glass over the capture.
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
    // theme/fonts/OFL-Nunito.txt): round, fat digits of glass (below).
    // Shipped with the shell and loaded only here;
    // the interface font stands in until it is there. One file for every
    // weight, so the weight is its axis, not `weight`.
    FontLoader { id: roundFont; source: Qt.resolvedUrl("../../theme/fonts/Nunito.ttf") }
    readonly property bool roundReady: roundFont.status === FontLoader.Ready
    readonly property font clockFont: Qt.font({
        family: roundReady ? roundFont.name : Typography.family, pixelSize: root.pixelSize, weight: Typography.bold,
        variableAxes: roundReady ? { "wght": 900 } : ({}),
        letterSpacing: -Typography.clockTracking * 2, features: { "tnum": 1 }
    })
    readonly property font suffixFont: Qt.font({
        family: Typography.family, pixelSize: Typography.lockDateSize, weight: Typography.semibold
    })
    FontMetrics { id: clockMetrics; font: root.clockFont }
    // The font's digits are drawn as curves: crisp at this size and grey
    // antialiased (the distance field showed facets on the curves), so the
    // mask they make has no colour at its edges.
    readonly property int roundRender: Text.CurveRendering
    // A little tighter than the font sets them, as large display digits are.
    readonly property real tracking: -Math.round(pixelSize * 0.012)
    FontMetrics { id: suffixMetrics; font: root.suffixFont }

    // Rolling digits in the clock's font, the hour's tens only when there
    // are two.
    component Digits: Row {
        spacing: root.tracking
        // The tens slot only exists for a two-digit hour: always on a
        // 24-hour clock, so that one looks exactly as it did.
        LockDigit { visible: root.hour.length > 1; value: root.hour.length > 1 ? root.hour.charAt(0) : ""; font: root.clockFont; renderType: root.roundRender }
        LockDigit { value: root.hour.charAt(root.hour.length - 1); font: root.clockFont; renderType: root.roundRender }
        Text {
            text: ":"
            font: root.clockFont
            color: Colors.lockClock
            textFormat: Text.PlainText
            renderType: root.roundRender
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -Metrics.spaceSm
        }
        LockDigit { value: root.minute.charAt(0); font: root.clockFont; renderType: root.roundRender }
        LockDigit { value: root.minute.charAt(1); font: root.clockFont; renderType: root.roundRender }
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

    // The font's digits are frosted glass: the blurred capture behind them,
    // lifted towards white and a little more saturated, so they take the
    // backdrop's hue (teal gives mint, purple lavender), whiter at the top as
    // if lit from above; a soft wide shadow lifts them off the capture. The
    // capture comes from the face (`backdrop`, LockFace's blurred layer):
    // `window` is the digits' place on it. Nothing here moves: the layers
    // are drawn again only when the digits roll or the capture changes.
    property Item backdrop: null
    // Where the face's coordinates start for the digits: the item whose
    // own transform (the entrance's slide) does not count - its geometry
    // is in the backdrop's coordinates.
    property Item frame: null
    readonly property rect window: {
        if (!backdrop) return Qt.rect(0, 0, 0, 0)
        const ref = frame || backdrop
        // mapToItem makes no binding: read the geometry of every item up to
        // the frame, so a cell that moves or grows maps again.
        for (let item = digits; item && item !== ref; item = item.parent) {
            item.x; item.y; item.width; item.height
        }
        if (frame) { frame.x; frame.y }
        const at = digits.mapToItem(ref, 0, 0)
        return Qt.rect(at.x + (frame ? frame.x : 0), at.y + (frame ? frame.y : 0), digits.width, digits.height)
    }

    Loader {
        id: glassFace
        width: digits.width
        height: digits.height
        sourceComponent: Item {
            layer.enabled: true
            layer.effect: MultiEffect {
                autoPaddingEnabled: true
                shadowEnabled: true
                shadowColor: Colors.lockBase
                shadowOpacity: Effects.lockClockGlassShadow
                shadowBlur: Effects.shadowBlurSm
                shadowVerticalOffset: Effects.shadowOffset
            }
            // The capture under the digits, at a quarter of their size: it
            // is blurred already, as LockFace's layer is.
            ShaderEffectSource {
                id: behind
                anchors.fill: parent
                visible: false
                sourceItem: root.backdrop
                sourceRect: root.window
                textureSize: Qt.size(Math.max(1, Math.ceil(width / 4)), Math.max(1, Math.ceil(height / 4)))
            }
            Item {
                id: glass
                anchors.fill: parent
                visible: false
                layer.enabled: true
                MultiEffect {
                    anchors.fill: parent
                    visible: !!root.backdrop
                    source: behind
                    brightness: Effects.lockClockGlassLift
                    saturation: Effects.lockClockGlassSaturation
                }
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0; color: Colors.lockClockGlassTop }
                        GradientStop { position: 1; color: root.backdrop ? Colors.lockClockGlassBottom : Colors.lockClockGlassTop }
                    }
                }
                // The shine along the inside of each outline: light where the
                // digits' blurred copy falls off - the glyph minus its own
                // blur is a thin band at its edge (cut to the glyph by the
                // mask below), brighter at the top.
                MultiEffect {
                    id: softDigits
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    source: digitsMask
                    autoPaddingEnabled: false
                    blurEnabled: true
                    blur: 1
                    blurMax: Effects.lockClockGlassRim
                }
                Rectangle {
                    id: rimLight
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    gradient: Gradient {
                        GradientStop { position: 0; color: Colors.lockClockRimTop }
                        GradientStop { position: 1; color: Colors.lockClockRimBottom }
                    }
                }
                MultiEffect {
                    anchors.fill: parent
                    source: rimLight
                    maskEnabled: true
                    maskSource: softDigits
                    maskInverted: true
                    // Inside a glyph its blur runs from a half at the outline
                    // to all of it deeper in: that half is the whole band
                    // (the ramp from 0.5 to 1, MultiEffect's edges above).
                    maskThresholdMin: 2 / 3
                    maskSpreadAtMin: 0.5
                }
            }
            MultiEffect {
                anchors.fill: parent
                source: glass
                maskEnabled: true
                maskSource: digitsMask
                // The mask's alpha is how much of the glass shows, 0 to 1
                // (MultiEffect's ramp runs from min x (1 + spread) - spread
                // to min x (1 + spread)): the digits' own antialiased edge.
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
        }
    }

    // The digits themselves: drawn only into `digitsMask`, the glass's mask.
    Digits { id: digits }
    ShaderEffectSource {
        id: digitsMask
        width: digits.width
        height: digits.height
        visible: false
        sourceItem: digits
        hideSource: true
    }
}
