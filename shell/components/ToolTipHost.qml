import QtQuick
import qs.theme

// The tooltip machinery every bubble-raising control shares. The layer is found when the pointer
// arrives (at construction the window is not there yet); the layer's timer is started by hand; and
// leaving, disabling, activating and destroying all hide the bubble, or it would stay forever.
Item {
    id: root
    // The control itself, not this helper: the helper has no size.
    property Item anchorItem: parent
    property string text: ""
    property int delay: Animations.toolTipDelay

    visible: false
    width: 0
    height: 0

    // Not called `layer`: that is Qt Quick's render-layer group, and shadowing it with a function
    // fails only at runtime ("layer is not a function").
    function findLayer() {
        let node = root.anchorItem ? root.anchorItem.parent : null
        while (node) {
            if (node.toolTipLayer) return node.toolTipLayer
            node = node.parent
        }
        return null
    }

    function arm() {
        if (!root.text.length) return
        const found = findLayer()
        if (found) found.arm(root)
    }

    function release() {
        const found = findLayer()
        if (!found) return
        found.disarm(root)
        found.hide(root.anchorItem)
    }

    function show() {
        const found = findLayer()
        if (found) found.show(root.anchorItem, root.text)
    }

    function hide() {
        const found = findLayer()
        if (found) found.hide(root.anchorItem)
    }

    Component.onDestruction: root.release()
}
