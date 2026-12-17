import QtQuick
import qs.theme
import "../../services/arrange/ArrangeLogic.js" as Arrange

// A grid that places its items itself from ArrangeLogic.gridLayout: a QtQuick layout owns its
// children's geometry and cannot let them glide to new places.
Item {
    id: area

    // [{ id, w, h }] in stored order, in columns and steps of `unit`, never pixels, so a layout holds
    // on any screen and scale.
    property var model: []
    property int columns: 1
    property real gap: Metrics.panelGap
    property real unit: 1
    // A landing surface turns this off: every cell changes every frame then.
    property bool animated: true

    // No glide in a surface's first moment either: items whose content is not ready report no height,
    // and the grid corrects itself as they arrive; gliding through that shuffled every widget on a cold open.
    readonly property bool gliding: animated && warm
    property bool warm: false
    onVisibleChanged: {
        area.warm = false
        if (visible) warmTimer.restart()
    }
    Component.onCompleted: if (visible) warmTimer.restart()
    Timer {
        id: warmTimer
        interval: Animations.popupOpen
        onTriggered: area.warm = true
    }

    // Replaced rather than mutated: a `var` map changed in place emits no change signal.
    property var heights: ({})
    function reportHeight(id, value) {
        const rounded = Math.round(value)
        if (area.heights[id] === rounded) return
        const next = Object.assign({}, area.heights)
        next[id] = rounded
        area.heights = next
    }
    function forgetHeight(id) {
        if (!(id in area.heights)) return
        const next = Object.assign({}, area.heights)
        delete next[id]
        area.heights = next
    }

    // An item reporting a height of zero holds no place, as a layout skips an invisible child.
    readonly property var placement: Arrange.gridLayout(
        (model || []).filter(entry => area.heights[entry.id] !== 0)
                     .map(entry => ({ id: entry.id, w: entry.w, h: entry.h })),
        columns, width, gap, unit)

    // The resting rectangle of one item, or null while unplaced; the size is the packer's grant, not the model's ask.
    function cellOf(id) {
        for (const cell of placement.cells) if (cell.id === id) return cell
        return null
    }

    implicitHeight: placement.height
}
