import Quickshell
import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.shell.components
import "../../services/workspaces/WorkspaceLogic.js" as Logic
import "../../services/hypr/HiddenWindows.js" as Hidden
import "../../services/model/KeyedLogic.js" as Keyed

// Workspaces of this widget's monitor; the focused one is highlighted. Settings
// > Bar & notch chooses which workspaces are shown (the open ones, the open
// ones with the gaps filled, or a fixed number of slots - empty slots are
// dimmed and clicking one creates it) and how they are drawn (numbers, dots,
// or a dot for the one you are on).
// A row of pips across the bar, a column of them down it. `Grid` rather than a
// Row and a Column side by side: one element that can be either, so the pips,
// the styles and the click handling exist once.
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
    // ink once, which the Nothing look's dark theme shares with the notch
    // (#ffffff both): every bar and desktop took the notch's fills and its
    // short active bar (round 22).
    property bool onDark: false
    readonly property bool onNotch: onDark
    property color fillColor: onNotch ? Colors.notchButton : Colors.surface2
    property color fillHoverColor: onNotch ? Colors.notchHover : Colors.surface2Hover
    // The current workspace in the level fill, as WidgetBase.levelFill: the
    // raw accent was 1.3:1 for the teal on a light bar.
    readonly property color levelFill: onNotch ? Colors.notchAccent : Colors.accentFill
    // The setting is the one source, in the bar, the notch and on the
    // desktop alike: a per-item mode or style overrode it unseen (round 20 -
    // "the workspace style does nothing"). A profile ships its own values.
    readonly property string mode: SettingsService.value("workspaces.mode")
    readonly property var list: Logic.entries(root.mode, SettingsService.value("workspaces.count"),
        HyprlandService.workspaces.map(workspace => ({
            id: workspace.id,
            name: workspace.name,
            windows: Hidden.visibleCount(workspace.toplevels.values.map(toplevel => ({
                appId: toplevel.wayland ? toplevel.wayland.appId : "",
                ipcClass: toplevel.lastIpcObject ? toplevel.lastIpcObject.class : ""
            }))),
            // Every window, the hidden helpers too, and whether it is held
            // open: what tells a workspace on its way out (Logic.leaving).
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
        HyprlandService.focusedWorkspace !== null ? HyprlandService.focusedWorkspace.id : -1,
        // With the blocks on, a gone screen's empty workspaces (held open
        // after an undock) are not drawn here (Logic.idleStray).
        HyprlandService.perMonitor)
    readonly property string style: SettingsService.value("workspaces.style")
    property bool vertical: false
    // One row rather than a column count nothing reaches, which adds a
    // gap to the width (as PillBar's zones).
    rows: vertical ? -1 : 1
    columns: vertical ? 1 : -1
    // Bars carry their air in their slots (the capsule takes some of its
    // neighbours'), the other styles a gap between them.
    spacing: style === "bars" ? 0 : Metrics.spaceXs * scaleFactor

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
            readonly property bool labelled: Logic.showsLabel(root.style, modelData)
            // "pills": a standing capsule instead of a dot, in a narrower slot.
            readonly property bool pill: !labelled && root.style === "pills"
            // "bars": a small round dot, the active one a glowing capsule.
            readonly property bool bar: !labelled && root.style === "bars"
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
                : Math.max(pip.width, (slot.pill ? Metrics.workspacePillSlot : Metrics.iconMd) * root.scaleFactor)

            Rectangle {
                id: pip
                anchors.centerIn: parent
                // With a number in it the pip is a capsule and the active one
                // stretches. With nothing in it a capsule reads as a number
                // that failed to draw, so it becomes a circle - and the active
                // one says so by being larger rather than longer.
                // A pill stands: narrow, and the active one wider rather than
                // taller, so the row keeps one height.
                // A name is as wide as it needs, up to a cap, and elides past
                // it: "web" spilled out of a 24 px capsule over its
                // neighbours. Down a vertical bar the capsule keeps the
                // strip's width and the name elides inside it.
                readonly property real labelBase: (slot.current ? Metrics.iconXl : slot.unit) * root.scaleFactor
                width: slot.labelled
                    ? (root.vertical ? labelBase
                       : Math.max(labelBase, Math.min(label.implicitWidth + Metrics.spaceSm * root.scaleFactor,
                                                      Metrics.workspaceLabelMax * root.scaleFactor)))
                    : slot.pill
                    ? (slot.current ? Metrics.workspacePillActiveWidth : Metrics.workspacePillWidth) * root.scaleFactor
                    : slot.bar
                    ? (slot.current ? Metrics.workspaceBarActiveWidth : Metrics.workspaceBarWidth) * root.scaleFactor
                    : (slot.current ? Metrics.iconSm : Metrics.iconXs) * root.scaleFactor
                height: slot.labelled ? slot.height : slot.pill ? Metrics.workspacePillHeight * root.scaleFactor
                    : slot.bar ? (slot.current ? Metrics.workspaceBarHeight : Metrics.workspaceBarWidth) * root.scaleFactor : width
                radius: Math.min(width, height) / 2
                // A bare dot takes the muted ink the surface hands over: the
                // theme's surface tint vanished on the notch's black. Under
                // the pointer it takes the full ink - the capsule's hover
                // tint (15 % white) made a dot vanish exactly where it was
                // pointed at.
                // The active one is the accent in every style - dots, pills,
                // numbers and bars, the bar's glow with it (round 22, the
                // user); under the Ink swatch that is the ink. Bars: the dots
                // are that accent let through, an occupied workspace brighter
                // than an empty one (the user's reference, round 24).
                color: slot.current ? root.levelFill
                    : slot.bar ? Qt.rgba(root.levelFill.r, root.levelFill.g, root.levelFill.b,
                                         pipMouse.containsMouse ? Effects.workspaceDotHover
                                         : slot.modelData.occupied ? Effects.workspaceDotOccupied : Effects.workspaceDotEmpty)
                    : slot.labelled ? (pipMouse.containsMouse ? root.fillHoverColor : root.fillColor)
                    : pipMouse.containsMouse ? root.textColor : root.mutedTextColor
                opacity: slot.current || slot.bar || slot.modelData.occupied ? 1 : Effects.mutedOpacity
                // The bars' one motion: the active capsule stretching out and
                // the one left shrinking, short and timed. The other styles
                // keep no width animation (the frame cost below).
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
                    bold: true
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
