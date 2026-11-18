import QtQuick
import qs.shell.widgets
import qs.shell.components
import qs.theme
import qs.services

// Battery level, and from `medium` up what that level actually means: a bar,
// and how long it is good for. It used to be its own copy of WidgetBase's
// icon-and-label row, which is why it never gained anything the others did.
WidgetBase {
    id: root
    // Drawn wherever there is a battery (BatteryCapsule, round 20); without
    // one the power glyph stays.
    glyph: PowerService.hasBattery ? batteryGlyph : null
    icon: PowerService.icon
    // Low is PowerService's, the level set in Settings > Power, so the glyph
    // turns red where the warning comes and nowhere else. Charging is the
    // green or the accent (Settings > Power > Status colors); low is red in
    // both.
    iconColor: PowerService.charging ? root.successInk
        : PowerService.low ? root.dangerInk : root.glyphInk
    // No battery, no figure: a desktop's power glyph read "0%" (the display
    // device's level is 0 when it is not a laptop battery). The glyph stays,
    // and the detail still says what the power is doing.
    // Under the dot look the number alone, in bold dots: the capsule beside
    // it already says what it is a share of (Typography.besideCapsule, the
    // rule the notch's overview and the lock follow too, round 22).
    // Without the number where Settings > Power says the symbol alone.
    label: !PowerService.hasBattery || SettingsService.value("appearance.batteryNumber") === false ? ""
        : Typography.besideCapsule(PowerService.percent)
    digitLabel: true
    name: PowerService.hasBattery ? "Battery" : "Power"
    meter: PowerService.hasBattery ? PowerService.percent / 100 : -1
    // The plain level is the accent as a fill, which a charging level in
    // the accent is too: the same bar on and off the charger.
    meterColor: PowerService.charging ? root.successFill
        : PowerService.low ? root.dangerInk : root.levelFill
    detail: PowerService.remainingLabel.length ? PowerService.remainingLabel : PowerService.stateLabel

    Component {
        id: batteryGlyph
        BatteryCapsule {
            level: PowerService.percent / 100
            fillColor: root.iconColor
            outlineColor: root.mutedTextColor
            charging: PowerService.charging
            scaleFactor: root.scaleFactor
        }
    }
}
