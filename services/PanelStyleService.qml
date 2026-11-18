pragma Singleton
import Quickshell
import QtQuick
import "appearance/PanelStyleLogic.js" as Logic

// Panel background colour and transparency per window group
// (Settings > Appearance > Panels). Sliders preview values here while they
// are dragged, so open panels follow at once; settings.json is written on release.
Singleton {
    id: root

    readonly property var groups: Logic.GROUPS
    readonly property real minOpacity: Logic.MIN_OPACITY
    // A group's own floor (the dock goes to 0).
    function minOpacityFor(group) { return Logic.minOpacity(Logic.groupFor(group)) }
    // The least a light surface is drawn with, whatever the slider says
    // (PanelStyleLogic.LIGHT_MIN_OPACITY says why).
    readonly property real lightMinOpacity: Logic.LIGHT_MIN_OPACITY
    // "auto" (theme colours) or "#rrggbb".
    readonly property string color: Logic.colorSetting(SettingsService.value("appearance.panelColor"))
    readonly property bool customColor: color !== "auto"
    readonly property bool lightColor: customColor && Logic.isLight(color)
    // Group key (or "default" for the global slider) → opacity while dragging.
    property var preview: ({})
    readonly property real defaultOpacity: typeof preview["default"] === "number"
        ? Logic.clampOpacity(preview["default"]) : SettingsService.panelOpacity

    function groupFor(id) { return Logic.groupFor(id) }
    // Since round 20 one transparency is every panel's; only the dock may
    // have its own (dock.opacity, -1 follows the panels; Settings > Dock).
    function ownPath(group) { return Logic.groupFor(group) === "dock" ? "dock.opacity" : "" }
    function stored(group) { return ownPath(group).length ? SettingsService.value(ownPath(group)) : -1 }
    function hasOwnOpacity(group) {
        const key = Logic.groupFor(group)
        return typeof preview[key] === "number" || Logic.isOverride(stored(key))
    }
    // Effective opacity for a ShellPanel id or group key.
    function opacity(id) {
        const key = Logic.groupFor(id)
        const own = typeof preview[key] === "number" ? preview[key] : stored(key)
        return Logic.effectiveOpacity(key, own, defaultOpacity)
    }
    function rgb(hex) { return Logic.parseHex(hex) }
    function hoverRgb(hex) { return Logic.hoverRgb(hex) }
    function normalizeHex(text) { return Logic.normalizeHex(text) }
    function isLight(hex) { return Logic.isLight(hex) }
    function surfaceOpacity(alpha, light, group) { return Logic.surfaceOpacity(alpha, light, group === undefined ? undefined : Logic.groupFor(group)) }
    function matchesTheme(dark) { return Logic.matchesTheme(color, dark) }

    // A slider drag calls this on every pointer move, and each new `preview`
    // re-evaluates every panel colour in the shell (Colors.panelFor). Only a
    // change of a whole percent is one (round 22): what is stored is rounded
    // to that anyway (`rounded`).
    function setPreview(group, value) {
        const shown = Math.round(Logic.clampOpacity(value, Logic.groupFor(group)) * 100) / 100
        if (preview[group] === shown) return
        const next = Object.assign({}, preview)
        next[group] = shown
        preview = next
    }
    function clearPreview(group) {
        if (!(group in preview)) return
        const next = Object.assign({}, preview)
        delete next[group]
        preview = next
    }
    function rounded(value, group) { return Math.round(Logic.clampOpacity(value, group) * 100) / 100 }

    function setDefaultOpacity(value) {
        SettingsService.set("appearance.panelOpacity", rounded(value))
        clearPreview("default")
    }
    // Starting an own value copies the current effective opacity.
    function setOwnOpacity(group, value) {
        const key = Logic.groupFor(group)
        if (ownPath(key).length) SettingsService.set(ownPath(key), rounded(value === undefined ? opacity(key) : value, key))
        clearPreview(key)
    }
    function useDefaultOpacity(group) {
        const key = Logic.groupFor(group)
        if (ownPath(key).length) SettingsService.set(ownPath(key), -1)
        clearPreview(key)
    }
    // "auto" or any colour Logic.normalizeHex accepts; returns false when invalid.
    // The panels' ink follows the panel colour itself (Colors.surfaceDark), so
    // any colour reads; a colour of the other brightness still switches the
    // theme (`dark` is the current theme brightness), so the desktop, the apps
    // and the widgets on the wallpaper go along with the panels.
    function setColor(value, dark) {
        const next = value === "auto" ? "auto" : Logic.normalizeHex(value)
        if (!next.length || !SettingsService.set("appearance.panelColor", next)) return false
        const theme = Logic.themeForColor(next, dark)
        if (theme.length) SettingsService.set("appearance.theme", theme)
        return true
    }
}
