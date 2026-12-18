import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets as QsWidgets
import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "../../services/dock/PreviewLogic.js" as Preview

// An app's windows over the dock: the pointer resting on a running app shows a capture of
// each of its windows (live under the pointer) with its title. A click brings the window to
// the front, a middle click closes it. DockService says which app and where its icon is
// (`previewScreen`, `previewKey`, `previewIcon`); this only draws.
// Its own surface, made by Dock.qml's LazyLoader while a strip is up and let go after its
// fade, so the captures exist only then. One size for as long as it is up (PreviewLogic.js:
// the widest strip, since a resized layer surface shows stale frames; the strip moves
// inside it from app to app), and the input mask is the strip and the bridge to the dock.
// It never takes the keyboard. The pointer on it is told to the service from the window
// itself (hover stays with ancestors), which keeps the strip and the dock up meanwhile.
PanelWindow {
    id: window

    readonly property string screenName: DockService.previewScreen
    readonly property var target: Quickshell.screens.find(item => item.name === screenName) || null
    readonly property var room: target ? { width: target.width, height: target.height } : null
    readonly property var app: DockService.previewItem
    readonly property var windows: app ? app.windows : []
    readonly property string edge: DockService.position
    // A card as the switcher draws one: the capture in its window's shape, its title under it.
    readonly property real cardHeight: Metrics.spaceSm * 3 + Metrics.switcherPreviewHeight + titleMetrics.implicitHeight
    readonly property var card: ({ width: Metrics.switcherCardWidth, height: cardHeight })
    readonly property var size: Preview.surfaceSize(edge, card, Metrics.spaceSm, Metrics.spaceSm, Metrics.dockMenuWindows,
                                                    room, Metrics.dockLabelGap)
    readonly property var strip: Preview.stripSize(windows.length, card, Metrics.spaceSm, Metrics.spaceSm, Metrics.dockMenuWindows)
    readonly property var place: Preview.place(edge, DockService.previewIcon, DockService.placeOf(screenName),
                                               size, strip, room, Metrics.dockLabelGap)
    // Faded in once it is there, out before it goes (DockService.previewShown).
    property bool ready: false
    Component.onCompleted: ready = true
    readonly property bool showing: ready && DockService.previewShown

    screen: target
    visible: target !== null
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; left: true }
    margins { top: place.y; left: place.x }
    implicitWidth: size.width
    implicitHeight: size.height
    WlrLayershell.namespace: "buchhwin-dock-preview"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: maskArea }
    Item {
        id: maskArea
        x: window.place.mask.x
        y: window.place.mask.y
        width: window.place.mask.width
        height: window.place.mask.height
    }
    HoverHandler { onHoveredChanged: DockService.previewPointer(hovered) }

    // The titles' height, for the cards'.
    ShellText { id: titleMetrics; visible: false; text: "Ag" }

    // The tooltips' look, as the name it stands in for: a solid surface and
    // the panels' border.
    Rectangle {
        id: frame
        x: window.place.stripX
        y: window.place.stripY
        width: Math.min(window.strip.width, window.size.width)
        height: window.strip.height
        radius: Metrics.panelRadius(Metrics.spaceSm)
        color: Colors.solidSurface
        border.width: Metrics.borderWidth
        border.color: Colors.panelBorder
        opacity: window.showing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: window.showing ? Animations.popupOpen : Animations.popupClose; easing.type: window.showing ? Animations.easingEnter : Animations.easingExit } }

        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: Metrics.spaceSm
            orientation: ListView.Horizontal
            spacing: Metrics.spaceSm
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            // Keyed by address: the dock hands its windows on as the same objects while
            // they stay.
            model: ScriptModel { values: window.windows; objectProp: "address" }
            ScrollFeel { view: list }

            delegate: ShellCard {
                id: cardItem
                required property var modelData
                readonly property var toplevel: HyprlandService.toplevelFor(modelData.address)
                // Its own window only (HyprlandService.captureFor: the
                // titles it reads are this binding's too).
                readonly property var capture: HyprlandService.captureFor(modelData.address)
                readonly property string title: DockService.titleOf(modelData.address)
                // The largest box with the window's shape inside the preview area, as the
                // switcher's (the shape is known once the first frame came; the whole box
                // until then).
                readonly property real boxWidth: Metrics.switcherCardWidth - Metrics.spaceSm * 2
                readonly property var shape: captureLoader.item && captureLoader.item.hasContent ? captureLoader.item.sourceSize : null
                readonly property real aspect: shape && shape.width > 0 && shape.height > 0 ? shape.width / shape.height
                    : boxWidth / Metrics.switcherPreviewHeight
                width: Metrics.switcherCardWidth
                height: window.cardHeight
                level: 2
                interactive: true
                hovered: hover.hovered
                pressed: cardMouse.pressed && cardMouse.containsMouse

                HoverHandler { id: hover }

                Rectangle {
                    id: shot
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Metrics.spaceSm + (Metrics.switcherPreviewHeight - height) / 2
                    width: Math.min(cardItem.boxWidth, Metrics.switcherPreviewHeight * cardItem.aspect)
                    height: Math.min(Metrics.switcherPreviewHeight, cardItem.boxWidth / cardItem.aspect)
                    radius: Metrics.radiusInner
                    color: Colors.surface1
                    border.width: Metrics.borderWidth
                    border.color: Colors.border
                    clip: true

                    // Inside the frame's rounding: a Rectangle does not clip to its radius.
                    QsWidgets.ClippingRectangle {
                        anchors.fill: parent
                        anchors.margins: Metrics.borderWidth
                        radius: Math.max(0, shot.radius - Metrics.borderWidth)
                        color: "transparent"

                        // A capture of its own per app and window, made anew when the
                        // pointer moves to another app: a ScreencopyView handed another
                        // source kept the previous one's last frame until its next frame.
                        Loader {
                            id: captureLoader
                            anchors.fill: parent
                            readonly property string key: DockService.previewKey + "/" + cardItem.modelData.address
                            onKeyChanged: { active = false; active = true }
                            // Live only under the pointer (as in the overview): otherwise
                            // every window of the app streams while the strip is up. The
                            // others are the frame a view takes as its capture starts,
                            // taken again as the strip shows again - only once a frame has
                            // come: a captureFrame() before that logs "no recording
                            // context". One the pointer leaves keeps its last frame.
                            sourceComponent: ScreencopyView {
                                id: capture
                                captureSource: cardItem.capture
                                // The whole box, not the view's own size: that follows the
                                // shape the capture reports.
                                constraintSize: Qt.size(cardItem.boxWidth, Metrics.switcherPreviewHeight)
                                live: window.showing && hover.hovered
                                Connections {
                                    target: window
                                    function onShowingChanged() {
                                        if (window.showing && capture.captureSource && capture.hasContent) capture.captureFrame()
                                    }
                                }
                            }
                        }
                        ShellIcon {
                            anchors.centerIn: parent
                            visible: !captureLoader.item || !captureLoader.item.hasContent
                            glyph: Icons.window
                            size: Metrics.iconLg
                            color: Colors.mutedText
                        }
                    }
                }

                ShellText {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: Metrics.spaceSm
                    horizontalAlignment: Text.AlignHCenter
                    text: cardItem.title.length ? cardItem.title : window.app ? window.app.name : "Window"
                    elide: Text.ElideRight
                    color: cardItem.hovered ? Colors.text : Colors.mutedText
                }

                MouseArea {
                    id: cardMouse
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: event => {
                        const address = cardItem.modelData.address
                        DockService.hidePreview()
                        if (event.button === Qt.MiddleButton) DockService.closeWindow(address)
                        else DockService.focusWindow(address)
                    }
                }

                Accessible.role: Accessible.Button
                Accessible.name: cardItem.title.length ? cardItem.title : "Window"
            }
        }
    }
}
