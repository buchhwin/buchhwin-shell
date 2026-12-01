import Quickshell
import QtQuick
import qs.services
import qs.theme
import "Harness.js" as T
import "../../theme/FontLogic.js" as F

// The interface font as Typography draws it (theme/FontLogic.js, round 24):
// a family named after a weight is its family at that base weight, so the
// heavier weights stay real faces; a missing family falls back to Inter, then
// Inter Variable, never to whatever fontconfig would pick.
ShellRoot {
    Component.onCompleted: {
        const arch = F.familySet(["Inter", "Inter Medium", "Inter Display", "Inter Variable", "JetBrains Mono"])
        const fedora = F.familySet(["Inter", "Inter Medium", "Inter SemiBold", "Inter Display"])
        const variableOnly = F.familySet(["Inter Variable", "Noto Sans"])
        const none = F.familySet(["Noto Sans"])

        T.eq(F.resolve("Inter Medium", arch), { family: "Inter", weight: 500 },
             "Inter Medium is Inter at 500: one face per weight, semibold and bold real")
        T.eq(F.resolve("Inter Medium", fedora), { family: "Inter", weight: 500 }, "the same with Fedora's rsms-inter-fonts")
        T.eq(F.resolve("Inter Display Medium", arch), { family: "Inter Display", weight: 500 }, "a family of several words")
        T.eq(F.resolve("Inter SemiBold", fedora), { family: "Inter", weight: 600 }, "any weight in the name")
        T.eq(F.resolve("Inter Variable", arch), { family: "Inter Variable", weight: 400 }, "a family without a weight as it is")
        T.eq(F.resolve("JetBrains Mono", arch), { family: "JetBrains Mono", weight: 400 }, "any other family as it is")

        T.eq(F.resolve("Inter Medium", variableOnly), { family: "Inter Variable", weight: 500 },
             "without Inter: Inter Variable, at the weight the name asked for")
        T.eq(F.resolve("Inter Variable", F.familySet(["Inter"])), { family: "Inter", weight: 400 },
             "without Inter Variable: Inter")
        T.eq(F.resolve("Gone Sans", arch), { family: "Inter", weight: 400 }, "a family the system lacks falls back to Inter")
        T.eq(F.resolve("", variableOnly), { family: "Inter Variable", weight: 400 }, "and so does none")
        T.eq(F.resolve("Gone Sans", none), { family: "Gone Sans", weight: 400 }, "with no Inter at all Qt's own fallback, as before")
        T.eq(F.resolve("Roboto Medium", F.familySet(["Roboto Medium"])), { family: "Roboto Medium", weight: 400 },
             "a weight-named family without its plain family beside it is kept: its face is the weight")

        T.eq([F.weight(Font.Light, 500), F.weight(Font.Normal, 500), F.weight(Font.Medium, 500), F.weight(Font.DemiBold, 500), F.weight(Font.Bold, 500)],
             [500, 500, 500, 600, 700], "under a base of 500 nothing is lighter, the heavier weights stay")
        T.eq([F.weight(Font.Light, 400), F.weight(Font.Normal, 400), F.weight(Font.Bold, 400)], [300, 400, 700],
             "under a plain family every weight is its own")
        T.eq([F.weight(Font.Light, 300), F.weight(Font.Normal, 300), F.weight(Font.Medium, 300)], [300, 300, 500],
             "under a lighter one (Inter Light) the text is light, the heavier weights stay")

        // The shell's own: the default is the user's Inter Medium, drawn as a
        // family this system has - or, on a system with no Inter at all (a
        // bare CI runner), left to Qt's own fallback as above.
        T.eq(SettingsService.defaultOf("appearance.fontFamily"), "Inter Medium", "the default interface font is Inter Medium")
        const installed = Typography.installedFamilies
        const anyInter = ["Inter", "Inter Medium", "Inter Variable"].some(family => installed[family] === true)
        T.ok(installed[Typography.family] === true || !anyInter,
             "Typography draws a family the system has (" + Typography.family + ")")
        T.ok(Typography.semibold > Typography.regular && Typography.bold > Typography.semibold, "semibold and bold stay heavier than the text")
        T.finish("FontLogicTest")
    }
}
