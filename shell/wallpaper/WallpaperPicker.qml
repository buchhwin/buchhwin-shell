import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/wallpaper/WallpaperLogic.js" as Logic

// Super+Shift+W: switch the wallpaper quickly, without opening Settings - a
// search at the left, the folder shown as a quiet word at the right, and the
// pictures. Nothing else: no file names, no count, no line of keys, no mark
// on the one in use. It sets the wallpaper of every display; one display's
// own, the wallpaper folder itself and the slideshow are Settings >
// Wallpaper's.
//
// One line of pictures, the chosen one in the middle and larger; the wheel
// and Left/Right walk it. Out of the notch where the panels come out of it
// (NotchService.centrePlacement), in the middle of the screen otherwise,
// behind a scrim near enough to nothing, so the wallpaper being chosen stays
// visible around it.
//
// It does **not** preview on the wall: a click or Enter sets. A live preview
// was tried and taken out again - the desktop changing under every arrow key
// is one more thing happening than was asked for - and the user, asked again
// with the strip (25.11.), decided against it once more.
//
// Favourites come first, then the rest of the folder. Left and Right move,
// Enter sets, Ctrl+F marks a favourite, Up and Down (with Ctrl or without)
// walk the folders. It opens on the folder (subfolder or favourites) chosen
// last.
ShellPanel {
    id: root
    keyForward: search
    panelId: "wallpaperPicker"
    placement: NotchService.centrePlacement(screen ? screen.name : "")
    cardWidth: Metrics.wallpaperStripWidth
    // As tall as what it holds.
    cardHeight: keys.implicitHeight + Metrics.panelPadding * 2
    // Near enough to nothing: the wallpaper behind this panel is the thing
    // being chosen, so dimming it would defeat the point. What is left is
    // enough to lift the card off a bright image.
    scrimColor: Colors.scrimFaint
    // A click beside the card closes it, like every other panel. The faint
    // scrim makes this panel *look* less modal than it is - the surface covers
    // the whole screen either way, so a click on the wallpaper never reached
    // it, it was only being swallowed. The reason this was once off no longer
    // exists: it guarded a live preview that a stray click would have thrown
    // away, and the preview was removed.

    property int currentIndex: 0
    readonly property var items: Logic.pickerItems(WallpaperService.images, WallpaperService.favourites,
                                                   query, filter, WallpaperService.folder)
    property string query: ""
    // Which chip is chosen: "" for everything, Logic.FAVOURITES for the
    // starred ones, otherwise a subfolder's name. The picker opens on the chip
    // clicked last (WallpaperService.pickerFilter, kept in wallpapers.json and
    // the same in every profile): a folder of wallpapers is a place one goes
    // back to, and opening on everything each time meant clicking the same
    // chip again after every open.
    property string filter: ""
    // The remembered chip while this open could not show it yet: at a start
    // the folder and its subfolders are read in steps after the first open.
    // Empty once it is shown, a chip is clicked or the picker closes.
    property string awaitedFilter: ""
    readonly property var filters: Logic.pickerFilters(WallpaperService.images, WallpaperService.favourites,
                                                       WallpaperService.folder)
    // A folder can empty out, be renamed or stop being a folder while the
    // picker is open, and the wallpaper folder itself can change in Settings.
    // A chip that is no longer offered would leave the strip empty with nothing
    // highlighted to click back out of - so the filter falls back to
    // everything rather than to a place that is not there. The remembered
    // chip stays as it is: a folder that comes back (a drive plugged in
    // again) is where the next open goes.
    onFiltersChanged: {
        const next = Logic.filterAfterChange(filter, filters, awaitedFilter)
        if (awaitedFilter.length && next === awaitedFilter) awaitedFilter = ""
        if (next !== filter) {
            selectedPath = ""
            filter = next
            select(0)
        }
    }

    function apply(item) {
        afterGlide.stop()
        gliding = null
        if (!item) return
        WallpaperService.setWallpaper(item.path, "")
    }
    // A picture beside the middle one, clicked in the strip: it glides to the
    // middle first and is set once it is there. Set in the same frame, the
    // new wallpaper's decode, its upload and its cross-fade on every screen
    // (three 4K layers and the blur over them) landed in the middle of the
    // glide and took its frames - the click felt laggy (25.11.).
    property var gliding: null
    function applyAfterGlide(item) {
        gliding = item
        afterGlide.restart()
    }
    Timer {
        id: afterGlide
        // As long as the glide (the strip's `glide`); the
        // decode that follows is asynchronous and lands after it.
        interval: Animations.move(Animations.popupOpen)
        onTriggered: root.apply(root.gliding)
    }

    // The strip owns the index and `currentIndex` follows it. Binding the two
    // to each other instead made them fight: the view kept its old index
    // across a close, pushed it back after the reset, and the picker reopened
    // on whatever had been chosen last. The strip keeps its current picture
    // in the middle by itself.
    readonly property var view: line
    function select(index) {
        view.currentIndex = Math.max(0, Math.min(index, root.items.length - 1))
    }

    function move(delta) {
        select(root.currentIndex + delta)
    }

    function currentPath() {
        return WallpaperService.currentFor(root.screen ? root.screen.name : "")
    }
    // It opens on the wallpaper in use, where the folder shown has it: the
    // views land on it as their pictures arrive (`seekCurrent`), without the
    // strip running there from its first picture.
    property bool seekCurrent: false
    function landOnCurrent() {
        if (!seekCurrent || !view || !root.items.length) return
        seekCurrent = false
        const path = currentPath()
        const at = root.items.findIndex(item => item && item.path === path)
        view.currentIndex = Math.max(0, at)
        view.place(true)
    }

    // Starring moves the image (favourites first): the selection stays on
    // it, not on its old place (PickerSelection). `reveal` for the key; the
    // pointer's right click leaves the view where it is.
    function toggleFavourite(item, reveal) {
        if (!item) return
        // A star is the user's own step: the remembered chip is no longer
        // awaited (starring in "All" brought Favorites back and jumped there).
        awaitedFilter = ""
        keeper.hold(item.path, reveal)
        WallpaperService.toggleFavourite(item.path)
        Qt.callLater(keeper.settle)
    }
    PickerSelection { id: keeper; view: root.view; items: root.items }

    // A chip, the way a click chooses it.
    function chooseFilter(key) {
        selectedPath = ""
        filter = key
        awaitedFilter = ""
        // Remembered for the next open, "All" included.
        WallpaperService.setPickerFilter(key)
        // The index is a place in the old list; after a filter it means
        // nothing, and leaving it behind would open the strip part-way along
        // for no reason.
        select(0)
    }
    // Ctrl+Up and Ctrl+Down walk the chips, as they walk the launcher's
    // categories.
    function stepFilter(delta) {
        if (filters.length < 2) return
        const keys = filters.map(item => item.key)
        const at = keys.indexOf(filter)
        const next = keys[Math.max(0, Math.min(keys.length - 1, (at < 0 ? 0 : at) + delta))]
        if (next !== filter) chooseFilter(next)
    }
    // The folder's word, clicked: the next chip, round again after the last.
    function nextFilter() {
        if (filters.length < 2) return
        const keys = filters.map(item => item.key)
        chooseFilter(keys[(Math.max(0, keys.indexOf(filter)) + 1) % keys.length])
    }
    readonly property string filterLabel: {
        const found = filters.find(item => item.key === filter)
        return found ? found.label : ""
    }
    onWantedChanged: {
        if (wanted) {
            // The field, not the query: the panel's body lives on between
            // opens, and a field that kept its text over an unfiltered strip
            // filtered for "beachx" on the next key. The query follows it.
            search.text = ""
            const remembered = WallpaperService.pickerFilter
            selectedPath = ""
            filter = Logic.openingFilter(remembered, filters)
            awaitedFilter = filter === remembered ? "" : remembered
            select(0)
            seekCurrent = true
            Qt.callLater(landOnCurrent)
            WallpaperService.refresh()
        } else {
            // Closed while a clicked picture glides: it is set all the same.
            if (gliding) apply(gliding)
            awaitedFilter = ""
            seekCurrent = false
        }
    }
    // The folder is read asynchronously, so the list is usually still empty
    // when the picker opens; the selection has to come back into range once it
    // arrives. A change from a star is the keeper's to settle.
    //
    // The selection is kept by its picture: a new list (the folder read
    // again, a subfolder arriving) resets the view's index to 0, and the
    // index it had was a place in the old list. A filter chosen starts at
    // the first picture (`selectedPath` emptied first).
    property string selectedPath: ""
    onCurrentIndexChanged: selectedPath = items[currentIndex] ? items[currentIndex].path : ""
    onItemsChanged: {
        if (seekCurrent) {
            Qt.callLater(landOnCurrent)
        } else if (!keeper.holding) {
            const path = selectedPath
            Qt.callLater(() => { if (!keeper.holding) root.select(keeper.placeOf(path, root.currentIndex)) })
        }
    }

    // One picture: its frame, the favourite's star and the pointer. `picked`
    // is the selection's, the strip's middle one.
    component WallTile: Rectangle {
        id: tile
        required property var item
        required property int index
        property bool picked: false
        // The view's one mask for its pictures (tileMask): every tile of a
        // view is the same size.
        property Item mask: null
        radius: Metrics.radiusInner
        color: Colors.surface2
        // No clip: the picture is masked to the radius already, and a clip
        // per tile is a draw call per tile for nothing.
        border.width: Metrics.borderWidth
        border.color: Colors.border

        // RoundedImage, not an Image inside a rounded Rectangle: a Rectangle
        // does not clip its children to its radius. The cached thumbnail once
        // it exists: a 6000x3750 PNG took 160-180 ms per tile to decode, its
        // thumbnail 1-2 ms (WallpaperService, "thumbnails").
        RoundedImage {
            anchors.fill: parent
            anchors.margins: parent.border.width
            radius: parent.radius - parent.border.width
            source: WallpaperService.thumbFor(tile.item.path) || Logic.folderUrl(tile.item.path)
            fillMode: Image.PreserveAspectCrop
            sourceWidth: Metrics.wallpaperPickerTile
            sharedMask: tile.mask
        }

        // The whole tile. The selection does not follow the pointer: it would
        // run away under a resting one.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                const away = !tile.picked && Animations.motionEnabled
                root.select(tile.index)
                if (mouse.button === Qt.RightButton) root.toggleFavourite(tile.item, false)
                else if (away) root.applyAfterGlide(tile.item)
                else root.apply(tile.item)
            }
        }

        ShellIcon {
            visible: tile.item.favourite
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: Metrics.spaceXs
            glyph: "󰓎"
            size: Metrics.iconSm
            color: Colors.warning
        }
    }

    // The keys, with no field to type into: the panel hands this the focus,
    // and what the chips and the display choice do not take comes up to it.
    Item {
        id: keys
        anchors.fill: parent
        implicitHeight: content.implicitHeight
        focus: true
        Keys.onLeftPressed: root.move(-1)
        Keys.onRightPressed: root.move(1)
        Keys.onUpPressed: root.stepFilter(-1)
        Keys.onDownPressed: root.stepFilter(1)
        Keys.onReturnPressed: root.apply(root.items[root.currentIndex])
        Keys.onEnterPressed: root.apply(root.items[root.currentIndex])
        Keys.onPressed: event => {
            if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
                root.toggleFavourite(root.items[root.currentIndex], true)
                event.accepted = true
            }
        }
        Keys.onEscapePressed: PanelService.close("wallpaperPicker")

        ColumnLayout {
            id: content
            anchors.fill: parent
            spacing: Metrics.panelGap

            // The search at the left, nothing but its glass and what is
            // typed; at the right the folder shown, as one quiet word - a
            // click (or Up and Down) goes to the next one. A subfolder of the
            // wallpaper folder is a folder here, the favourites another.
            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.spaceMd
                ShellTextField {
                    id: search
                    Layout.fillWidth: true
                    icon: Icons.search
                    accessibleName: "Search wallpapers"
                    color: "transparent"
                    border.color: "transparent"
                    focusOutline: false
                    onTextChanged: { root.query = text; root.select(0) }
                    onAccepted: root.apply(root.items[root.currentIndex])
                    Keys.onLeftPressed: root.move(-1)
                    Keys.onRightPressed: root.move(1)
                    Keys.onUpPressed: root.stepFilter(-1)
                    Keys.onDownPressed: root.stepFilter(1)
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
                            root.toggleFavourite(root.items[root.currentIndex], true)
                            event.accepted = true
                        }
                    }
                }
                ShellText {
                    id: folderWord
                    visible: root.filters.length > 1
                    text: root.filterLabel
                    role: "small"
                    color: folderMouse.containsMouse ? Colors.text : Colors.mutedText
                    Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Folder: " + text
                    MouseArea {
                        id: folderMouse
                        anchors.fill: parent
                        anchors.margins: -Metrics.spaceSm
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.nextFilter()
                    }
                }
            }
            Divider { Layout.fillWidth: true }

            // In the pictures' place while there are none.
            EmptyState {
                Layout.fillWidth: true
                Layout.preferredHeight: Metrics.wallpaperStripTile
                visible: root.items.length === 0
                icon: "󰋩"
                title: WallpaperService.images.length === 0 ? "No images in " + WallpaperService.folder : "Nothing in this folder"
            }

            // One line; the current picture is held in the middle and drawn
            // larger, its neighbours smaller and fainter the further out they
            // are. A mouse wheel walks it a picture a notch; a touchpad flicks
            // it and it comes to rest on one.
            ListView {
                id: line
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                visible: root.items.length > 0
                readonly property real tileWidth: Metrics.wallpaperStripTile
                readonly property real tileHeight: Math.round(tileWidth * 9 / 16)
                implicitHeight: Math.round(tileHeight * Effects.pickerCentreScale) + Metrics.spaceSm * 2
                orientation: ListView.Horizontal
                clip: true
                // Only while the panel is on screen. The panel's body exists from
                // start and hides rather than closes, and every thumbnail is a
                // decoded image plus two layers and a mask effect: a folder of
                // forty wallpapers held 15-30 MB for a picker nobody had open.
                model: root.shown ? root.items : []
                boundsBehavior: Flickable.StopAtBounds
                // The chosen picture is held in the middle only where the row
                // reaches past both sides of it: at the row's start (and end) the
                // row stays put against the strip's edge and the chosen picture
                // is grown where it stands (round 24: the first picture in the
                // middle left half the strip empty). A row that fits the strip
                // starts at the left. `grow` is the room the grown picture takes
                // on each side.
                readonly property real grow: (Effects.pickerCentreScale - 1) * (tileWidth - Metrics.spaceSm) / 2
                // Where the row would start with the chosen one in the middle,
                // held between the row's own start and its end.
                readonly property real rowStart: Math.min(Math.max(-grow, count * tileWidth + grow - width),
                    Math.max(-grow, currentIndex * tileWidth + tileWidth / 2 - width / 2))
                readonly property real focusTarget: currentIndex * tileWidth + tileWidth / 2 - rowStart
                // The grown place glides from picture to picture (the range itself
                // must not: the view would carry the row along with it).
                property real focusX: focusTarget
                Behavior on focusX {
                    enabled: Animations.motionEnabled
                    NumberAnimation { duration: Animations.move(Animations.popupOpen); easing.type: Animations.easing }
                }
                TileMask { id: stripMask; tileWidth: line.tileWidth - Metrics.spaceSm; tileHeight: line.tileHeight }
                // The row is placed by hand: `rowStart` is where it belongs, and
                // it glides there from wherever it is (`glide`). The view's own
                // highlight range did not keep up: strict, it took the index back
                // at either end (the row ran past its last picture and came back,
                // the user 15.12.); ApplyRange let the chosen picture leave the
                // range in a fast swipe - the index ran to the first picture, the
                // row stayed in the middle of the folder (nested 15.12., a
                // touchpad-like swipe over 80 pictures). The margins let the row
                // stand where the grown first or last picture needs room.
                highlightRangeMode: ListView.NoHighlightRange
                highlightFollowsCurrentItem: false
                leftMargin: grow
                rightMargin: grow
                snapMode: ListView.SnapToItem
                NumberAnimation {
                    id: glide
                    target: line
                    property: "contentX"
                    duration: Animations.move(Animations.popupOpen)
                    easing.type: Animations.easing
                }
                // To its place: gliding for a new picture, at once for anything
                // else (the open, a filter, a resize). Never under a hand that
                // drags it.
                property int placedIndex: -1
                function place(instant) {
                    if (moving) return
                    glide.stop()
                    const slide = instant !== true && Animations.motionEnabled
                        && placedIndex >= 0 && placedIndex !== currentIndex
                    placedIndex = currentIndex
                    if (!slide) { contentX = rowStart; return }
                    // From at most two pictures before its place: a fast swipe
                    // ran past dozens whose thumbnails were not decoded yet, and
                    // the strip went empty on the way (nested 15.12.).
                    const reach = tileWidth * 2
                    glide.from = Math.max(rowStart - reach, Math.min(rowStart + reach, contentX))
                    glide.to = rowStart
                    glide.start()
                }
                onRowStartChanged: place()
                Component.onCompleted: place(true)
                onMovementStarted: glide.stop()
                // A row dragged by hand takes the picture it comes to rest on.
                onMovementEnded: {
                    const at = indexAt(contentX + focusTarget, height / 2)
                    if (at >= 0 && at !== currentIndex) root.select(at)
                    else place()
                }
                onCurrentIndexChanged: root.currentIndex = currentIndex
                onCountChanged: if (count > 0) Qt.callLater(root.landOnCurrent)
                // A notch of the wheel is a picture; what is left of a notch
                // (a wheel with finer steps, a touchpad's stream) is kept for the
                // next. A MouseArea under the tiles, as ScrollFeel is under a
                // list's rows: a WheelHandler here was never asked (24.11.).
                property real wheelRest: 0
                MouseArea {
                    parent: line.contentItem
                    x: line.contentX
                    width: line.width
                    height: line.height
                    z: -1
                    acceptedButtons: Qt.NoButton
                    onWheel: event => {
                        line.wheelRest += event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
                        const steps = Math.trunc(line.wheelRest / 120)
                        if (steps !== 0) {
                            line.wheelRest -= steps * 120
                            // A picture a notch, however many notches one event
                            // carries.
                            root.select(root.currentIndex - steps)
                        }
                        event.accepted = true
                    }
                }
                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    width: line.tileWidth
                    height: line.height
                    // How far from the chosen place (the strip's middle, or where
                    // the chosen picture stands while all fit), and 1 there, 0 a
                    // tile's width away and beyond.
                    readonly property real offset: x + width / 2 - line.contentX - line.focusX
                    readonly property real near: Math.max(0, 1 - Math.abs(offset) / width)
                    z: near
                    // The middle picture grows by a share of its width on each
                    // side; the others make way by as much, so it never covers
                    // its neighbours and every gap stays the strip's own.
                    transform: [
                        Entrance { item: cell; index: cell.index; since: root.openedAt; limit: 9 },
                        Translate { x: Math.sign(cell.offset) * (Effects.pickerCentreScale - 1) * (line.tileWidth - Metrics.spaceSm) / 2 * (1 - cell.near) }
                    ]
                    WallTile {
                        anchors.centerIn: parent
                        width: line.tileWidth - Metrics.spaceSm
                        height: line.tileHeight
                        mask: stripMask
                        item: cell.modelData
                        index: cell.index
                        picked: cell.index === root.currentIndex
                        scale: 1 + (Effects.pickerCentreScale - 1) * cell.near
                        opacity: Effects.pickerFarOpacity + (1 - Effects.pickerFarOpacity) * cell.near
                    }
                }
            }
        }
    }

    // The rounded mask of a view's pictures, drawn once for all of them
    // (RoundedImage.sharedMask): a mask layer per tile made a cold open's
    // first frame draw every tile twice offscreen at once (round 24).
    component TileMask: Rectangle {
        required property real tileWidth
        required property real tileHeight
        width: tileWidth - Metrics.borderWidth * 2
        height: tileHeight - Metrics.borderWidth * 2
        radius: Math.min(Metrics.radiusInner - Metrics.borderWidth, width / 2, height / 2)
        visible: false
        layer.enabled: true
        layer.smooth: true
    }
}
