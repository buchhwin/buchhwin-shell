import Quickshell
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets as QsWidgets
import qs.theme
import qs.services
import "../../services/power/EffectsLogic.js" as EffectsLogic
// Registers the widget module so widgets can share WidgetBase.
import qs.shell.widgets

// Visual container for one widget or a group: style (minimal, capsule, card),
// hover feedback and click actions. Also used by the layout editor.
Item {
    id: root
    required property var item            // widget or group data
    property bool editing: false
    // Screen position of this frame's window, so clicks can open panels next to it.
    property point screenOrigin: Qt.point(0, 0)
    property bool interactive: !editing
    // The wallpaper behind the frame, when the frame is drawn into the
    // wallpaper's own surface (DesktopWidgets), and where the frame's top-left
    // lies on it. Hyprland blurs what is behind a translucent widget window
    // (the buchhwin-* layer rule), but nothing is behind the wallpaper
    // surface: the card blurs its piece of the wallpaper itself. Null in a
    // window of its own and in the editor, where Hyprland's blur still works.
    property Item backdrop: null
    property point backdropOrigin: Qt.point(0, 0)
    readonly property bool blursBehind: blurBehind.active
    readonly property bool isGroup: item !== null && item.members !== undefined
    readonly property var entries: isGroup ? LayoutService.members(item.id) : (item ? [item] : [])
    readonly property string styleName: item ? item.style : "minimal"
    readonly property real scaleFactor: !item ? 1
        : LayoutService.previewScale.id === item.id ? LayoutService.previewScale.scale : item.scale
    readonly property bool hovered: hover.hovered
    // False when every widget currently has nothing to show (no player, no
    // window). Counted from hasData instead of the measured width: a hidden
    // surface reports no width, so a widget whose data arrives later would
    // never become visible again.
    property int showingCount: 0
    readonly property bool hasContent: showingCount > 0
    function recount() {
        let count = 0
        for (let i = 0; i < entryRepeater.count; ++i) {
            const loader = entryRepeater.itemAt(i)
            if (loader && loader.showing) count += 1
        }
        showingCount = count
    }
    property bool pressed: false
    // A frame made only of widgets that do nothing when clicked (workspaces,
    // the active window, the recording chip) lifted on hover and dipped on
    // press like a button. The bar gates its pills the same way (Pill.qml).
    readonly property bool clickable: entries.some(entry => {
        const type = entry ? WidgetRegistry.type(entry.type) : null
        return type !== null && type.action.length > 0
    })
    readonly property bool lit: hovered && clickable

    readonly property int padX: styleName === "minimal" ? Metrics.spaceSm * scaleFactor
        : styleName === "capsule" ? Metrics.spaceLg * scaleFactor : Metrics.spaceLg * scaleFactor
    readonly property int padY: styleName === "minimal" ? Metrics.spaceXs * scaleFactor
        : styleName === "capsule" ? Metrics.spaceSm * scaleFactor : Metrics.spaceMd * scaleFactor

    implicitWidth: content.implicitWidth + padX * 2
    implicitHeight: content.implicitHeight + padY * 2

    HoverHandler { id: hover; enabled: root.interactive }

    Item {
        id: body
        visible: root.hasContent
        width: root.implicitWidth
        height: root.implicitHeight
        y: Animations.motionEnabled && root.lit ? -Effects.hoverTranslate : 0
        scale: Animations.motionEnabled && root.pressed && root.clickable ? Effects.pressScaleWide : 1
        Behavior on y { NumberAnimation { duration: Animations.move(Animations.hover); easing.type: Animations.easing } }
        Behavior on scale { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }

        // Hyprland's blur, as the layer rule gives a widget window: only where
        // the surface is at least 35 % opaque (ignore_alpha) - the card and
        // the capsule, not the minimal frame's faint hover fill - and not
        // while the blur is off (strength 0, lighter effects on battery).
        // Inside the border: its pixels are fainter than that, and Hyprland
        // leaves the wallpaper under them as it is.
        Loader {
            id: blurBehind
            anchors.fill: parent
            anchors.margins: background.border.width
            active: root.backdrop !== null && root.styleName !== "minimal" && background.color.a > 0.35
                && EffectsLogic.blurStrength(SettingsService.blurStrength, SettingsService.lightEffects === true) > 0
            sourceComponent: QsWidgets.ClippingRectangle {
                id: clip
                // decoration:blur:size as AppearanceService sets it, two
                // passes of Hyprland's dual Kawase blur (about four times the
                // size in reach), measured against a widget window's blur.
                readonly property int reach: Math.round((2 + SettingsService.blurStrength * 10) * 4)
                radius: Math.max(0, background.radius - blurBehind.anchors.margins)
                color: "transparent"
                ShaderEffectSource {
                    id: piece
                    visible: false
                    sourceItem: root.backdrop
                    // A margin of the blur's reach, so the edge blurs the
                    // wallpaper next to the card rather than nothing.
                    sourceRect: Qt.rect(root.backdropOrigin.x + blurBehind.anchors.margins - clip.reach,
                                        root.backdropOrigin.y + blurBehind.anchors.margins - clip.reach,
                                        clip.width + clip.reach * 2, clip.height + clip.reach * 2)
                    width: sourceRect.width
                    height: sourceRect.height
                }
                MultiEffect {
                    x: -clip.reach
                    y: -clip.reach
                    width: piece.width
                    height: piece.height
                    source: piece
                    autoPaddingEnabled: false
                    blurEnabled: true
                    blur: 1
                    blurMax: clip.reach
                }
                // Hyprland's contrast after the blur (decoration:blur:contrast,
                // its default 0.8916 around the middle; the brightness is 1 by
                // default in Hyprland 0.57): 0.8916 x + 0.0542, which a mid grey at
                // 10.84 % draws exactly.
                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0.5, 0.5, 0.5, 1) // style: the middle of Hyprland's contrast, not a theme colour
                    opacity: 0.1084
                }
            }
        }

        Rectangle {
            id: background
            anchors.fill: parent
            // The capsule stays round like the bar's pills; the card takes
            // the card radius so it follows the shell corner setting with
            // every other card.
            radius: root.styleName === "capsule" ? height / 2 : Metrics.radiusCard
            color: root.styleName === "minimal" ? Colors.surface1 : Colors.panelFor("widgets")
            border.width: root.styleName === "card" || (root.styleName === "minimal" && root.lit) ? Metrics.borderWidth : 0
            border.color: Colors.panelBorder
            opacity: root.styleName === "minimal" ? (root.lit ? 1 : 0) : 1
            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
        }

        // The padding around the widgets is part of the frame that lifts, so
        // it answers a click too: a frame that rose under the pointer and then
        // ignored the click on its own edge was half a button. Below the
        // widgets, which keep their own clicks; a click here goes to the
        // widget nearest along the row.
        MouseArea {
            anchors.fill: parent
            enabled: root.interactive && root.clickable
            cursorShape: Qt.PointingHandCursor
            onPressedChanged: root.pressed = pressed
            onClicked: mouse => {
                let nearest = null, distance = Infinity
                for (let i = 0; i < entryRepeater.count; ++i) {
                    const loader = entryRepeater.itemAt(i)
                    if (!loader || !loader.showing) continue
                    const centre = loader.mapToItem(body, loader.width / 2, 0).x
                    if (Math.abs(centre - mouse.x) < distance) {
                        distance = Math.abs(centre - mouse.x)
                        nearest = loader
                    }
                }
                if (nearest) root.activate(nearest.modelData.type)
            }
        }

        RowLayout {
            id: content
            anchors.centerIn: parent
            spacing: Metrics.spaceMd * root.scaleFactor
            // Minimal widgets sit directly on the wallpaper; a soft shadow keeps them readable.
            layer.enabled: root.styleName === "minimal" && root.hasContent
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Colors.textHalo
                shadowBlur: 0.5
                shadowVerticalOffset: Effects.shadowOffsetSm
            }

            Repeater {
                id: entryRepeater
                model: root.entries
                onItemAdded: root.recount()
                onItemRemoved: Qt.callLater(root.recount)
                delegate: Loader {
                    id: loader
                    required property var modelData
                    readonly property bool showing: item !== null && item.hasData !== false
                    source: WidgetRegistry.source(modelData.type)
                    visible: showing
                    onShowingChanged: root.recount()
                    Layout.alignment: Qt.AlignVCenter
                    onLoaded: {
                        item.instance = Qt.binding(() => loader.modelData)
                        item.scaleFactor = Qt.binding(() => root.scaleFactor)
                        item.sizeClass = Qt.binding(() => root.isGroup ? "small" : loader.modelData.size)
                        item.hovered = Qt.binding(() => root.hovered)
                        item.alignment = Qt.binding(() => root.item ? root.item.anchorX : "right")
                        item.inGroup = Qt.binding(() => root.isGroup)
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: root.interactive
                        onPressedChanged: root.pressed = pressed
                        cursorShape: WidgetRegistry.type(loader.modelData.type)
                            && WidgetRegistry.type(loader.modelData.type).action.length ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.activate(loader.modelData.type)
                    }
                }
            }
        }
    }

    // A widget's registry action, opened out of this frame.
    function activate(typeName) {
        const entry = WidgetRegistry.type(typeName)
        if (!entry || !entry.action.length) return
        // Open below the widget, or above it in the lower half of the screen.
        const topLeft = root.mapToItem(null, 0, 0)
        const left = root.screenOrigin.x + topLeft.x
        const top = root.screenOrigin.y + topLeft.y
        const screenHeight = root.QsWindow.window && root.QsWindow.window.screen ? root.QsWindow.window.screen.height : 0
        const lower = screenHeight > 0 && top + root.height / 2 > screenHeight / 2
        // The rect the widget occupies, so the panel grows
        // out of it rather than appearing beside it.
        const origin = { originX: left, originY: top, originWidth: root.width, originHeight: root.height }
        // `actionArgs` is how a widget says *where* in the
        // panel it means - Settings opens on a page, not
        // at the top of a list of twenty.
        PanelService.toggle(entry.action, Object.assign(origin, lower
            ? { anchorX: left + root.width / 2, anchorBottom: top - Metrics.spaceSm }
            : { anchorX: left + root.width / 2, anchorTop: top + root.height + Metrics.spaceSm },
            entry.actionArgs || {}))
    }
}
