import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.theme
import qs.services
import "../../services/wallpaper/WallpaperLogic.js" as Logic

// Desktop background per screen with a short cross-fade between images. It takes no input:
// the pointer passes through to the desktop.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: window
        required property var modelData
        screen: modelData
        color: Colors.background
        exclusiveZone: -1
        anchors { top: true; bottom: true; left: true; right: true }
        WlrLayershell.namespace: "buchhwin-wallpaper"
        WlrLayershell.layer: WlrLayer.Background
        mask: Region {}

        property bool showFirst: true
        // Whether the next switch between the two images fades. Only from one picture to
        // another: the first picture after the start and a picture decoded again for a new
        // size (refit) have nothing to fade from, and a login fade was some fifty 4K frames
        // per screen in the busiest seconds of a start, after which Mesa kept a third
        // buffer (~33 MB) on a surface that never redraws. Those show at once.
        property bool fades: false
        // Shows `image`, which is Ready: the other one fades out, or goes at
        // once and is let go here, since no fade ends to let it go.
        function show(image) {
            const other = image === first ? second : first
            if (image.path.length) drawnShown = false
            fades = other.path.length > 0 && other.path !== image.path && other.status === Image.Ready
            showFirst = image === first
            if (!fades) release(other)
        }
        // Decode for the screen's real pixel count, and only the part the screen shows:
        // with the screen's size alone PreserveAspectCrop decodes the picture to *cover* it
        // and keeps what the crop cuts off. Knowing the picture's own size
        // (WallpaperService.sizeOf), each image is decoded to exactly the screen's part
        // (WallpaperLogic.decodeGeometry); without it, to the screen's size.
        // The screen's `devicePixelRatio` is Wayland's whole-number output scale (2 at
        // 1.667), while the surface is drawn at the fractional one, so it would ask for far
        // more pixels than shown (47 MB instead of 33 per 4K screen). The surface covers
        // the whole screen, so its pixels are the mode's (turned for a rotated screen).
        // Quickshell's own Hyprland monitor reports no scale under Hyprland 0.56;
        // DisplayService has the mode.
        readonly property var liveMonitor: DisplayService.monitors.find(item => item.name === modelData.name) || null
        readonly property bool turned: liveMonitor !== null && liveMonitor.transform % 2 === 1
        readonly property real pixelRatio: Math.max(1, modelData.devicePixelRatio)
        readonly property int textureWidth: liveMonitor && liveMonitor.width > 0
            ? (turned ? liveMonitor.height : liveMonitor.width) : Math.ceil(window.width * pixelRatio)
        readonly property int textureHeight: liveMonitor && liveMonitor.height > 0
            ? (turned ? liveMonitor.width : liveMonitor.height) : Math.ceil(window.height * pixelRatio)
        readonly property string targetPath: WallpaperService.currentFor(modelData.name)
        // The drawn wallpaper below the images: from the moment there is
        // known to be no picture until a picture is up again, so a picture
        // fading out shows it through and a new one comes in over it.
        readonly property bool drawnWanted: WallpaperService.nothingToShow && !targetPath.length
        property bool drawnShown: false
        onDrawnWantedChanged: if (drawnWanted) drawnShown = true
        onTargetPathChanged: if (sized) apply(targetPath)
        // The first picture waits for the mode and for the pictures' sizes
        // kept from the last run (at most 2 s): a size that arrives after the
        // load decodes the image again, a second decode at login.
        readonly property bool sized: (liveMonitor !== null && WallpaperService.sizesRead) || sizeWait.expired
        onSizedChanged: if (sized && !first.path.length && !second.path.length) load(first, targetPath)
        Timer {
            id: sizeWait
            property bool expired: false
            running: true
            interval: 2000
            onTriggered: expired = true
        }

        // Into the hidden image; the cross-fade starts once it is Ready.
        // `again` decodes a picture that is there already once more (refit).
        function apply(path, again) {
            const target = showFirst ? second : first
            // No picture (the wallpaper cleared): the shown one goes - faded
            // out where it fades - instead of staying until a picture comes.
            // An empty image never reaches Ready, which is what shows one.
            if (!path.length) {
                load(target, "")
                show(target)
                return
            }
            if (!again && target.path === path) {
                // A change undone during the fade: the picture is still in
                // the image fading out, so it fades back in.
                if (path.length && target.status === Image.Ready) show(target)
                return
            }
            load(target, path)
        }

        // The source as an encoded url: a "#", "?" or "%41" in a file name would read as a
        // fragment, a query or an escape. The source goes first, so a new size never
        // decodes the old picture once more; then the size and the clip for this screen.
        function load(image, path) {
            image.source = ""
            image.path = path
            image.geometry = path.length ? Logic.decodeGeometry(WallpaperService.sizeOf(path), textureWidth, textureHeight) : null
            image.source = Logic.folderUrl(path)
        }

        // The screen's pixels changed (a new mode, a rotation, the mode that
        // came after the 2 s wait), or the picture's size turned out to be
        // another than the one it was decoded for (Logic.needsRedecode):
        // decoded again into the hidden image and faded over. Reloaded where
        // it is, an Image shows nothing until the new decode is in.
        // Not while another picture is on its way in: that one is checked
        // when it is Ready, and decoding this one again into the same image
        // would throw the change away.
        function refit() {
            const shown = showFirst ? first : second
            if (!sized || !shown.path.length || shown.path !== targetPath || !shown.geometry || shown.status !== Image.Ready) return
            const wanted = Logic.decodeGeometry(WallpaperService.sizeOf(shown.path), textureWidth, textureHeight)
            if (Logic.needsRedecode(shown.geometry, wanted)) apply(shown.path, true)
        }
        // Once per turn for the width and the height of one change, and per
        // screen: a timer of each window's own.
        Timer { id: refitSoon; interval: 0; onTriggered: window.refit() }
        onTextureWidthChanged: refitSoon.restart()
        onTextureHeightChanged: refitSoon.restart()
        Connections {
            target: WallpaperService
            function onSizesChanged() { refitSoon.restart() }
        }

        Component.onCompleted: if (sized) load(first, targetPath)

        // After a cross-fade the hidden image is let go: an Image keeps its decoded texture
        // as long as it has a source (33 MB per image and per 4K screen). `apply()`
        // compares paths, so the next change loads it again, asynchronously, and the fade
        // still starts on Ready. Only once the fade has ended and the opacity really is 0:
        // a fade reversed half-way restarts the Behavior without reporting a stop.
        function release(image) {
            if (image.opacity === 0 && image.path.length) {
                image.source = ""
                image.path = ""
                image.geometry = null
            }
        }

        // The two images, in one item.
        Item {
            id: images
            anchors.fill: parent

            // No picture to show at all: a calm gradient in the look's own colours rather
            // than the bare background (a fresh install has an empty wallpaper folder).
            // Drawn once; the surface does not redraw for it.
            Rectangle {
                id: drawn
                anchors.fill: parent
                visible: window.drawnShown
                gradient: Gradient {
                    GradientStop { position: 0; color: Colors.wallpaperDrawnTop }
                    GradientStop { position: 0.55; color: Colors.wallpaperDrawnMiddle }
                    GradientStop { position: 1; color: Colors.background }
                }
            }

            Image {
                id: first
                // The picture it holds and how it was decoded (`load`).
                property string path: ""
                property var geometry: null
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: geometry ? geometry.width : window.textureWidth
                sourceSize.height: geometry ? geometry.height : window.textureHeight
                sourceClipRect: geometry && geometry.clip
                    ? Qt.rect(geometry.clip.x, geometry.clip.y, geometry.clip.width, geometry.clip.height) : Qt.rect(0, 0, 0, 0)
                asynchronous: true
                // Shared: two screens of the same size showing the same picture
                // decode it once. A released image leaves Qt's cache soon after.
                cache: true
                // A change of picture is more than a fade: the one that
                // comes settles in from a little larger, the one that goes
                // drifts out to it (Effects.wallpaperZoom). Only with the
                // fade and only in full motion; a textured quad either way.
                scale: window.showFirst ? 1 : Effects.wallpaperZoom
                Behavior on scale {
                    enabled: window.fades && Animations.motionEnabled
                    NumberAnimation { duration: Animations.wallpaperSettle; easing.type: Animations.easing }
                }
                opacity: window.showFirst ? 1 : 0
                Behavior on opacity {
                    enabled: window.fades
                    NumberAnimation {
                        id: firstFade
                        duration: Animations.enabled ? Animations.wallpaperFade : 0
                        easing.type: Animations.easing
                        onRunningChanged: if (!running) window.release(first)
                    }
                }
                onStatusChanged: if (status === Image.Ready) { if (!window.showFirst) window.show(first); refitSoon.restart() }
            }

            Image {
                id: second
                property string path: ""
                property var geometry: null
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: geometry ? geometry.width : window.textureWidth
                sourceSize.height: geometry ? geometry.height : window.textureHeight
                sourceClipRect: geometry && geometry.clip
                    ? Qt.rect(geometry.clip.x, geometry.clip.y, geometry.clip.width, geometry.clip.height) : Qt.rect(0, 0, 0, 0)
                asynchronous: true
                cache: true
                // A change of picture is more than a fade: the one that
                // comes settles in from a little larger, the one that goes
                // drifts out to it (Effects.wallpaperZoom). Only with the
                // fade and only in full motion; a textured quad either way.
                scale: !window.showFirst ? 1 : Effects.wallpaperZoom
                Behavior on scale {
                    enabled: window.fades && Animations.motionEnabled
                    NumberAnimation { duration: Animations.wallpaperSettle; easing.type: Animations.easing }
                }
                opacity: window.showFirst ? 0 : 1
                Behavior on opacity {
                    enabled: window.fades
                    NumberAnimation {
                        id: secondFade
                        duration: Animations.enabled ? Animations.wallpaperFade : 0
                        easing.type: Animations.easing
                        onRunningChanged: if (!running) window.release(second)
                    }
                }
                onStatusChanged: if (status === Image.Ready) { if (window.showFirst) window.show(second); refitSoon.restart() }
            }
        }
    }
}
