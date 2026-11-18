import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import "../../services/notch/NotchLogic.js" as NotchLogic

// How the notch opens, on the Bar & notch page: the mode, what a click does
// and the two delays - and the colour of its status glyphs and its height.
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
    SettingRow {
        Layout.fillWidth: true
        visible: root.mode === "hover"
        label: "Click"
        hint: "What a click on the collapsed notch opens"
        SegmentedControl {
            Layout.fillWidth: true
            current: NotchService.clickAction
            options: [{ value: "dashboard", label: "Dashboard" }, { value: "expand", label: "Overview" }]
            onSelected: value => root.set("clickAction", value)
        }
    }
    // The other two buttons. Off unless chosen; the left click above is not
    // touched by them.
    readonly property var buttonOptions: [
        { value: "none", label: "Nothing" }, { value: "dashboard", label: "Dashboard" },
        { value: "controlCenter", label: "Control center" }, { value: "notifications", label: "Notifications" },
        { value: "launcher", label: "Launcher" }, { value: "clipboard", label: "Clipboard" },
        { value: "mediaPopup", label: "Media" }, { value: "playPause", label: "Play/pause" },
        { value: "overview", label: "Workspaces overview" }
    ]
    SettingRow {
        Layout.fillWidth: true
        label: "Middle-click"
        hint: "On the collapsed notch"
        ShellSelect {
            Layout.fillWidth: true
            options: root.buttonOptions
            current: NotchService.middleAction
            onSelected: value => root.set("middleAction", value)
        }
    }
    SettingRow {
        Layout.fillWidth: true
        label: "Right-click"
        hint: "On the collapsed notch"
        ShellSelect {
            Layout.fillWidth: true
            options: root.buttonOptions
            current: NotchService.rightAction
            onSelected: value => root.set("rightAction", value)
        }
    }
    SettingRow {
        Layout.fillWidth: true
        visible: NotchService.shape !== "pill"
        label: "Panels open"
        hint: NotchService.panelsFromNotch ? "Out of the notch, which makes way for them"
                                           : "Below the notch"
        SegmentedControl {
            Layout.fillWidth: true
            current: SettingsService.value("notch.panelOrigin")
            options: [{ value: "below", label: "Below" }, { value: "notch", label: "Out of the notch" }]
            onSelected: value => root.set("panelOrigin", value)
        }
    }
    SettingRow {
        Layout.fillWidth: true
        labelFills: true
        label: "Swipe between pages"
        hint: "Scroll or swipe on the collapsed notch: the date on the left, what is playing on the right"
        ShellToggle { checked: NotchService.swipe; onToggled: value => root.set("swipe", value) }
    }
    // The delays say their value after the slider, like every other slider
    // in Settings; it used to be the row's hint, which is only read once the
    // pointer has rested on the "i" for a second. What is shown is what a
    // release stores: the value in steps of 10 ms, live while it is dragged.
    function delayText(slider, stored) {
        return Math.round((slider.pressed ? slider.liveValue : stored) / 10) * 10 + " ms"
    }
    // Wide enough for the longest value, so the sliders keep their length
    // while the number grows a digit under the pointer, and the two of them
    // end in the same place.
    TextMetrics {
        id: delayWidth
        font: openValue.font
        text: NotchLogic.CLOSE_DELAY.max + " ms"
    }
    SettingRow {
        id: openRow
        Layout.fillWidth: true
        visible: root.mode === "hover"
        label: "Open after"
        hint: "How long the pointer rests on the notch before it opens"
        ShellSlider {
            id: openSlider
            Layout.fillWidth: true
            from: NotchLogic.OPEN_DELAY.min; to: NotchLogic.OPEN_DELAY.max
            value: NotchService.openDelay
            onReleased: value => root.set("openDelay", Math.round(value / 10) * 10)
        }
        ShellText {
            id: openValue
            text: root.delayText(openSlider, NotchService.openDelay)
            role: "small"
            muted: true
            horizontalAlignment: Text.AlignRight
            Layout.minimumWidth: Math.ceil(delayWidth.advanceWidth)
        }
    }
    SettingRow {
        Layout.fillWidth: true
        visible: root.mode !== "off"
        label: "Close after"
        hint: "Once the pointer leaves the notch"
        ShellSlider {
            id: closeSlider
            Layout.fillWidth: true
            from: NotchLogic.CLOSE_DELAY.min; to: NotchLogic.CLOSE_DELAY.max
            value: NotchService.closeDelay
            onReleased: value => root.set("closeDelay", Math.round(value / 10) * 10)
        }
        ShellText {
            text: root.delayText(closeSlider, NotchService.closeDelay)
            role: "small"
            muted: true
            horizontalAlignment: Text.AlignRight
            Layout.minimumWidth: Math.ceil(delayWidth.advanceWidth)
        }
    }
    // Shown whatever the shape: a pill carries the same glyphs as a notch.
    SettingRow {
        Layout.fillWidth: true
        label: "Status icons"
        hint: "In the accent instead of white; charging, low and unread keep their colors"
        SegmentedControl {
            Layout.fillWidth: true
            current: NotchService.accentGlyphs
            options: [{ value: "off", label: "Off" }, { value: "overview", label: "Overview" }, { value: "all", label: "Everywhere" }]
            onSelected: value => root.set("accentGlyphs", value)
        }
    }
    // A taskbar along the whole edge of a screen, always shown, already
    // holds the clock and the status glyphs; "Hide" leaves them out of that
    // screen's strip and its bar (notch.dockDuplicates, NotchLogic.dockDuplicates;
    // the bar through BarLogic.withoutTypes).
    SettingRow {
        Layout.fillWidth: true
        label: "Beside a taskbar"
        hint: "Leave out the clock and status icons a full taskbar on the same screen shows"
        SegmentedControl {
            Layout.fillWidth: true
            current: NotchService.dockDuplicates
            options: [{ value: "keep", label: "Keep" }, { value: "hide", label: "Hide" }]
            onSelected: value => root.set("dockDuplicates", value)
        }
    }
    // The collapsed body's height (notch.bodyHeight), the one size of the
    // notch a drag does not set: the editor drags the strip sideways only.
    // Like the delays it is stored once, on release - one undo step, and one
    // remap of the surface while space is reserved - and the value beside it
    // follows the knob meanwhile. A pill is the same body, so it is shown for
    // both shapes. The corners keep their number; the notch draws them at no
    // more than half of this (NotchLogic.collapsedRadius).
    // Steps, like a cursor's size: the whole strip larger or smaller.
    SettingRow {
        Layout.fillWidth: true
        label: "Size"
        hint: "The notch and everything in its strip, larger or smaller"
        SegmentedControl {
            Layout.fillWidth: true
            current: NotchService.size
            options: [{ value: "small", label: "Small" }, { value: "default", label: "Default" },
                      { value: "large", label: "Large" }, { value: "xlarge", label: "Extra large" }]
            onSelected: value => root.set("size", value)
        }
    }
    SettingRow {
        Layout.fillWidth: true
        label: "Height"
        hint: "How tall the collapsed notch or pill is; a preset brings its own"
        ShellSlider {
            id: heightSlider
            Layout.fillWidth: true
            from: NotchLogic.BODY_HEIGHT.min; to: NotchLogic.BODY_HEIGHT.max
            value: NotchService.storedBodyHeight
            onReleased: value => {
                const next = NotchLogic.bodyChange("bodyHeight", value, NotchService.storedBodyHeight)
                if (next !== null) root.set("bodyHeight", next)
            }
        }
        ShellText {
            text: Math.round(heightSlider.pressed ? heightSlider.liveValue : NotchService.storedBodyHeight) + " px"
            role: "small"
            muted: true
            horizontalAlignment: Text.AlignRight
            // The delays' width, so the three sliders end in the same place.
            Layout.minimumWidth: Math.ceil(delayWidth.advanceWidth)
        }
    }
}
