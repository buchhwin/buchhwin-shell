import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Changes form a draft; Apply asks to keep it, else it reverts after 15 s.
ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap

    readonly property var monitors: DisplayService.draft
    // On and not a mirror: a mirror stands where its source stands.
    readonly property var enabledMonitors: monitors.filter(monitor => !monitor.disabled && !(monitor.mirror && monitor.mirror.length))

    // One monitor's settings at a time; an unplugged choice falls back to the focused screen, then the first.
    property string selected: ""
    readonly property string chosen: {
        const names = monitors.map(monitor => monitor.name)
        if (names.indexOf(selected) >= 0) return selected
        const focused = monitors.find(monitor => monitor.focused)
        return focused ? focused.name : (names.length ? names[0] : "")
    }
    property string dragging: ""
    property var frozen: null          // layout box frozen while dragging

    // Monitors may have come or gone since the page was last on screen.
    PageActivity {
        onOpened: DisplayService.refresh()
    }

    function box() {
        if (frozen) return frozen
        const list = enabledMonitors
        if (!list.length) return { minX: 0, minY: 0, spanX: 1, spanY: 1 }
        const sizes = list.map(monitor => DisplayService.logicalSize(monitor))
        const minX = Math.min.apply(null, list.map(monitor => monitor.x))
        const minY = Math.min.apply(null, list.map(monitor => monitor.y))
        const maxX = Math.max.apply(null, list.map((monitor, index) => monitor.x + sizes[index].width))
        const maxY = Math.max.apply(null, list.map((monitor, index) => monitor.y + sizes[index].height))
        // Leave room around the layout so monitors can be dragged to any side.
        const padX = (maxX - minX) * 0.35, padY = (maxY - minY) * 0.35
        return { minX: minX - padX, minY: minY - padY, spanX: maxX - minX + padX * 2, spanY: maxY - minY + padY * 2 }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Arrangement"
        hint: "Drag to arrange; edges snap together."

        Rectangle {
            id: canvas
            Layout.fillWidth: true
            Layout.topMargin: Metrics.spaceXs
            Layout.bottomMargin: Metrics.spaceXs
            implicitHeight: Metrics.tileHeight * 3
            radius: Metrics.radiusInner
            color: Colors.sunken
            clip: true

            readonly property var layoutBox: root.box()
            readonly property real factor: Math.min(width / Math.max(1, layoutBox.spanX), height / Math.max(1, layoutBox.spanY))
            readonly property real offsetX: (width - layoutBox.spanX * factor) / 2
            readonly property real offsetY: (height - layoutBox.spanY * factor) / 2

            Repeater {
                // A count, not the array: a new array each nudge would rebuild the tiles and drop the focus.
                model: root.enabledMonitors.length
                Rectangle {
                    id: monitorRect
                    required property int index
                    readonly property var modelData: root.enabledMonitors[index] || null
                    // Guarded for the frame between an unplug and the delegate going.
                    readonly property var size: modelData ? DisplayService.logicalSize(modelData)
                                                          : ({ width: 0, height: 0 })
                    readonly property real homeX: modelData
                        ? canvas.offsetX + (modelData.x - canvas.layoutBox.minX) * canvas.factor : 0
                    readonly property real homeY: modelData
                        ? canvas.offsetY + (modelData.y - canvas.layoutBox.minY) * canvas.factor : 0
                    x: dragArea.drag.active ? x : homeX
                    y: dragArea.drag.active ? y : homeY
                    width: size.width * canvas.factor
                    height: size.height * canvas.factor
                    radius: Metrics.radiusInner
                    // The accent marks the chosen display only.
                    readonly property bool chosen: modelData !== null && modelData.name === root.chosen
                    color: chosen ? Colors.accentSoft : Colors.surface2
                    border.width: dragArea.drag.active || chosen ? Metrics.focusBorderWidth : Metrics.borderWidth
                    border.color: dragArea.drag.active || chosen ? Colors.accentLine : Colors.border
                    z: dragArea.drag.active ? 2 : 1

                    // One tab stop per monitor; the arrows nudge it, Shift finer.
                    activeFocusOnTab: !DisplayService.confirming
                    // Tab chooses too, like a click.
                    onActiveFocusChanged: if (activeFocus && modelData) root.selected = modelData.name
                    Keys.onLeftPressed: event => monitorRect.nudge(-1, 0, event)
                    Keys.onRightPressed: event => monitorRect.nudge(1, 0, event)
                    Keys.onUpPressed: event => monitorRect.nudge(0, -1, event)
                    Keys.onDownPressed: event => monitorRect.nudge(0, 1, event)

                    function nudge(dx, dy, event) {
                        if (!modelData) return
                        const fine = (event.modifiers & Qt.ShiftModifier) !== 0
                        DisplayService.nudge(modelData.name, dx, dy,
                                            fine ? Metrics.nudgeFineStep : Metrics.nudgeStep)
                    }

                    FocusRing { active: monitorRect.activeFocus; controlRadius: monitorRect.radius }

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 0
                        ShellText { Layout.alignment: Qt.AlignHCenter; text: String(monitorRect.index + 1); role: "headline" }
                        ShellText { Layout.alignment: Qt.AlignHCenter; text: monitorRect.modelData ? monitorRect.modelData.name : ""; role: "caption" }
                    }

                    MouseArea {
                        id: dragArea
                        anchors.fill: parent
                        enabled: !DisplayService.confirming && root.enabledMonitors.length > 1
                        cursorShape: enabled ? (drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                        drag.target: monitorRect
                        drag.threshold: Metrics.dragThreshold
                        // Set once the press has become a drag: a click alone moves nothing (it
                        // would snap a display sitting near a neighbour's edge).
                        property bool moved: false
                        // A click hands it the keyboard.
                        onPressed: {
                            moved = false
                            if (!monitorRect.modelData) return
                            monitorRect.forceActiveFocus()
                            root.selected = monitorRect.modelData.name
                            root.frozen = canvas.layoutBox
                        }
                        onPositionChanged: if (drag.active) moved = true
                        onReleased: {
                            if (monitorRect.modelData && moved) {
                                const logicalX = (monitorRect.x - canvas.offsetX) / canvas.factor + canvas.layoutBox.minX
                                const logicalY = (monitorRect.y - canvas.offsetY) / canvas.factor + canvas.layoutBox.minY
                                const snapped = DisplayService.snap(monitorRect.modelData.name, logicalX, logicalY,
                                                                    Metrics.snapThreshold / canvas.factor)
                                DisplayService.setPosition(monitorRect.modelData.name, snapped.x, snapped.y)
                            }
                            root.frozen = null
                        }
                    }
                }
            }
        }

        ShellText {
            Layout.fillWidth: true
            visible: DisplayService.overlapping
            text: "Displays overlap, so the pointer would land on the wrong screen. Drag them apart before applying."
            role: "small"; color: Colors.warning; wrapMode: Text.Wrap
        }
    }

    // Read in the frame between a monitor going and its section going.
    readonly property var noMonitor: ({ name: "", description: "", make: "", model: "", width: 0, height: 0, refresh: 0,
                                        scale: 1, transform: 0, vrr: 0, x: 0, y: 0, disabled: true, focused: false, mirror: "", modes: [] })

    Repeater {
        // A count, like the canvas, so the focused control survives a change.
        model: root.monitors.length
        SettingsSection {
            id: monitorSection
            required property int index
            readonly property var monitor: root.monitors[index] || root.noMonitor
            readonly property bool isMirror: !!monitor.mirror && monitor.mirror.length > 0
            readonly property var mirrorSources: DisplayService.mirrorChoices(monitor.name)
            readonly property bool on: !monitor.disabled
            // One at a time; a hidden section is left out of the layout.
            visible: monitor.name.length > 0 && monitor.name === root.chosen
            Layout.fillWidth: true
            title: "Display " + (index + 1) + " · " + monitor.name
            description: [monitor.make, monitor.model].filter(value => value && value.length).join(" ")

            // Every monitor, a disabled one too: it has no tile to click.
            SettingRow {
                visible: root.monitors.length > 1
                label: "Display"
                ShellSelect {
                    current: root.chosen
                    options: root.monitors.map((monitor, index) => ({
                        value: monitor.name,
                        label: (index + 1) + " · " + monitor.name + (monitor.disabled ? " (off)"
                            : monitor.mirror && monitor.mirror.length ? " (mirror)" : "")
                    }))
                    onSelected: value => root.selected = value
                }
            }
            SettingRow {
                label: "Enabled"
                ShellToggle {
                    checked: !monitorSection.monitor.disabled
                    // The last screen with a place of its own stays on.
                    enabledState: !DisplayService.confirming && (monitorSection.monitor.disabled || monitorSection.isMirror
                                                                || root.enabledMonitors.length > 1)
                    onToggled: value => DisplayService.setEnabled(monitorSection.monitor.name, value)
                }
            }

            SettingRow {
                visible: monitorSection.on && (monitorSection.isMirror || monitorSection.mirrorSources.length > 0)
                label: "Mirror"
                ShellSelect {
                    enabledState: !DisplayService.confirming
                    current: monitorSection.monitor.mirror || ""
                    options: [{ value: "", label: "Off" }].concat(monitorSection.mirrorSources
                        .concat(monitorSection.isMirror && monitorSection.mirrorSources.indexOf(monitorSection.monitor.mirror) < 0
                                ? [monitorSection.monitor.mirror] : [])
                        .map(name => ({ value: name, label: "Same as " + DisplayService.displayNumber(name) + " · " + name })))
                    onSelected: value => DisplayService.setMirror(monitorSection.monitor.name, value)
                }
            }

            SettingRow {
                visible: monitorSection.on
                label: "Resolution"
                ShellSelect {
                    options: DisplayService.resolutions(monitorSection.monitor.name)
                    current: monitorSection.monitor.width + "x" + monitorSection.monitor.height
                    onSelected: value => DisplayService.setResolution(monitorSection.monitor.name, value)
                }
            }
            SettingRow {
                visible: monitorSection.on
                label: "Refresh rate"
                ShellSelect {
                    options: DisplayService.refreshRates(monitorSection.monitor.name)
                    current: monitorSection.monitor.refresh.toFixed(2)
                    onSelected: value => DisplayService.setRefresh(monitorSection.monitor.name, value)
                }
            }
            SettingRow {
                visible: monitorSection.on
                label: "Scale"
                ShellSelect {
                    options: DisplayService.scaleChoices(monitorSection.monitor.name)
                        .map(scale => ({ value: String(scale), label: Math.round(scale * 100) + "%" }))
                    current: String(monitorSection.monitor.scale)
                    onSelected: value => DisplayService.setScale(monitorSection.monitor.name, value)
                }
            }
            SettingRow {
                visible: monitorSection.on
                label: "Orientation"
                ShellSelect {
                    options: DisplayService.transforms.map(item => ({ value: String(item.value), label: item.label }))
                    current: String(monitorSection.monitor.transform)
                    onSelected: value => DisplayService.setTransform(monitorSection.monitor.name, value)
                }
            }
            SettingRow {
                visible: monitorSection.on
                label: "Adaptive sync"
                description: "VRR / FreeSync"
                ShellSelect {
                    options: DisplayService.vrrModes.map(item => ({ value: String(item.value), label: item.label }))
                    current: String(monitorSection.monitor.vrr)
                    onSelected: value => DisplayService.setVrr(monitorSection.monitor.name, value)
                }
            }
            SettingRow {
                // A mirror stands where its source stands.
                visible: monitorSection.on && !monitorSection.isMirror
                label: "Position"
                ShellText { text: monitorSection.monitor.x + ", " + monitorSection.monitor.y; muted: true }
            }
        }
    }

    // Kept in view by SettingsPanel; names nothing inside this page, since another Loader creates it.
    property Component footer: Component {
        ShellCard {
            highlighted: DisplayService.confirming
            implicitHeight: actionRow.implicitHeight + Metrics.spaceMd * 2

            RowLayout {
                id: actionRow
                anchors.fill: parent
                anchors.margins: Metrics.spaceMd
                spacing: Metrics.spaceSm

                ShellIcon {
                    glyph: DisplayService.confirming ? Icons.busy : Icons.monitor
                    size: Metrics.iconMd
                    color: DisplayService.confirming ? Colors.accentForeground : Colors.mutedText
                }
                ShellText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    // A draft the displays changed under goes with a word; with nothing pending the
                    // glyph and the greyed buttons say it, and the line stays empty.
                    text: DisplayService.confirming ? "Keep these display settings? Reverting in " + DisplayService.countdown + " s"
                        : DisplayService.dirty ? "Unsaved changes"
                        : DisplayService.draftDropped === true ? "The displays changed, so the unsaved changes were discarded"
                        : ""
                }
                ShellButton {
                    text: DisplayService.confirming ? "Revert" : "Discard"
                    variant: "ghost"
                    enabledState: DisplayService.confirming || DisplayService.dirty
                    onClicked: DisplayService.confirming ? DisplayService.revert() : DisplayService.discard()
                }
                ShellButton {
                    text: DisplayService.confirming ? "Keep" : "Apply"
                    variant: "accent"
                    enabledState: DisplayService.confirming || (DisplayService.dirty && DisplayService.valid)
                    onClicked: DisplayService.confirming ? DisplayService.keep() : DisplayService.apply()
                }
            }
        }
    }

    // Only with fractional scaling: XWayland gets the scaled size and the compositor stretches X11 windows.
    SettingsSection {
        Layout.fillWidth: true
        visible: root.monitors.some(monitor => Number(monitor.scale) !== 1)
        title: "X11 applications"
        hint: "For apps started afterwards. One that ignores Xft.dpi comes up smaller and needs GDK_SCALE or QT_SCALE_FACTOR."

        SettingToggle {
            path: "display.xwaylandSharp"
            label: "Sharp X11 applications"
            description: "Real pixels instead of a stretched picture"
        }
    }
}
