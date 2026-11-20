import Quickshell
import QtQuick
import qs.services
import "DesktopLogic.js" as Logic

// The desktop widgets of one screen drawn into its wallpaper surface
// (WallpaperLayer) rather than a layer window each: a window is a render
// thread, a GL context and buffers of its own, and two clocks were two of
// each. Only the widgets that change at most about once a minute come here -
// Qt redraws the whole wallpaper window for any change in it; a `live` one
// (WidgetRegistry) keeps its own small window (WidgetHost).
//
// `regions` is where they take the pointer: the wallpaper surface's input
// region, so a click anywhere else on the desktop passes through as before.
Item {
    id: root
    required property var screenModel
    // The wallpaper's images, which the cards blur behind them themselves -
    // Hyprland's layer blur sees nothing behind the wallpaper surface.
    property Item backdrop: null

    // Under a fullscreen window nobody sees them: hidden, with no input
    // region. `coveredOn` is a property so a test can answer it in the
    // compositor's place, as ScreenCorners does.
    property var coveredOn: screen => HyprlandService.fullscreenOn(screen)
    readonly property bool covered: screenModel !== null && coveredOn(screenModel)
    visible: !covered

    readonly property var placements: screenModel === null ? []
        : Logic.placementsFor(LayoutService.placementIds(screenModel.name, false), false,
                              id => Logic.placementTypes(LayoutService.item(id), LayoutService.members(id)),
                              types => WidgetRegistry.ownSurface(types))

    // One region per placement, empty while it does not show (Region below).
    readonly property var regions: slots.instances.map(slot => slot.region)

    // Variants rather than a Repeater: it keeps the slots whose id is still
    // there when the list is made again, which it is on every layout change.
    Variants {
        id: slots
        model: root.placements
        WidgetSlot {
            id: slot
            required property string modelData
            parent: root
            screenModel: root.screenModel
            placementId: modelData
            backdrop: root.backdrop
            visible: shown
            x: placementPosition ? placementPosition.x : 0
            y: placementPosition ? placementPosition.y : 0
            width: implicitWidth
            height: implicitHeight
            property Region region: Region { item: slot.shown && !root.covered ? slot : null }
        }
    }
}
