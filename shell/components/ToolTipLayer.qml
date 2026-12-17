import QtQuick
import qs.theme

// One tooltip bubble per window. Controls find it by walking up their parents, which an ancestor
// points here (`toolTipLayer`); a PopupWindow per control crashed the shell when several existed.
Item {
    id: layer
    anchors.fill: parent
    // Never takes the pointer: a bubble under the cursor would flicker forever.
    visible: bubble.opacity > 0

    // Held rather than bound: the control knows when the pointer arrived.
    property Item target: null
    property string label: ""
    // Kept while the bubble fades out, since `hide` clears `target` and `label` at once.
    property var shownSpot: null
    property string shownLabel: ""
    // A panel's layer is screen-sized but its surface is only the card and a margin, so bubbles are
    // kept inside the surface. Read at `show`: an open panel's surface holds still.
    property var shownBounds: ({ x: 0, y: 0, width: 0, height: 0 })

    function show(item, text) {
        if (!item || !text || !text.length) return
        layer.target = item
        layer.label = text
        layer.shownLabel = text
        layer.shownBounds = layer.windowBounds()
    }

    // Only the showing control may hide it, or one the pointer already left would close its successor.
    function hide(item) {
        if (item !== null && item !== layer.target) return
        layer.target = null
        layer.label = ""
    }

    // One wait per window rather than a Timer in each of hundreds of controls. Started and stopped by
    // hand: a one-shot Timer clears `running` when it fires, tearing down any binding on it.
    property ToolTipHost pending: null
    function arm(host) {
        if (!host) return
        layer.pending = host
        wait.interval = host.delay
        wait.restart()
    }
    function disarm(host) {
        if (host !== layer.pending) return
        wait.stop()
        layer.pending = null
    }
    Timer {
        id: wait
        onTriggered: {
            const host = layer.pending
            layer.pending = null
            if (host) host.show()
        }
    }

    // Outside a window (a test laying out the layer alone) the layer itself.
    function windowBounds() {
        const w = layer.Window.width, h = layer.Window.height
        if (!(w > 0) || !(h > 0)) return { x: 0, y: 0, width: layer.width, height: layer.height }
        const origin = layer.mapFromItem(null, 0, 0)
        const x0 = Math.max(0, origin.x), y0 = Math.max(0, origin.y)
        const x1 = Math.min(layer.width, origin.x + w), y1 = Math.min(layer.height, origin.y + h)
        return { x: x0, y: y0, width: Math.max(0, x1 - x0), height: Math.max(0, y1 - y0) }
    }

    // Read once per target: an animated position would drag the bubble along.
    readonly property var spot: {
        if (!target || !target.width) return null
        const point = layer.mapFromItem(target, 0, 0)
        return { x: point.x, y: point.y, width: target.width, height: target.height }
    }
    onSpotChanged: if (spot !== null) shownSpot = spot

    // Below the control, flipped above without room, always inside what the window shows; computed
    // here so a test can check it.
    readonly property bool above: shownSpot !== null
        && shownSpot.y + shownSpot.height + bubble.height + Metrics.spaceXs > shownBounds.y + shownBounds.height
    readonly property real bubbleX: shownSpot === null ? 0
        : Math.max(shownBounds.x + Metrics.spaceXs,
                   Math.min(shownBounds.x + shownBounds.width - bubble.width - Metrics.spaceXs,
                            shownSpot.x + shownSpot.width / 2 - bubble.width / 2))
    readonly property real bubbleWidth: bubble.width
    readonly property real bubbleY: shownSpot === null ? 0
        : above ? shownSpot.y - bubble.height - Metrics.spaceXs
                : shownSpot.y + shownSpot.height + Metrics.spaceXs
    readonly property real bubbleOpacity: bubble.opacity

    Rectangle {
        id: bubble
        // On the way out it fades where it was, with what it said.
        opacity: layer.spot !== null && layer.label.length > 0 ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Animations.hover; easing.type: Animations.easing }
        }
        x: layer.bubbleX
        y: layer.bubbleY
        // Capped width, never wider than the window; longer text wraps.
        width: label.width + Metrics.spaceSm * 2
        height: label.height + Metrics.spaceXs * 2
        // A semantic radius so the corner setting moves it too; one line of small print is thumbnail-sized.
        radius: Metrics.radiusInner
        color: Colors.solidSurface
        border.width: Metrics.borderWidth
        border.color: Colors.panelBorder

        ShellText {
            id: label
            x: Metrics.spaceSm
            y: Metrics.spaceXs
            width: Math.min(implicitWidth, Metrics.toolTipMaxWidth,
                            Math.max(0, layer.shownBounds.width - Metrics.spaceXs * 2 - Metrics.spaceSm * 2))
            text: layer.shownLabel
            role: "small"
            wrapMode: Text.Wrap
        }
    }
}
