pragma Singleton
import Quickshell
import QtQuick
import qs.services
import "../services/appearance/ContrastLogic.js" as Contrast

// Dark and light palettes. Components only use these tokens.
Singleton {
    // The theme: the desktop behind everything and the Dark mode switch.
    readonly property bool dark: SettingsService.theme === "dark"
    // What the panels really are; a custom panel colour decides the inks, not the theme.
    readonly property bool surfaceDark: PanelStyleService.customColor ? !PanelStyleService.lightColor : dark

    // The Ink swatch: the accent is the panels' own ink.
    readonly property bool accentInk: SettingsService.value("appearance.accentInk") === true
    readonly property color accent: accentInk ? text
        : /^#[0-9a-fA-F]{6}$/.test(SettingsService.accent) ? SettingsService.accent : "#4f8ff7"
    // Text on the raw accent (an avatar's disc); body text, so 4.5:1.
    readonly property color accentText: labelOn(accent)
    readonly property color onAccentDark: "#15171c"
    // Words on any other fill, at 4.5:1 ...
    function labelOn(background) { return Contrast.textOn(String(background), "#ffffff", onAccentDark, Contrast.TEXT_RATIO) }
    // ... and marks on one (a swatch's check): a glyph, so 3:1 is enough.
    function textOn(background) { return Contrast.textOn(String(background), "#ffffff", onAccentDark) }

    // ---- What the inks are measured on ---------------------------------
    // The panel colour as written, without its opacity.
    readonly property string panelHex: PanelStyleService.customColor ? PanelStyleService.color
        : surfaceDark ? "#13161d" : "#f8f9fb"
    // A light panel is measured at its least opacity over black, so its inks read over any wallpaper.
    readonly property color panelBase: surfaceDark ? panelHex
        : Contrast.over(panelHex, PanelStyleService.lightMinOpacity, "#000000")
    // `fill` (a translucent token) as it shows on the opaque `base`.
    function flat(fill, base) { return Contrast.over(String(Qt.rgba(fill.r, fill.g, fill.b, 1)), fill.a, String(base)) }
    // A card on that panel, and a card inside the card.
    readonly property color cardBase: flat(surface1, panelBase)
    readonly property color innerBase: flat(surface2, panelBase)
    // What accent text, lines and event colours are made readable against.
    readonly property color contrastBase: surfaceDark ? "#1a1d25" : cardBase

    // Accent as text or icon: lightness moved until it reaches 4.5:1 on contrastBase.
    readonly property color accentForeground: Contrast.readable(String(accent), String(contrastBase))
    // The same for other colours used as text or icons (event colours).
    function foreground(color) { return Contrast.readable(String(color), String(contrastBase)) }
    // Outline of selected segments, focused fields and highlighted cards, at 3:1.
    readonly property color accentLine: Contrast.readable(String(accent), String(contrastBase), 3)
    readonly property color accentBorder: Qt.rgba(accentLine.r, accentLine.g, accentLine.b, surfaceDark ? 0.6 : 0.75)
    // The tint of a selection; light tints with accentLine, since a light accent's wash
    // would not change brightness (ColorsTest).
    readonly property color accentSoft: surfaceDark ? Qt.rgba(accent.r, accent.g, accent.b, 0.22)
        : Qt.rgba(accentLine.r, accentLine.g, accentLine.b, 0.26)
    // That tint on a card: what the ink of a highlighted row sits on.
    readonly property color softBase: flat(accentSoft, cardBase)
    // Accent and muted text re-measured on that tint, which takes contrast away.
    readonly property color accentOnSoft: Contrast.readableOnAll(String(accent), [String(contrastBase), String(softBase)])
    readonly property color mutedOnSoft: Contrast.readableOnAll(String(mutedText), [String(softBase)])
    // The accent as a fill (a switch that is on, a primary button, a badge). Light takes
    // the 3:1 line, darkened until white words on it reach 4.5:1.
    readonly property color accentFill: surfaceDark ? accent
        : Contrast.readable(String(accentLine), "#ffffff", Contrast.TEXT_RATIO)
    // Light darkens on hover too, so white words keep their contrast.
    readonly property color accentFillHover: surfaceDark ? accentHover : Qt.darker(accentFill, 1.06)
    readonly property color accentFillPressed: surfaceDark ? accentPressed : Qt.darker(accentFill, 1.12)
    // Words and glyphs on that fill, at 4.5:1.
    readonly property color accentFillText: labelOn(accentFill)
    // Accent choices offered in Settings > Appearance.
    readonly property var accentChoices: ["#4f8ff7", "#8b6cf6", "#d46ad8", "#ef5f67", "#f28b3c", "#e7b43c", "#4fbf73", "#50e2cb", "#8f97a6"]
    // The choices plus the chosen colour when it is none of them, so it always shows as chosen.
    readonly property var accentSwatches: {
        const chosen = String(SettingsService.accent || "").toLowerCase()
        const current = /^#[0-9a-f]{6}$/.test(chosen) ? chosen : accentChoices[0]
        return accentChoices.indexOf(current) >= 0 ? accentChoices : accentChoices.concat([current])
    }

    readonly property color background: dark ? "#0d0f14" : "#eef0f4"
    // The desktop without a picture: the accent let into the top, fading to the middle.
    readonly property color wallpaperDrawnTop: Qt.tint(background, withAlpha(accent, dark ? 0.2 : 0.16))
    readonly property color wallpaperDrawnMiddle: Qt.tint(background, withAlpha(accent, dark ? 0.05 : 0.04))
    function withAlpha(color, alpha) { return Qt.rgba(color.r, color.g, color.b, alpha) }
    // Panel backgrounds at the opacity of the window group (PanelStyleService).
    function panelFor(id) { return panelWithOpacity(PanelStyleService.opacity(id), id) }
    function panelWithOpacity(alpha, id) {
        const rgb = PanelStyleService.rgb(panelHex)
        return Qt.rgba(rgb.r, rgb.g, rgb.b, PanelStyleService.surfaceOpacity(alpha, !surfaceDark, id))
    }
    // Check marks on colour swatches.
    readonly property color onLightSwatch: "#1b1e25"
    readonly property color onDarkSwatch: "#ffffff"
    // Panel colour choices in Settings > Appearance: dark tints, then light ones.
    readonly property var panelColorChoices: [
        { value: "#16181d", label: "Graphite" }, { value: "#000000", label: "Black" },
        { value: "#141c2e", label: "Midnight blue" }, { value: "#1f1830", label: "Deep purple" },
        { value: "#14221b", label: "Forest" }, { value: "#2a1f18", label: "Warm brown" },
        { value: "#ffffff", label: "White" }, { value: "#e6e8ec", label: "Light gray" },
        { value: "#e9eef8", label: "Ice blue" }, { value: "#f3ede4", label: "Sand" }
    ]
    // Depth ladder, each a clear step from the one below it:
    //   surface1  a card on a panel (Settings sections, control center tiles)
    //   surface2  a card inside a card (a media card, a forecast strip)
    //   sunken    a recessed trough or grid the content sits in
    readonly property color surface1: surfaceDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.05)
    readonly property color surface2: surfaceDark ? Qt.rgba(1, 1, 1, 0.115) : Qt.rgba(0, 0, 0, 0.085)
    // Also the groove of a segmented control, slider or switch: recessed, so it reads as a well.
    readonly property color sunken: surfaceDark ? Qt.rgba(0, 0, 0, 0.16) : Qt.rgba(0, 0, 0, 0.045)
    // Hover and press for each step, so a card never borrows a control's state.
    readonly property color surface1Hover: surfaceDark ? Qt.rgba(1, 1, 1, 0.105) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color surface1Pressed: surfaceDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.11)
    readonly property color surface2Hover: surfaceDark ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(0, 0, 0, 0.115)
    readonly property color surface2Pressed: surfaceDark ? Qt.rgba(1, 1, 1, 0.185) : Qt.rgba(0, 0, 0, 0.145)
    readonly property color vinyl: "#0c0d10"
    // Rounded screen corners: black in both themes, like a laptop bezel.
    readonly property color screenCorner: "#000000"
    // Lock screen: always light text on the darkened, blurred screen capture.
    readonly property color lockBase: "#15161c"
    readonly property color lockShade: Qt.rgba(0, 0, 0, 0.12)
    readonly property color lockText: scrimText
    readonly property color lockClock: "#ffffff" // style: the lock clock is white on the capture in both themes
    // The lock clock's glass, lit from above (LockClock).
    readonly property color lockClockGlassTop: Qt.rgba(1, 1, 1, 0.5)
    readonly property color lockClockGlassBottom: Qt.rgba(1, 1, 1, 0.22)
    // The shine along the inside of the glass digits' outline, top to bottom.
    readonly property color lockClockRimTop: Qt.rgba(1, 1, 1, 0.95)
    readonly property color lockClockRimBottom: Qt.rgba(1, 1, 1, 0.35)
    readonly property color lockMuted: Qt.rgba(1, 1, 1, 0.72)
    // The password dots: the notch's ink, a little calmer than its text.
    readonly property color lockDot: Qt.rgba(notchText.r, notchText.g, notchText.b, 0.82)
    readonly property color lockField: Qt.rgba(1, 1, 1, 0.16)
    readonly property color lockButton: Qt.rgba(1, 1, 1, 0.24)
    readonly property color lockButtonHover: Qt.rgba(1, 1, 1, 0.32)
    // An armed power button (Restart, Shut down): red, as the power menu's armed tile, with
    // the light lock text on it.
    readonly property color lockDanger: Qt.rgba(dangerOnDark.r, dangerOnDark.g, dangerOnDark.b, 0.5)
    readonly property color solidSurface: surfaceDark ? "#1a1d25" : "#ffffff"
    readonly property color hover: surfaceDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color pressed: surfaceDark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.09)
    readonly property color track: surfaceDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.17)
    // A track under the pointer: one step up, as a button's fill steps.
    readonly property color trackHover: surfaceDark ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(0, 0, 0, 0.23)
    // The "more below" bar; stronger than a track, which is too faint at a panel's edge.
    readonly property color scrollHint: surfaceDark ? Qt.rgba(1, 1, 1, 0.3) : Qt.rgba(0, 0, 0, 0.26)
    readonly property color knob: "#ffffff"
    // An on switch's knob; under the Ink swatch, the ink's opposite.
    readonly property color knobOn: accentInk ? accentFillText : knob
    // A tile that is on is filled with the accent rather than tinted by it.
    readonly property bool solidOn: true
    // The lock's accent; under the Ink swatch white, since a light theme's ink is dark on the capture.
    readonly property color lockAccent: accentInk ? inkDark : accent
    readonly property color lockAccentText: accentInk ? inkLight : accentText
    // What an alpha mask shows through: only its opacity counts.
    readonly property color maskShown: "#ffffff"
    // Keeps the white knob visible on the light off track and on light accents.
    readonly property color knobBorder: Qt.rgba(0, 0, 0, surfaceDark ? 0.16 : 0.14)

    // Control fills: calm, almost flat, one step per state.
    readonly property color controlFill: surfaceDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.055)
    readonly property color controlFillHover: surfaceDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.09)
    readonly property color controlFillPressed: surfaceDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.13)
    readonly property color accentPressed: Qt.darker(accent, surfaceDark ? 1.18 : 1.12)
    readonly property color accentHover: Qt.lighter(accent, surfaceDark ? 1.12 : 1.08)
    // Selected segment: a solid capsule that lifts off the trough.
    readonly property color segmentSelected: surfaceDark ? Qt.rgba(1, 1, 1, 0.16) : "#ffffff"
    // White on the light trough is barely visible, so the light capsule gets its own line.
    readonly property color segmentBorder: surfaceDark ? border : Qt.rgba(0, 0, 0, 0.16)
    // Focus ring: the accent line plus a soft halo, visible in both themes.
    readonly property color focusRing: accentLine
    readonly property color focusHalo: Qt.rgba(accentLine.r, accentLine.g, accentLine.b, surfaceDark ? 0.32 : 0.28)

    // The ink of dark panels and of light ones.
    readonly property color inkDark: "#eceef2"
    readonly property color inkLight: "#1b1e25"
    readonly property color text: surfaceDark ? inkDark : inkLight
    // The second line: these greys moved until they reach 4.5:1 on a card and an inner card.
    readonly property color mutedText: Contrast.readableOnAll(surfaceDark ? "#9ba2ae" : "#5b6270",
        [String(contrastBase), String(cardBase), String(innerBase)])
    // For marks, not words: 3:1. Text and placeholders take mutedText.
    readonly property color subtleText: Contrast.readableOnAll(surfaceDark ? "#6c7380" : "#717784",
        [String(contrastBase), String(cardBase), String(innerBase)], Contrast.LARGE_RATIO)

    // Dark lines on light read weaker than light on dark, so the light values are stronger.
    readonly property color border: surfaceDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.1)
    // Around a card inside a card: weaker, the fill already separates it.
    readonly property color borderInner: surfaceDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.07)
    readonly property color panelBorder: surfaceDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.14)
    readonly property color borderStrong: surfaceDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.22)
    // A dark panel needs a deeper shadow to read; on a light one it looks dirty.
    readonly property color shadow: Qt.rgba(0, 0, 0, surfaceDark ? 0.55 : 0.22)
    // Scrims stay at or below Hyprland's layer ignore_alpha 0.35 (hypr/hyprland.lua), so
    // nothing behind them is blurred; the session menu's stronger one has its own rule.
    readonly property color scrim: Qt.rgba(0, 0, 0, dark ? 0.22 : 0.12)
    readonly property color scrimStrong: Qt.rgba(0, 0, 0, dark ? 0.45 : 0.3)
    // For the wallpaper strip, which is for looking past: just enough to lift the card.
    readonly property color scrimFaint: Qt.rgba(0, 0, 0, dark ? 0.08 : 0.05)
    // Text directly on a dark scrim, in both themes.
    readonly property color scrimText: "#f5f6f8"

    // Pill bar capsules; a chosen panel colour replaces them. `pill` serves small badges,
    // so it stays nearly opaque; the bar and OSD use pillFor(group).
    readonly property color pill: pillWithOpacity(Math.max(0.92, Effects.panelOpacity))
    function pillFor(id) { return pillWithOpacity(PanelStyleService.opacity(id)) }
    function pillWithOpacity(chosen) {
        const alpha = PanelStyleService.surfaceOpacity(chosen, !surfaceDark)
        const custom = PanelStyleService.customColor ? PanelStyleService.rgb(PanelStyleService.color) : null
        if (custom) return Qt.rgba(custom.r, custom.g, custom.b, alpha)
        return surfaceDark ? Qt.rgba(0.02, 0.022, 0.028, alpha) : Qt.rgba(0.98, 0.98, 0.99, alpha)
    }
    function pillHoverFor(id) {
        const alpha = PanelStyleService.surfaceOpacity(PanelStyleService.opacity(id), !surfaceDark)
        const custom = PanelStyleService.customColor ? PanelStyleService.hoverRgb(PanelStyleService.color) : null
        if (custom) return Qt.rgba(custom.r, custom.g, custom.b, alpha)
        return surfaceDark ? Qt.rgba(0.09, 0.1, 0.12, alpha) : Qt.rgba(1, 1, 1, alpha)
    }
    readonly property color pillBorder: surfaceDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.12)
    // Fainter than a panel's: the dock stays on screen, and a full border framed the apps.
    readonly property color dockBorder: borderInner
    // Bar style "bar": item hover highlight and the line between item groups.
    readonly property color barItemHover: surfaceDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color barSeparator: surfaceDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)

    // Status colours as picked; the drawn ones below reach 4.5:1 on a card.
    readonly property color successHue: surfaceDark ? "#62d394" : "#178048"
    readonly property color warningHue: surfaceDark ? warningOnDark : "#95600e"
    readonly property color dangerHue: surfaceDark ? dangerOnDark : "#c53030"
    readonly property color success: Contrast.readable(String(successHue), String(contrastBase))
    readonly property color warning: Contrast.readable(String(warningHue), String(contrastBase))
    // Status on surfaces that stay dark in both themes (notch, lock screen).
    readonly property color successOnDark: "#62d394"
    readonly property color dangerOnDark: "#f07171"
    readonly property color warningOnDark: "#f2b84b"
    readonly property color danger: Contrast.readable(String(dangerHue), String(contrastBase))
    // A destructive button: a wash of red, so it does not read as any other button.
    readonly property color dangerSoft: Qt.rgba(dangerHue.r, dangerHue.g, dangerHue.b, surfaceDark ? 0.18 : 0.14)
    readonly property color dangerSoftHover: Qt.rgba(dangerHue.r, dangerHue.g, dangerHue.b, surfaceDark ? 0.28 : 0.22)
    readonly property color dangerSoftPressed: Qt.rgba(dangerHue.r, dangerHue.g, dangerHue.b, surfaceDark ? 0.36 : 0.3)
    // The label on that wash, measured on its hovered step too.
    readonly property color dangerOnSoft: Contrast.readableOnAll(String(dangerHue),
        [String(contrastBase), String(flat(dangerSoftHover, cardBase))])
    // Notch: black in both themes, so its text is always light.
    readonly property color notch: "#000000"
    readonly property color notchText: "#f5f5f7"
    readonly property color notchMutedText: Qt.rgba(1, 1, 1, 0.58)
    // A glyph that is there but off (no connection, muted): about 3.6:1 on black.
    readonly property color notchSubtleText: Qt.rgba(1, 1, 1, 0.4)
    // The accent as a status glyph, lifted to 3:1 on black; under the Ink swatch the white ink.
    readonly property color notchAccent: Contrast.readable(String(accentInk ? inkDark : accent), String(notch), 3)
    // Text on a notchAccent fill (a level's bar, the play button, today).
    readonly property color notchAccentText: labelOn(notchAccent)
    // Not `track`: that one is made for a panel and disappears on black.
    readonly property color notchTrack: Qt.rgba(1, 1, 1, 0.22)
    readonly property color notchHover: onDarkHover
    // One hover for controls on surfaces dark in both themes (notch, lock, overview scrim).
    readonly property color onDarkHover: Qt.rgba(1, 1, 1, 0.12)
    // The hairline around a raised field on the notch's black.
    readonly property color notchFieldBorder: Qt.rgba(1, 1, 1, 0.08)
    // Weather glyphs on the notch by sky (WeatherLogic.conditionKind); not status colours, 7:1 on black.
    readonly property color weatherSun: "#ffd25e"
    readonly property color weatherRain: "#6cb6ff"
    readonly property color weatherSnow: "#c4e6ff"
    readonly property color weatherStorm: "#c39bff"
    readonly property color notchButton: Qt.rgba(1, 1, 1, 0.14)
    readonly property color notchCoverFallback: Qt.rgba(1, 1, 1, 0.1)
}
