import QtQuick
import QtQuick.Effects

// Image clipped to a rounded rectangle or circle (radius >= size / 2).
// Plain `clip` only cuts rectangles, so the image is masked instead.
Item {
    id: root
    property alias source: image.source
    property alias fillMode: image.fillMode
    property real radius
    property int sourceWidth: 128
    // How much larger than its size the image is drawn (a tile scaled up as it is chosen):
    // its layer is made that much finer, so the grown picture is not an enlarged small one.
    property real detail: 1
    // A new source or size keeps the picture shown until the new one is in, rather than a
    // blank frame between.
    property bool retain: false
    // A mask another item already draws (a view's tiles share one): this one then draws none.
    property Item sharedMask: null
    readonly property int status: image.status

    Image {
        id: image
        anchors.fill: parent
        visible: false
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: root.sourceWidth
        retainWhileLoading: root.retain
        layer.enabled: true
        // Empty: the item's own size.
        layer.textureSize: root.detail > 1
            ? Qt.size(Math.ceil(width * root.detail * Screen.devicePixelRatio), Math.ceil(height * root.detail * Screen.devicePixelRatio))
            : Qt.size(0, 0)
    }

    Rectangle {
        id: mask
        anchors.fill: parent
        radius: Math.min(root.radius, Math.min(width, height) / 2)
        visible: false
        layer.enabled: root.sharedMask === null
        layer.smooth: true
    }

    MultiEffect {
        anchors.fill: parent
        source: image
        maskEnabled: true
        maskSource: root.sharedMask || mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
}
