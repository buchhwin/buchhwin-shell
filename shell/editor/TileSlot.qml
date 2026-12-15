import QtQuick
import qs.theme
import qs.shell.components

// One tile of the control center or card of the dashboard: the two surfaces
// are the same thing, so they place their tiles the same way. `surface` says
// whose ("quick" or "dashboard").
//
// The tiles keep their own files and their own conditions - a tile with
// nothing to show still hides itself. This only decides where a tile sits and
// whether it is there at all. What each panel shows is fixed since round 26:
// the tiles no longer lean, move, size or come off in an arrange mode.
//
// The place comes from the ArrangeArea, not from a layout, so the tiles glide
// to their places when the list or the panel's width changes.
ArrangeItem {
    id: slot
    required property string surface
    required property string type
    property Component content: null

    readonly property bool shown: tile.item !== null && tile.item.shown === true

    draggable: false
    resizable: false
    // The cell decides the size; this only says whether the tile holds a
    // place at all. A tile with nothing to show does not.
    contentHeight: visible ? 1 : 0
    visible: shown

    Loader {
        id: tile
        anchors.fill: parent
        sourceComponent: slot.content
        // The cell's shape, where the tile bodies can read it: a Component
        // declared at the root of another file sees the properties of the
        // Loader that created it, not of the item the Loader happens to sit
        // in. Putting these on the slot instead left every tile body reading
        // undefined.
        readonly property int gridW: slot.gridW
        readonly property int gridH: slot.gridH
        readonly property string fitClass: slot.fitClass
        // The type too, for the widget fallback.
        readonly property string tileType: slot.type
        // The cell decides the size and ShellCard does not clip, so a tile
        // that does not fit its cell painted over its neighbours instead of
        // being cut off at its own edge.
        clip: true
    }

    // Every tile of the control center wears the switch tiles' round ends
    // (Metrics.tileRadius, round 24), whatever it is - a slider, the player,
    // a desktop widget - so the grid reads as one family of pills.
    Binding {
        target: tile.item
        property: "radius"
        value: Metrics.tileRadius
        when: slot.surface === "quick" && tile.item !== null && tile.item.radius !== undefined
    }
}
