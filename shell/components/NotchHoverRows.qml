import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import "../../services/notch/NotchLogic.js" as NotchLogic

// How the notch shows and opens, on the Bar & notch page: its visibility,
// what opens it, what the open notch shows, where panels open, the strip
// beside a taskbar and its size.
// Each change is an undo step (LayoutService.changeNotch), so Ctrl+Z in the
// layout editor reaches it. (The editor showed these rows too, until it
// became arranging only; the rows kept their file.)
ColumnLayout {
    id: root
    spacing: Metrics.spaceSm

    readonly property string mode: NotchService.hoverMode
    function set(key, value) { LayoutService.changeNotch("notch." + key, value) }

    SettingRow {
        Layout.fillWidth: true
        label: "Visibility"
        hint: NotchService.autoHide ? "Off the top edge until the pointer rests there, like a hidden dock; a click on it opens the overview. It reserves no space."
            : "On the screen all the time"
        SegmentedControl {
            Layout.fillWidth: true
            current: NotchService.visibility
            options: [{ value: "always", label: "Always" }, { value: "autohide", label: "Auto-hide" }]
            onSelected: value => root.set("visibility", value)
        }
    }
    SettingRow {
        Layout.fillWidth: true
        label: "Opens"
        hint: root.mode === "hover" ? "When the pointer rests on it"
            : root.mode === "click" ? "Only when it is clicked"
            : "Never; a click opens the dashboard"
        SegmentedControl {
            Layout.fillWidth: true
            current: root.mode
            options: [{ value: "hover", label: "Hover" }, { value: "click", label: "Click" }, { value: "off", label: "Never" }]
            onSelected: value => root.set("hoverMode", value)
        }
    }
    // What the open notch shows (notch.overviewStyle).
    SettingRow {
        Layout.fillWidth: true
        label: "Open notch"
        hint: "Custom is the one you arrange in the editor. Simple is one fixed line: the time and date, what is playing and the workspaces."
        SegmentedControl {
            Layout.fillWidth: true
            current: NotchService.overviewStyle
            options: [{ value: "custom", label: "Custom" }, { value: "simple", label: "Simple" }]
            onSelected: value => root.set("overviewStyle", value)
        }
    }
    SettingRow {
        Layout.fillWidth: true
        label: "Panels open"
        hint: NotchService.panelsFromNotch ? "Out of the notch or the pill, which makes way for them"
                                           : "Below the notch or the pill"
        SegmentedControl {
            Layout.fillWidth: true
            current: SettingsService.value("notch.panelOrigin")
            options: [{ value: "below", label: "Below" }, { value: "notch", label: "Out of the notch" }]
            onSelected: value => root.set("panelOrigin", value)
        }
    }
    // A taskbar along the whole edge of a screen, always shown, already
    // holds the clock and the status glyphs; "Hide" leaves them out of that
    // screen's strip and its bar (notch.dockDuplicates, NotchLogic.dockDuplicates;
    // the bar through BarLogic.withoutTypes). Shown only while there is
    // such a taskbar, as the Dock page shows "Start button" only with a start
    // button: without one Keep and Hide made no difference.
    SettingRow {
        Layout.fillWidth: true
        visible: DockService.enabled && DockService.span === "full" && DockService.visibility === "always"
        label: "Beside a taskbar"
        hint: "Leave out the clock and status icons a full taskbar on the same screen shows"
        SegmentedControl {
            Layout.fillWidth: true
            current: NotchService.dockDuplicates
            options: [{ value: "keep", label: "Keep" }, { value: "hide", label: "Hide" }]
            onSelected: value => root.set("dockDuplicates", value)
        }
    }
    // Steps, like a cursor's size: the whole strip larger or smaller.
    SettingRow {
        Layout.fillWidth: true
        label: "Size"
        hint: "How tall the notch is, in pixels, everything in its strip with it"
        // In pixels, as a cursor's size is chosen (the user, round 20): the
        // body's height at each step; the default is the preset's own.
        SegmentedControl {
            Layout.fillWidth: true
            current: NotchService.size
            options: NotchLogic.SIZE_NAMES.map(name => ({ value: name,
                label: String(Math.round(NotchService.storedBodyHeight * NotchLogic.sizeScale(name))) }))
            onSelected: value => root.set("size", value)
        }
    }
}
