import QtQuick
import qs.theme
import qs.services
import "../../services/LayoutLogic.js" as Logic

// One desktop widget or group where it sits on its screen: its frame, the
// room it lifts into on hover, where it goes and whether it shows. Either a
// window of its own holds it (WidgetPlacement, for a `live` widget) or the
// wallpaper's surface of its screen does (DesktopWidgets, for every other).
Item {
    id: root
    required property var screenModel
    required property string placementId
    readonly property var item: LayoutService.item(placementId)
    readonly property int hoverRoom: Effects.hoverTranslate + Metrics.spaceXxs
    // The wallpaper behind the frame and where the frame's top-left is on it,
    // for the blur a card draws itself in the wallpaper's surface
    // (WidgetFrame.backdrop). Null in a window of its own.
    property Item backdrop: null
    property alias frame: frame

    // Focus mode keeps only the clock on the desktop.
    readonly property bool hasClock: item !== null && (item.type === "clock"
        || (item.members !== undefined && LayoutService.members(item.id).some(entry => entry.type === "clock")))
    // While the editor arranges the widgets it draws them itself.
    readonly property bool shown: item !== null && item.visible && !(LayoutService.editMode && LayoutService.editsWidgets)
        && frame.hasContent && (!AdaptiveService.focusActive || hasClock)
    implicitWidth: Math.ceil(frame.implicitWidth)
    implicitHeight: Math.ceil(frame.implicitHeight) + hoverRoom
    // screenModel is briefly null while its monitor goes away (lid, unplug).
    readonly property var placementPosition: item && screenModel ? Logic.pixelPosition(item, implicitWidth, implicitHeight,
                                                                screenModel.width, screenModel.height)
                                         : ({ x: 0, y: 0 })

    onPlacementPositionChanged: report()
    onImplicitWidthChanged: report()
    onImplicitHeightChanged: report()
    function report() {
        if (!placementPosition || !screenModel) return
        LayoutService.reportRect(screenModel.name, placementId,
            { x: placementPosition.x, y: placementPosition.y, width: implicitWidth, height: implicitHeight })
    }

    WidgetFrame {
        id: frame
        y: root.hoverRoom
        item: root.item
        // A window of its own sits at the placement; in the wallpaper's
        // surface the slot itself does, and the frame maps to the screen.
        screenOrigin: root.backdrop !== null ? Qt.point(0, 0)
            : Qt.point(root.placementPosition ? root.placementPosition.x : 0, root.placementPosition ? root.placementPosition.y : 0)
        backdrop: root.backdrop
        backdropOrigin: Qt.point(root.x, root.y + root.hoverRoom)
    }
}
