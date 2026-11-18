.pragma library

// The looks: named sets of the values the theme singletons (Colors, Metrics,
// Typography, Effects) build everything else from. A look is a profile's
// setting (appearance.look); dark and light, the accent swatch, the panel
// colour and the corner slider stay what they are and work inside it.
//   default  the shell as designed: graphite panels, a blue accent, Inter,
//            the corner ladder 6/10/12/16, a sheen on dark panels.
//   nothing  after Nothing OS and the two shells of friends built on it
//            (values only): pure black and pure white, emphasis by brightness
//            rather than hue - the accent IS the ink, white on black and black
//            on white, and only what needs attention (danger, a low battery)
//            wears Nothing's red -, dot-matrix digits in every clock and
//            readout (shell/components/DotDigits.qml, no font to install),
//            rounder corners, tracked monospace small caps, capsule controls,
//            solid tiles when on, no sheen.
// Every value here is a token's raw material; nothing outside theme/ reads
// this file for a colour (scripts/lib/checks.py style keeps it so).
var LOOKS = ["default", "nothing"]

var TABLE = {
    "default": {
        title: "Default",
        panelDark: "#13161d", panelLight: "#f8f9fb",
        backgroundDark: "#0d0f14", backgroundLight: "#eef0f4",
        textDark: "#eceef2", textLight: "#1b1e25",
        mutedDark: "#9ba2ae", mutedLight: "#5b6270",
        subtleDark: "#6c7380", subtleLight: "#717784",
        contrastBaseDark: "#1a1d25",
        // "free": the swatch or the wallpaper's colour; "ink": the text colour.
        accentPolicy: "free",
        dangerDark: "#f07171", dangerLight: "#c53030",
        notchText: "#f5f5f7",
        statusInAccent: false,
        radiusScale: 1, digits: "text", sheen: true, captionTracking: 1.4,
        // Controls as the corner setting makes them; on tiles the tint; small
        // caps in the interface font; the lock clock a touch see-through.
        pillControls: false, solidOn: false, captionMono: false, lockClockAlpha: 0.94,
        // A floating notch pill without a line around it.
        pillOutline: false
    },
    nothing: {
        title: "Nothing",
        panelDark: "#000000", panelLight: "#f5f5f5",
        backgroundDark: "#000000", backgroundLight: "#f5f5f5",
        textDark: "#ffffff", textLight: "#111111",
        mutedDark: "#8c8c8c", mutedLight: "#5a5a5a",
        subtleDark: "#5a5a5a", subtleLight: "#8c8c8c",
        contrastBaseDark: "#171717",
        accentPolicy: "ink",
        dangerDark: "#d71921", dangerLight: "#b5141c",
        notchText: "#ffffff",
        statusInAccent: true,
        radiusScale: 1.25, digits: "dots", sheen: false, captionTracking: 1.8,
        // Every control a capsule whatever the corner setting, a tile that is
        // on filled solid (white on black), small caps in the monospace font,
        // and the lock clock pure white.
        pillControls: true, solidOn: true, captionMono: true, lockClockAlpha: 1,
        // A floating notch pill keeps a hairline: black on its own black
        // wallpaper it was there only by what it carried.
        pillOutline: true
    }
}

function look(value) {
    return LOOKS.indexOf(value) >= 0 ? value : "default"
}

function of(value) {
    return TABLE[look(value)]
}

// The accent as the look wants it: the chosen one, or the ink of the surface.
function accentFor(value, chosen, surfaceDark) {
    const entry = of(value)
    if (entry.accentPolicy === "ink") return surfaceDark ? entry.textDark : entry.textLight
    return chosen
}
