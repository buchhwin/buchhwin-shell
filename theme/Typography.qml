pragma Singleton
import Quickshell
import QtQuick
import qs.services

Singleton {
    // How digits are drawn (appearance.digits, round 20; a look card sets it) - "text"
    // in the interface font, or "dots" in a dot-matrix font (DigitText) - and
    // how far small upper-case labels are tracked.
    readonly property string digitStyle: SettingsService.value("appearance.digits") === "dots" ? "dots" : "text"
    // The dots are a font since round 22 (the user: the Nothing look all of
    // one piece): Doto, a dot-matrix face under the SIL Open Font License
    // (theme/fonts/OFL-Doto.txt), shipped with the shell. It replaced a matrix
    // the shell drew itself - an item per dot, a few hundred for a clock - and
    // it draws every character, so a "PM" or a "%" is dots too. Its digits
    // stand as tall as the interface font's capitals at the same size (0.70
    // and 0.72 of the em), so a size is a size in either style. Loaded only
    // while a look asks for dots, or something shown asks for them under
    // another look (`dotDemand`: the Theme page's Nothing card, which drew
    // the interface font at wght 900 instead, round 23); until it is, the
    // interface font stands in. A LazyLoader around each FontLoader: one
    // with an empty source logs a warning, and the font is only read once
    // a look wants it.
    property int dotDemand: 0
    readonly property LazyLoader dotLoader: LazyLoader {
        active: digitStyle === "dots" || dotDemand > 0
        FontLoader { source: Qt.resolvedUrl("fonts/Doto.ttf") }
    }
    readonly property string dotFamily: dotLoader.item && dotLoader.item.status === FontLoader.Ready ? dotLoader.item.name : family
    // The dots' size is Doto's weight axis (wght 100-900): heavier for a large
    // readout (the lock's clock, a date card's day), whose thin dots read as a
    // grey pattern rather than digits, and for a clock or a level that is the
    // thing to read in a small place. Set on the axis itself: Qt's
    // font.weight did not reach the variable font loaded by FontLoader (the
    // dots stayed at the thinnest). Rounded dots, as Nothing's are (ROND,
    // 0 square - 100 round).
    readonly property int dotWeight: 700
    readonly property int dotWeightHeavy: 800
    readonly property int dotWeightBold: 900
    function dotAxes(weight) { return { "ROND": 100, "wght": weight } }
    // A larger matrix where a dot clock is read in a small place: the notch's
    // time was too small under the Nothing look (round 20). The scale is the
    // dots' only; a font clock keeps its size.
    readonly property real notchDotScale: 1.25
    readonly property real notchLargeDotScale: 1.15
    // The pill bar's clock is the same top-of-screen time as the notch's,
    // so it takes the same bold, larger matrix (round 22: thin and smaller
    // in the bar, bold in the notch, read as two clocks).
    readonly property real pillDotScale: notchDotScale
    // A level beside the battery capsule - the bar's, the notch's, the
    // lock's: under dots the number alone, since the capsule already says
    // what it is a share of; in the font with its "%". One rule for every
    // battery figure that stands beside the capsule (round 22); a figure
    // on its own (the battery popup's) keeps the "%".
    function besideCapsule(percent) {
        const value = Math.round(Number(percent) || 0)
        return digitStyle === "dots" ? String(value) : value + "%"
    }
    // A date card's day number (DateWidget under a dot look).
    readonly property int dateCard: size(52)
    readonly property int dateCardLarge: size(72)
    // Font families are user settings (Settings > Appearance).
    readonly property string family: SettingsService.fontFamily.length ? SettingsService.fontFamily : "Inter Variable"
    readonly property string monoFamily: SettingsService.monoFontFamily.length ? SettingsService.monoFontFamily : "JetBrains Mono"
    readonly property string iconFamily: "FiraCode Nerd Font Propo"
    // Native glyph rendering snaps to whole pixels and looks uneven at
    // fractional scales (1.25, 1.5) and during scale animations; Qt's own
    // renderer stays evenly spaced.
    readonly property int renderType: Text.QtRendering

    // Interface text size (Settings > Appearance). Every size below is derived
    // from it, and Metrics.settingsWidth and its sidebar follow, so a larger
    // font widens the window instead of squeezing what is in it - that was the
    // cause behind the overflow that used to be patched page by page.
    readonly property real scale: Math.max(0.9, Math.min(1.25, SettingsService.value("appearance.fontScale")))
    function size(base) { return Math.round(base * scale) }

    readonly property int captionSize: size(12)
    readonly property int smallSize: size(13)
    readonly property int bodySize: size(14)
    readonly property int bodyLargeSize: size(15)
    readonly property int titleSize: size(17)
    readonly property int headlineSize: size(22)
    // The title of a page inside a panel (Settings), one step above the panel
    // titles themselves.
    readonly property int pageTitleSize: size(26)
    // The initial in the lock screen avatar: a glyph, not a text role.
    readonly property int avatarInitialSize: size(34)
    // The start menu's fastfetch Saturn: small enough to stand beside two
    // lines of text, large enough that it is still letters. At 8 px the
    // planet's and the ring's letters ran into one mass (the ring's tone moved off the planet's too, Colors.saturnRing). At 9
    // the logo is about 300 x 180 px: one step, because the menu is one
    // fixed height and its home view has the pins, Frequent and Places
    // under the head (10 would be 330 x 200).
    readonly property int startAsciiSize: size(9)
    readonly property int startAvatarInitialSize: size(15)
    readonly property int displaySize: size(56)
    // The charge in the battery popup: bigger than a headline, smaller than
    // the display size a clock takes.
    readonly property int batteryPercentSize: size(33)
    // The pairing code in the Bluetooth dialog, read across the room and
    // compared digit by digit with the other device.
    readonly property int pairingCodeSize: size(39)
    // One emoji in the picker's grid.
    readonly property int emojiSize: size(28)
    // A group's emoji on the picker's tabs: an icon's size, not a label's.
    readonly property int emojiTabSize: size(20)
    // Lock screen (macOS style: date above a very large, heavy clock).
    readonly property int lockDateSize: size(22)
    readonly property int lockClockSize: size(118)
    readonly property int lockNameSize: size(17)

    // Clock sizes per widget size class; the clock is thin like the mockups.
    readonly property int clockSmall: size(54)
    readonly property int clockMedium: size(64)
    readonly property int clockLarge: size(88)
    // The dashboard's own clock, between the desktop widget's sizes.
    readonly property int dashboardClockSize: size(84)

    readonly property int light: Font.Light
    readonly property int regular: Font.Normal
    readonly property int medium: Font.Medium
    readonly property int semibold: Font.DemiBold
    readonly property int bold: Font.Bold
    readonly property int clockWeight: Font.Light

    // Letter spacing for small upper-case section labels.
    readonly property bool captionMono: SettingsService.value("appearance.labelFont") === "mono"
    readonly property real captionTracking: captionMono ? 1.8 : 1.4
    // Those labels' family: the interface font, or the monospace one where
    // appearance.labelFont "mono" sets its small caps that way.
    // The monospace small caps are Space Mono since round 22 (SIL Open Font
    // License, theme/fonts/OFL-SpaceMono.txt): the grotesk-like mono of the
    // Nothing look, shipped with the shell, loaded only while labels ask for
    // it. The account's monospace font stands in until it is there.
    readonly property LazyLoader labelMonoLoader: LazyLoader {
        active: captionMono
        FontLoader { source: Qt.resolvedUrl("fonts/SpaceMono-Regular.ttf") }
    }
    readonly property LazyLoader labelMonoBoldLoader: LazyLoader {
        active: captionMono
        FontLoader { source: Qt.resolvedUrl("fonts/SpaceMono-Bold.ttf") }
    }
    readonly property string labelMonoFamily: labelMonoLoader.item && labelMonoLoader.item.status === FontLoader.Ready
        ? labelMonoLoader.item.name : monoFamily
    readonly property string labelFamily: captionMono ? labelMonoFamily : family
    readonly property real clockTracking: 1.0
    readonly property real pillClockTracking: 0.3
    // Notch: small semibold time when collapsed, large light time expanded.
    readonly property int notchTimeSize: size(14)
    readonly property int notchLargeTimeSize: size(36)
    readonly property int notchTemperatureSize: size(26)
}
