pragma Singleton
import Quickshell
import QtQuick
import "appearance/PanelStyleLogic.js" as Logic

// Panel background colour and transparency. Sliders preview values here while dragged, so
// open panels follow at once; settings.json is written on release.
Singleton {
    id: root

    readonly property real minOpacity: Logic.MIN_OPACITY
    // The least a light surface is drawn with, whatever the slider says
    // (PanelStyleLogic.LIGHT_MIN_OPACITY says why).
    readonly property real lightMinOpacity: Logic.LIGHT_MIN_OPACITY
    // "auto" (theme colours) or "#rrggbb".
    readonly property string color: Logic.colorSetting(SettingsService.value("appearance.panelColor"))
    readonly property bool customColor: color !== "auto"
    readonly property bool lightColor: customColor && Logic.isLight(color)
    // The slider's value while it is dragged, -1 otherwise.
    property real previewOpacity: -1
    readonly property real defaultOpacity: previewOpacity >= 0 ? previewOpacity : SettingsService.panelOpacity

    function groupFor(id) { return Logic.groupFor(id) }
    // Effective opacity for a ShellPanel id or group key: one transparency is every panel's,
    // the dock has its own (PanelStyleLogic.DOCK_OPACITY).
    function opacity(id) { return Logic.opacityOf(Logic.groupFor(id), defaultOpacity) }
    function rgb(hex) { return Logic.parseHex(hex) }
    function normalizeHex(text) { return Logic.normalizeHex(text) }
    function isLight(hex) { return Logic.isLight(hex) }
    function surfaceOpacity(alpha, light, group) { return Logic.surfaceOpacity(alpha, light, group === undefined ? undefined : Logic.groupFor(group)) }
    function matchesTheme(dark) { return Logic.matchesTheme(color, dark) }

    // A slider drag calls this on every pointer move, and each new preview re-evaluates every
    // panel colour (Colors.panelFor): only a whole-percent change counts, as stored values are
    // rounded to that anyway (`rounded`).
    function setPreview(value) {
        const shown = rounded(value)
        if (previewOpacity !== shown) previewOpacity = shown
    }
    function clearPreview() { previewOpacity = -1 }
    function rounded(value) { return Math.round(Logic.clampOpacity(value) * 100) / 100 }

    function setDefaultOpacity(value) {
        SettingsService.set("appearance.panelOpacity", rounded(value))
        clearPreview()
    }
    // "auto" or any colour Logic.normalizeHex accepts; returns false when invalid. The panels'
    // ink follows the panel colour (Colors.surfaceDark), so any colour reads; a colour of the
    // other brightness still switches the theme, so the desktop and apps go along.
    function setColor(value, dark) {
        const next = value === "auto" ? "auto" : Logic.normalizeHex(value)
        if (!next.length || !SettingsService.set("appearance.panelColor", next)) return false
        const theme = Logic.themeForColor(next, dark)
        if (theme.length) SettingsService.set("appearance.theme", theme)
        return true
    }
}
