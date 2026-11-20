import Quickshell
import QtQuick
import qs.services
import "DesktopLogic.js" as Logic

// Creates a window of its own for every `live` desktop widget or group per
// screen (WidgetRegistry): the others are drawn into the wallpaper's surface
// (WallpaperLayer, DesktopWidgets). They show beside the bar or the notch,
// whichever the desktop mode is; a screen without live widgets has no widget
// surface at all.
Variants {
    model: Quickshell.screens

    Scope {
        id: screenScope
        required property var modelData

        Variants {
            model: Logic.placementsFor(LayoutService.placementIds(screenScope.modelData.name, false), true,
                                       id => Logic.placementTypes(LayoutService.item(id), LayoutService.members(id)),
                                       types => WidgetRegistry.ownSurface(types))
            WidgetPlacement {
                required property string modelData
                screenModel: screenScope.modelData
                placementId: modelData
            }
        }
    }
}
