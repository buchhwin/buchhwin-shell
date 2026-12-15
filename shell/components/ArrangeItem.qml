import QtQuick
import qs.theme
import "../../services/arrange/FitLogic.js" as Fit

// One item on an ArrangeArea. It takes its place from the area rather than
// from a layout, so a neighbour can glide aside when the list or the width
// changes. (Until round 26 it was also picked up, dropped and sized by its
// corner here.)
Item {
    id: item

    required property string itemId
    required property ArrangeArea area
    // Whether the item has anything to show: 0 leaves it out of the grid. The
    // area collects these and hands back a place; the two are separate
    // properties on purpose, because binding one to the other is a loop.
    property real contentHeight: 0

    readonly property var cell: area ? area.cellOf(itemId) : null

    // The size the packer granted this cell, in grid steps, and the shape that
    // follows from it. Content that draws differently at different sizes reads
    // these rather than measuring pixels it would have to know the surface to
    // interpret. Before the first placement there is no cell: `small` is the
    // answer that is wrong in no direction, and it is what a tile starts as.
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
