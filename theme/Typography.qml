pragma Singleton
import Quickshell
import QtQuick
import qs.services
import "FontLogic.js" as FontLogic

Singleton {
    // How digits are drawn (appearance.digits, round 20; a look card sets it) - "text"
    // in the interface font, or "dots" as a dot matrix (DigitText, DotDigits) - and
    // how far small upper-case labels are tracked.
    readonly property string digitStyle: SettingsService.value("appearance.digits") === "dots" ? "dots" : "text"
    // A dot matrix stands as tall as the font's capitals at a size: about
    // seven tenths of it. Large readouts (the lock's clock, a date card's
    // day) take heavier dots - a smaller gap between them. The matrix is
    // drawn by the shell (DotDigits); round 22 tried the Doto font instead,
    // and round 23 went back on the user's word.
    readonly property real dotCapHeight: 0.7
    readonly property real dotGap: 0.22
    readonly property real dotGapHeavy: 0.14
    // Bold dots where a dot clock is the thing to read in a small place: the
    // notch's time was too thin under the Nothing look (round 20).
    readonly property real dotGapBold: 0.1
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
    // Font families are user settings (Settings > Appearance). The interface
    // family is resolved once against the system's families (FontLogic): a
    // name with a weight in it ("Inter Medium") is its family at that base
    // weight, so semibold and bold stay real faces; a missing one falls back
    // to Inter, then Inter Variable, never to fontconfig's pick.
    readonly property var installedFamilies: FontLogic.familySet(Qt.fontFamilies())
    readonly property var interfaceFont: FontLogic.resolve(SettingsService.fontFamily, installedFamilies)
    readonly property string family: interfaceFont.family
    readonly property int baseWeight: interfaceFont.weight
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

    // Clock sizes per widget size class; the clock is thin like the mockups.
    readonly property int clockSmall: size(54)
    readonly property int clockMedium: size(64)
    readonly property int clockLarge: size(88)
    // The dashboard's own clock, between the desktop widget's sizes.
    readonly property int dashboardClockSize: size(84)

    // Never lighter than the interface font's base weight (above): under
    // "Inter Medium" light and regular text is Medium, as that name drew it.
    readonly property int light: FontLogic.weight(Font.Light, baseWeight)
    readonly property int regular: FontLogic.weight(Font.Normal, baseWeight)
    readonly property int medium: FontLogic.weight(Font.Medium, baseWeight)
    readonly property int semibold: FontLogic.weight(Font.DemiBold, baseWeight)
    readonly property int bold: FontLogic.weight(Font.Bold, baseWeight)
    readonly property int clockWeight: light

    // Letter spacing for small upper-case section labels.
    readonly property bool captionMono: SettingsService.value("appearance.labelFont") === "mono"
    readonly property real captionTracking: captionMono ? 1.8 : 1.4
    // The monospace small caps in the interface font's line box: Space Mono's
    // is 1.48 em high against 1.21, and its taller ascent (1.12 em against
    // 0.97) sets the capitals 0.15 em lower. `labelLift` is taken off above
    // the line, `labelTrim` - the rest of the difference - off below it.
    function labelLift(pixelSize) { return Math.round(pixelSize * 0.15) }
    function labelTrim(pixelSize) {
        return Math.max(0, Math.round(pixelSize * 1.48) - Math.round(pixelSize * 1.21) - labelLift(pixelSize))
    }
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
    // The simple overview's time, the one large thing in it.
    readonly property int notchSimpleTimeSize: size(48)
    readonly property int notchTemperatureSize: size(26)
}
