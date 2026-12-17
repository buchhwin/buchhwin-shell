import Quickshell
import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.shell.components
import "../../services/workspaces/WorkspaceLogic.js" as Logic
import "../../services/hypr/HiddenWindows.js" as Hidden
import "../../services/model/KeyedLogic.js" as Keyed

// The open workspaces of this widget's monitor, as short bars: the one it
// shows a glowing capsule in the accent, a named one its name in a capsule.
// A row of pips across the bar, a column of them down it. `Grid` rather than a
// Row and a Column side by side: one element that can be either, so the pips
// and the click handling exist once.
Grid {
    id: root
    property var instance: null
    property real scaleFactor: 1
    property string sizeClass: "small"
    property bool hovered: false
    property string alignment: "right"
    property bool inGroup: false
    // The surface decides the ink: the notch is black in both themes, so a
    // widget placed there is handed its colours instead of the theme's.
    property color textColor: Colors.text
    property color mutedTextColor: Colors.mutedText
    // And the fills of a numbered capsule. The theme's surface tints are
    // made for panels: on the notch's black the light theme's `surface2` (a
    // dark tint) left the capsules invisible. The notch says so (`onDark`,
    // as it does to every widget that has one), so the fills follow it
    // there - its own button pair, as its controls use. Guessed from the
    // ink once, it went wrong where the panels' ink was the notch's white:
    // every bar and desktop took the notch's fills and its short active bar
    // (round 22).
    property bool onDark: false
    readonly property bool onNotch: onDark
    property color fillColor: onNotch ? Colors.notchButton : Colors.surface2
    property color fillHoverColor: onNotch ? Colors.notchHover : Colors.surface2Hover
    // The current workspace in the level fill, as WidgetBase.levelFill: the
    // raw accent was 1.3:1 for the teal on a light bar.
    readonly property color levelFill: onNotch ? Colors.notchAccent : Colors.accentFill
    readonly property var list: Logic.entries(HyprlandService.workspaces.map(workspace => ({
            id: workspace.id,
            name: workspace.name,
            windows: Hidden.visibleCount(workspace.toplevels.values.map(toplevel => ({
                appId: toplevel.wayland ? toplevel.wayland.appId : "",
                ipcClass: toplevel.lastIpcObject ? toplevel.lastIpcObject.class : ""
            }))),
            // Every window, the hidden helpers too, and whether a persistent
            // rule holds it: what tells a workspace on its way out
            // (Logic.leaving).
            toplevels: workspace.toplevels.values.length,
            kept: HyprlandService.keeps(workspace),
            screen: workspace.monitor ? workspace.monitor.name : ""
        })),
        instance ? instance.screen : "",
        // This screen's own active workspace, not the globally focused one:
        // with three bars, comparing against the global focus left two of them
        // showing no active pip at all.
        HyprlandService.activeWorkspaceOn(instance ? instance.screen : ""),
        HyprlandService.offsetFor(instance ? instance.screen : ""),
        HyprlandService.focusedWorkspace !== null ? HyprlandService.focusedWorkspace.id : -1)
    property bool vertical: false
    // One row rather than a column count nothing reaches, which adds a
    // gap to the width.
    rows: vertical ? -1 : 1
    columns: vertical ? 1 : -1
    // Bars carry their air in their slots (the capsule takes some of its
    // neighbours').
    spacing: 0

    property var lastList: ({ list: [] })
    function keptList(next) {
        const list = Keyed.keepList(lastList.list, next, "id")
        lastList.list = list
        return list
    }

    Repeater {
        // Matched by id, not rebuilt: a plain array threw every pip away on
        // each switch, in every screen's notch at once. Kept delegates get
        // their new modelData; the ones that stayed are handed over as the
        // same objects (`keptList`, services/model/KeyedLogic.js), or a
        // workspace that went took its neighbours' pips along.
        model: ScriptModel { values: root.keptList(root.list); objectProp: "id" }
        // A slot rather than the pip itself: a dot is smaller than the row is
        // tall, and a pointer should not have to find a 14 px target. The slot
        // keeps the full height and a hand's width whatever is drawn in it.
        Item {
            id: slot
            required property var modelData
            readonly property bool current: modelData.active
            readonly property bool labelled: Logic.showsLabel(modelData)
            // A short bar, the active one a glowing capsule.
            readonly property bool bar: !labelled
            readonly property real unit: Metrics.iconMd + Metrics.spaceXs
            // How far a bar has stretched into the capsule, 0..1, as it moves:
            // the air beside it narrows with it (workspaceBarActiveGap on each
            // side of a capsule, workspaceBarGap between two dots).
            readonly property real stretch: Math.max(0, Math.min(1, (pip.width / root.scaleFactor - Metrics.workspaceBarWidth)
                                                                   / (Metrics.workspaceBarActiveWidth - Metrics.workspaceBarWidth)))
            implicitHeight: slot.unit * root.scaleFactor
            implicitWidth: slot.bar
                ? pip.width + (Metrics.workspaceBarGap + slot.stretch
                               * (2 * Metrics.workspaceBarActiveGap - 2 * Metrics.workspaceBarGap)) * root.scaleFactor
                : Math.max(pip.width, Metrics.iconMd * root.scaleFactor)

            Rectangle {
                id: pip
                anchors.centerIn: parent
                // A name is as wide as it needs, up to a cap, and elides past
                // it: "web" spilled out of a 24 px capsule over its
                // neighbours. Down a vertical bar the capsule keeps the
                // strip's width and the name elides inside it.
                readonly property real labelBase: (slot.current ? Metrics.iconXl : slot.unit) * root.scaleFactor
                width: slot.labelled
                    ? (root.vertical ? labelBase
                       : Math.max(labelBase, Math.min(label.implicitWidth + Metrics.spaceSm * root.scaleFactor,
                                                      Metrics.workspaceLabelMax * root.scaleFactor)))
                    : (slot.current ? Metrics.workspaceBarActiveWidth : Metrics.workspaceBarWidth) * root.scaleFactor
                height: slot.labelled ? slot.height
                    : (slot.current ? Metrics.workspaceBarHeight : Metrics.workspaceBarWidth) * root.scaleFactor
                radius: Math.min(width, height) / 2
                // The active one is the accent, the bar's glow with it; under
                // the Ink swatch that is the ink. The others are that accent
                // let through, an occupied workspace brighter than an empty
                // one; a named one is a capsule in the surface's fill.
                color: slot.current ? root.levelFill
                    : slot.bar ? Colors.withAlpha(root.levelFill, pipMouse.containsMouse ? Effects.workspaceDotHover
                                                  : slot.modelData.occupied ? Effects.workspaceDotOccupied : Effects.workspaceDotEmpty)
                    : pipMouse.containsMouse ? root.fillHoverColor : root.fillColor
                opacity: slot.current || slot.bar || slot.modelData.occupied ? 1 : Effects.mutedOpacity
                // The bars' one motion: the active capsule stretching out and
                // the one left shrinking, short and timed. A named capsule
                // keeps no width animation (the frame cost below).
                Behavior on width {
                    enabled: slot.bar && Animations.motionEnabled
                    NumberAnimation { id: widthMotion; duration: Animations.control; easing.type: Animations.easing }
                }
                Behavior on height {
                    enabled: slot.bar && Animations.motionEnabled
                    NumberAnimation { id: heightMotion; duration: Animations.control; easing.type: Animations.easing }
                }
                // A soft halo in the capsule's own ink, on the active bar only:
                // a layer of a few pixels, drawn again only when it changes.
                // Not while the size moves: the layer and its blur follow the
                // item's size, so each frame of the stretch reallocated and
                // re-blurred them, in every notch and bar at once during the
                // workspace slide (round 22). The glow comes as it settles.
                // Its reach is a few pixels (workspaceGlowRadius): spread over
                // the default 32 px, the little capsule's light thinned out
                // to a few per cent and the halo was all but gone (round 24).
                layer.enabled: slot.bar && slot.current && !widthMotion.running && !heightMotion.running
                layer.effect: MultiEffect {
                    autoPaddingEnabled: true
                    blurMax: Math.round(Metrics.workspaceGlowRadius * root.scaleFactor)
                    shadowEnabled: true
                    shadowColor: pip.color
                    shadowBlur: Effects.workspaceGlowBlur
                    shadowOpacity: Effects.workspaceGlowOpacity
                    shadowScale: Effects.workspaceGlowScale
                    shadowHorizontalOffset: 0
                    shadowVerticalOffset: 0
                }
                // No spring on the width. It never ran while the pips were
                // rebuilt on every switch, and once they were kept it did -
                // and redrawing the notch for every frame of a workspace
                // slide cost 8-9 dropped frames in eight switches against
                // 0-5 without it (measured on a 4K monitor). The pip
                // changes with the slide, which is the motion already on
                // screen.
                // The number in the look's digits, as every number (round
                // 22); a name stays the font (DigitText takes only a reading).
                DigitText {
                    id: label
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, Math.max(0, parent.width - Metrics.spaceSm * root.scaleFactor))
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    visible: slot.labelled
                    // The number of *this monitor's* set, or a name the user
                    // chose. `id` is the compositor's and can be 23.
                    text: slot.labelled ? slot.modelData.label : ""
                    color: slot.current ? Colors.labelOn(root.levelFill) : slot.modelData.occupied ? root.textColor : root.mutedTextColor
                    pixelSize: Typography.smallSize * root.scaleFactor
                    // Bold dots, as every label-sized number (round 22).
                }
            }
            MouseArea {
                id: pipMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: HyprlandService.focusWorkspace(slot.modelData.id)
            }
        }
    }
}
