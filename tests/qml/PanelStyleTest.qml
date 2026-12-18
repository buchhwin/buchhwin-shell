import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/appearance/PanelStyleLogic.js" as P

ShellRoot {
    Component.onCompleted: {
        T.eq(["settings", "controlCenter", "dashboard", "launcher", "clipboard"].map(P.groupFor),
             ["settings", "controlCenter", "dashboard", "launcher", "clipboard"], "panel ids that are group keys")
        T.eq([P.groupFor("notifications"), P.groupFor("powerMenu")], ["notifications", "powerMenu"], "the notification centre and the session menu by their panel ids")
        T.eq(P.groupFor("emoji"), "launcher", "the emoji picker is a launcher")
        T.eq([P.groupFor("wifiPassword"), P.groupFor("pairing"), P.groupFor("wifi"), P.groupFor("media"), P.groupFor(""), P.groupFor(undefined)],
             ["popups", "popups", "popups", "popups", "popups", "popups"], "dialogs, pill popups and unknown ids share a group")
        T.eq([P.groupFor("osd"), P.groupFor("notificationPopups")],
             ["osd", "notificationPopups"], "surface groups")
        T.eq(P.GROUPS.length, 13, "all groups listed")
        T.ok(P.GROUPS.every(key => P.groupFor(key) === key), "every group maps to itself")

        T.near(P.opacityOf("controlCenter", 0.74), 0.74, "a panel follows the one transparency")
        T.near(P.opacityOf("dock", 0.74), P.DOCK_OPACITY, "the dock has its own")
        T.near(P.opacityOf("launcher", 0.1), P.MIN_OPACITY, "the transparency is clamped to the minimum")
        T.near(P.opacityOf("settings", 3), 1, "and to the maximum")
        T.near(P.opacityOf("launcher", NaN), 1, "an invalid value is opaque")
        T.near(P.opacityOf("osd", 0.5), 0.5, "OSD follows the default")
        T.near(P.clampOpacity(0.2), P.MIN_OPACITY, "the floor")
        T.near(P.surfaceOpacity(P.DOCK_OPACITY, true, "dock"), P.DOCK_OPACITY, "the dock has no light floor")
        T.near(P.surfaceOpacity(0, true, "dock"), 0, "nor any other")
        T.near(P.surfaceOpacity(0.5, true, "launcher"), P.LIGHT_MIN_OPACITY, "a light panel has")
        T.near(P.surfaceOpacity(0.5, false, "launcher"), 0.5, "a dark one not")
        T.near(P.surfaceOpacity(0.5, true), P.LIGHT_MIN_OPACITY, "nor a pill without a group")

        T.eq(["#1A2B3C", " 1a2b3c ", "#abc", "ABC", "#12345", "#1234567", "red", "", null, undefined, "#ggghhh"].map(P.normalizeHex),
             ["#1a2b3c", "#1a2b3c", "#aabbcc", "#aabbcc", "", "", "", "", "", "", ""], "hex validation")
        T.eq(["auto", "#101218", "nope", "", 12].map(P.colorSetting), ["auto", "#101218", "auto", "auto", "auto"], "stored colour setting")
        T.eq(P.parseHex("#ff8000"), { r: 1, g: 128 / 255, b: 0 }, "parse channels")
        T.eq(P.parseHex("#12"), null, "parse invalid")

        T.near(P.luminance("#000000"), 0, "black luminance")
        T.near(P.luminance("#ffffff"), 1, "white luminance", 1e-6)
        T.near(P.luminance("#808080"), 0.2158605, "grey luminance", 1e-6)
        T.eq(P.luminance("xyz"), -1, "invalid luminance")
        T.eq(["#000000", "#16181d", "#1e2a44", "#ffffff", "#e5e7eb", "#4f8ff7", "#666666"].map(P.isLight),
             [false, false, false, true, true, true, false], "light or dark text")
        T.eq([P.matchesTheme("auto", true), P.matchesTheme("#ffffff", true), P.matchesTheme("#ffffff", false),
              P.matchesTheme("#101010", true), P.matchesTheme("#101010", false)],
             [true, false, true, true, false], "colour fits the theme")
        T.eq([P.themeForColor("auto", true), P.themeForColor("#ffffff", true), P.themeForColor("#ffffff", false),
              P.themeForColor("#141c2e", false), P.themeForColor("#141c2e", true), P.themeForColor("oops", false)],
             ["", "light", "", "dark", "", ""], "theme switch after choosing a colour")
        T.finish("PanelStyleTest")
    }
}
