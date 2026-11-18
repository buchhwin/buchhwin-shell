.pragma library

// The looks (round 20: a look is a template). A look is a palette - panels,
// inks, the danger red, the notch's ink - and a set of starting values for
// settings every profile has anyway: how digits are drawn, the small caps'
// font, the accent as the ink, the status colours, the corners. Choosing a
// look card writes those settings once (Settings > Theme); after that each
// is free to change, in any look. Nothing outside the palette is the look's
// any more: what used to be (capsule controls, solid tiles when on, the
// floating pill's hairline, an opaque lock clock, no sheen) is the same for
// every look.
//   default  graphite panels, a blue accent, Inter.
//   nothing  after Nothing OS (values only): pure black and white, the ink as
//            the accent, Nothing's red for what needs attention, dot digits,
//            monospace small caps, rounder corners.
// Every value here is a token's raw material; nothing outside theme/ and the
// look's template (LookTemplateLogic) reads it (scripts/lib/checks.py style).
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
        dangerDark: "#f07171", dangerLight: "#c53030",
        notchText: "#f5f5f7",
        // What choosing the card sets (LookTemplateLogic.settingsFor).
        template: { digits: "text", labelFont: "interface", accentInk: false, statusColors: "status", shellRadius: 20 }
    },
    nothing: {
        title: "Nothing",
        panelDark: "#000000", panelLight: "#f5f5f5",
        backgroundDark: "#000000", backgroundLight: "#f5f5f5",
        textDark: "#ffffff", textLight: "#111111",
        mutedDark: "#8c8c8c", mutedLight: "#5a5a5a",
        subtleDark: "#5a5a5a", subtleLight: "#8c8c8c",
        contrastBaseDark: "#171717",
        dangerDark: "#d71921", dangerLight: "#b5141c",
        notchText: "#ffffff",
        template: { digits: "dots", labelFont: "mono", accentInk: true, statusColors: "accent", shellRadius: 25 }
    }
}

function look(value) {
    return LOOKS.indexOf(value) >= 0 ? value : "default"
}

function of(value) {
    return TABLE[look(value)]
}
