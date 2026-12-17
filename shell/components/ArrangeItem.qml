import QtQuick
import qs.theme
import "../../services/arrange/FitLogic.js" as Fit

// One item on an ArrangeArea, placed by the area so neighbours can glide aside.
Item {
    id: item

    required property string itemId
    required property ArrangeArea area
    // Separate from the place the area hands back on purpose: binding one to the other is a loop.
    property real contentHeight: 0

    readonly property var cell: area ? area.cellOf(itemId) : null

    // The packer's grant in grid steps, for content that draws differently by size. Before the first
    // placement `small` is the answer that is wrong in no direction.
    readonly property int gridW: cell && cell.w ? cell.w : 1
    readonly property int gridH: cell && cell.h ? cell.h : 1
    readonly property string fitClass: cell ? Fit.fitClass(gridW, gridH) : "small"

    x: cell ? cell.x : 0
    y: cell ? cell.y : 0
    width: cell ? cell.width : 0
    height: cell ? cell.height : 0

    readonly property bool glides: Animations.motionEnabled && (!item.area || item.area.gliding)
    Behavior on x { enabled: item.glides; SpringMotion {} }
    Behavior on y { enabled: item.glides; SpringMotion {} }
    Behavior on width { enabled: item.glides; SpringMotion {} }
    Behavior on height { enabled: item.glides; SpringMotion {} }

    onContentHeightChanged: if (area) area.reportHeight(itemId, contentHeight)
    Component.onCompleted: if (area) area.reportHeight(itemId, contentHeight)
    Component.onDestruction: if (area) area.forgetHeight(itemId)
}
