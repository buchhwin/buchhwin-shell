import QtQuick
import qs.theme
import "../../services/arrange/ArrangeLogic.js" as Arrange

// A grid that places its items itself, from ArrangeLogic.gridLayout, instead
// of leaving that to a layout: a QtQuick layout owns its children's geometry
// outright and cannot let them glide to a new place when the list or the
// width changes. The control center, the dashboard and the lock screen sit on
// it, each showing the active profile's stored list. Until round 26 the items
// were rearranged and sized here by dragging; the name stayed.
Item {
    id: area

    // What to lay out: [{ id, w, h }] in the stored order, each `w` columns
    // wide and `h` steps of `unit` tall. One step is a column and a row,
    // never a pixel, so the same layout holds on any screen and at any scale.
    property var model: []
    property int columns: 1
    property real gap: Metrics.panelGap
    property real unit: 1
    // Whether the items glide to their places. A surface that is landing
    // turns this off: every cell changes in every frame then.
    property bool animated: true

    // **And they do not glide for the first moment a surface is on screen.**
    // An item whose content is not ready yet reports no height and so holds no
    // place, and the ones after it pack into the slot it has not claimed; when
    // it arrives the whole grid corrects itself. That correction is right - the
    // resting order is the stored order either way, and nothing is written -
    // but gliding through it is the "opening the quick panel after a while
    // shuffles every widget once, and opening it straight away does not" that
    // was reported. On a second open the tiles are already there, which is why
    // it only happens cold.
    //
    // So the correction is made unseen rather than delayed: at this point the
    // panel is still animating in, and a tile that is simply *drawn* in its
    // right place costs nothing.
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

    // Whether each item has something to show, as the items report it (a
    // height of 0 is nothing). Replaced rather than mutated: a `var` map
    // changed in place emits no change signal, so nothing that reads it
    // would ever re-evaluate.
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

    // A cell's size is its own, but an item with nothing to show holds no
    // place: it reports a height of zero and is left out, the way a layout
    // skips an invisible child.
    readonly property var placement: Arrange.gridLayout(
        (model || []).filter(entry => area.heights[entry.id] !== 0)
                     .map(entry => ({ id: entry.id, w: entry.w, h: entry.h })),
        columns, width, gap, unit)

    // The resting rectangle of one item, or null while it is not placed yet.
    // It carries the size the packer granted, not the one the model asked for.
    function cellOf(id) {
        for (const cell of placement.cells) if (cell.id === id) return cell
        return null
    }

    implicitHeight: placement.height
}
