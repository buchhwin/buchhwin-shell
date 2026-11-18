import Quickshell
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/wallpaper/WallpaperLogic.js" as Logic

ColumnLayout {
    id: root
    spacing: Metrics.pageGap
    // "" = all monitors, otherwise a screen name.
    property string target: ""
    readonly property string targetPath: target.length ? WallpaperService.currentFor(target) : WallpaperService.current
    // Every image, always: this is the grid the choices are made in, so it
      // must show what is not chosen too.
    readonly property var shownImages: WallpaperService.images

    GridLayout {
        Layout.fillWidth: true
        // One column, as every page (round 20): sections of different heights,
        // folding open and shut, side by side in a grid left gaps and jumps.
        // Side by side only what pairs (Audio's output and input).
        columns: 1
        columnSpacing: Metrics.pageGap
        rowSpacing: Metrics.pageGap

        SettingsSection {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            title: "Current wallpaper"

            SegmentedControl {
                Layout.fillWidth: true
                visible: Quickshell.screens.length > 1
                current: root.target
                // "1 · eDP-1", as Settings > Displays names them.
                options: Logic.screenChoices(Quickshell.screens.map(screen => screen.name), name => DisplayService.displayNumber(name))
                onSelected: value => root.target = value
            }

            // Masked, not clipped: `clip` cuts the bounding box and leaves the
            // radius alone, so the picture had square corners inside a rounded
            // frame. `RoundedImage` is in the repo for exactly this.
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: width * 9 / 16
                radius: Metrics.radiusCard
                color: Colors.surface2
                RoundedImage {
                    anchors.fill: parent
                    radius: parent.radius
                    // Encoded: a "#", "?" or "%XX" in the name stays part of it.
                    source: Logic.folderUrl(root.targetPath)
                    sourceWidth: 640
                }
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    implicitHeight: caption.implicitHeight + Metrics.spaceMd * 2
                    color: Colors.scrimStrong
                    ShellText {
                        id: caption
                        anchors.fill: parent
                        anchors.margins: Metrics.spaceMd
                        // The picture's name as the picker writes it.
                        text: Logic.displayName(root.targetPath)
                            + (root.target.length && !WallpaperService.hasOwn(root.target) ? " · same as all displays" : "")
                        color: Colors.scrimText
                    }
                }
            }
            // A Flow, not a RowLayout: with a wide interface font the four
            // buttons are wider than the card, and a row would push the last
            // ones out of it instead of wrapping.
            Flow {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                ShellButton { icon: Icons.previous; text: "Previous"; compact: true; onClicked: WallpaperService.next(-1) }
                ShellButton { icon: Icons.next; text: "Next"; compact: true; onClicked: WallpaperService.next(1) }
                ShellButton {
                    visible: root.target.length > 0 && WallpaperService.hasOwn(root.target)
                    icon: Icons.reset; text: "Same as all"; compact: true
                    onClicked: WallpaperService.resetScreen(root.target)
                }
                ShellButton {
                    icon: Icons.folder; text: "Open folder"; compact: true
                    onClicked: { Quickshell.execDetached(["xdg-open", WallpaperService.folder]); PanelService.close("settings") }
                }
            }
        }

        SettingsSection {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            title: "Slideshow"
            hint: "Changes the wallpaper automatically."

            lazyBody: ColumnLayout {
                SettingRow {
                    Layout.fillWidth: true
                    labelFills: true
                    label: "Slideshow"
                    ShellToggle { checked: WallpaperService.slideshow; onToggled: value => SettingsService.set("wallpaper.slideshow", value) }
                }
                SettingRow {
                    label: "Interval"
                    SegmentedControl {
                        Layout.fillWidth: true
                        current: String(WallpaperService.intervalMinutes)
                        options: [{ value: "5", label: "5 min" }, { value: "15", label: "15 min" }, { value: "30", label: "30 min" }, { value: "60", label: "60 min" }]
                        onSelected: value => SettingsService.set("wallpaper.intervalMinutes", parseInt(value))
                    }
                }
                SettingRow {
                    label: "Order"
                    SegmentedControl {
                        Layout.fillWidth: true
                        current: WallpaperService.order
                        options: [{ value: "sequential", label: "In order" }, { value: "random", label: "Random" }]
                        onSelected: value => SettingsService.set("wallpaper.order", value)
                    }
                }
                SettingRow {
                    label: "Uses"
                    SegmentedControl {
                        Layout.fillWidth: true
                        current: WallpaperService.slideshowSource
                        options: [{ value: "all", label: "All images" },
                                  { value: "favourites", label: "Favorites" },
                                  { value: "chosen", label: "Chosen" }]
                            // Only offered where there is a folder to stay inside.
                            .concat(WallpaperService.groups.length ? [{ value: "folder", label: "One folder" }] : [])
                        onSelected: value => SettingsService.set("wallpaper.slideshowSource", value)
                    }
                }
                SettingRow {
                    visible: WallpaperService.slideshowSource === "folder"
                    label: "Folder"
                    hint: "The subfolders of the wallpaper folder. Make a folder, put wallpapers in it, and the rotation can stay inside it."
                    ShellSelect {
                        Layout.fillWidth: true
                        options: WallpaperService.groups.map(name => ({ value: name, label: name }))
                        current: WallpaperService.slideshowFolder
                        placeholder: "Pick a folder"
                        onSelected: value => SettingsService.set("wallpaper.slideshowFolder", value)
                    }
                }
                ShellText {
                    Layout.fillWidth: true
                    visible: WallpaperService.slideshowSource === "folder"
                    text: WallpaperService.poolIsFallback
                        ? "That folder has no images, so the slideshow uses every one."
                        : WallpaperService.pool.length + " images in " + (WallpaperService.slideshowFolder.length
                            ? WallpaperService.slideshowFolder : "the wallpaper folder itself")
                    role: "small"; muted: true; wrapMode: Text.Wrap
                }
                // The fallback has always been there; it used to be silent, which
                // is why a rotation narrowed to nothing looked broken rather than
                // empty.
                ShellText {
                    Layout.fillWidth: true
                    visible: WallpaperService.slideshowSource === "chosen"
                    text: WallpaperService.poolIsFallback
                        ? "Nothing chosen yet, so the slideshow uses every image. Tick images below."
                        : WallpaperService.slideshowCount + " of " + WallpaperService.images.length + " images in the slideshow"
                    role: "small"; muted: true; wrapMode: Text.Wrap
                }
                ShellText {
                    Layout.fillWidth: true
                    visible: WallpaperService.slideshowSource === "favourites" && WallpaperService.poolIsFallback
                    text: "No favorites yet, so the slideshow uses every image."
                    role: "small"; muted: true; wrapMode: Text.Wrap
                }
                ShellText {
                    Layout.fillWidth: true
                    text: "Folder: " + WallpaperService.folder + " · " + WallpaperService.images.length + " images"
                        + (WallpaperService.folderIsDefault ? " (default)" : "")
                    // Wrap between words and elide in the middle of the path, so a
                    // long folder name never breaks mid-word.
                    role: "small"; muted: true; wrapMode: Text.Wrap
                    elide: Text.ElideMiddle; maximumLineCount: 2
                }
                // Subfolders of the chosen folder become the picker's chips; the
                // last few folders stay one click away.
                Flow {
                    Layout.fillWidth: true
                    spacing: Metrics.spaceSm
                    ShellButton {
                        icon: Icons.modify; text: "Choose folder …"; compact: true
                        onClicked: { PanelService.close("settings"); WallpaperService.chooseFolder() }
                    }
                    ShellButton {
                        visible: !WallpaperService.folderIsDefault
                        icon: Icons.reset; text: "Default folder"; compact: true
                        onClicked: WallpaperService.useDefaultFolder()
                    }
                }
                // Chips rather than a select: a select steps through its options
                // on the arrow keys, and stepping here switched the folder.
                Flow {
                    Layout.fillWidth: true
                    visible: WallpaperService.recentFolders.length > 0
                    spacing: Metrics.spaceSm
                    Repeater {
                        model: WallpaperService.recentFolders
                        ChipButton {
                            focusOnTab: true
                            required property string modelData
                            title: modelData
                            onClicked: WallpaperService.setFolder(SettingsService.expandHome(modelData))
                        }
                    }
                }
            }
        }
        // A wallpaper for each theme (WallpaperService.themePair): it follows
        // Colors.dark, so Automatic swaps the picture with the panels.
        SettingsSection {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            title: "Light and dark"

            SettingRow {
                Layout.fillWidth: true
                labelFills: true
                label: "A wallpaper for each theme"
                hint: "While this is on, the wallpaper you pick is kept for the theme you are in."
                    + (WallpaperService.slideshow ? " Not while the slideshow runs." : "")
                ShellToggle {
                    checked: WallpaperService.themePair
                    onToggled: value => SettingsService.set("wallpaper.themePair", value)
                }
            }
            SettingRow {
                visible: WallpaperService.themePair
                Layout.fillWidth: true
                label: "Light theme"
                hint: WallpaperService.lightPath.length ? Logic.displayName(WallpaperService.lightPath) : "The shared wallpaper until one is picked"
                RowLayout {
                    spacing: Metrics.spaceSm
                    ShellButton {
                        compact: true
                        text: "Use current"
                        enabledState: WallpaperService.current.length > 0
                        onClicked: WallpaperService.setThemeWallpaper(false, WallpaperService.current)
                    }
                    ShellButton {
                        compact: true
                        variant: "ghost"
                        icon: Icons.reset
                        toolTip: "Back to the shared wallpaper"
                        visible: WallpaperService.lightPath.length > 0
                        onClicked: WallpaperService.setThemeWallpaper(false, "")
                    }
                }
            }
            SettingRow {
                visible: WallpaperService.themePair
                Layout.fillWidth: true
                label: "Dark theme"
                hint: WallpaperService.darkPath.length ? Logic.displayName(WallpaperService.darkPath) : "The shared wallpaper until one is picked"
                RowLayout {
                    spacing: Metrics.spaceSm
                    ShellButton {
                        compact: true
                        text: "Use current"
                        enabledState: WallpaperService.current.length > 0
                        onClicked: WallpaperService.setThemeWallpaper(true, WallpaperService.current)
                    }
                    ShellButton {
                        compact: true
                        variant: "ghost"
                        icon: Icons.reset
                        toolTip: "Back to the shared wallpaper"
                        visible: WallpaperService.darkPath.length > 0
                        onClicked: WallpaperService.setThemeWallpaper(true, "")
                    }
                }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Images"
        // Which display a click sets is state, and stays in sight; how the
        // marks work is the hint's.
        description: root.target.length ? "Selection applies to " + root.target : ""
        hint: "All images in the folder. The star marks a favorite; Ctrl+F stars the selected one."
            + (WallpaperService.slideshowSource === "chosen" ? " The tick picks an image for the slideshow." : "")

        RowLayout {
            ShellButton { icon: Icons.add; text: "Add images …"; compact: true; onClicked: { PanelService.close("settings"); WallpaperService.importImages() } }
        }

        // The picker has had a keyboard since it was built - arrows to move,
        // Enter to set, Ctrl+F to star - and this grid, which shows the same
        // images, had none: the star here could only be reached by resting a
        // pointer on a tile. Same gesture, same keys, so it stays one thing
        // to learn.
        //
        // The whole grid is **one** tab stop and the arrows move inside it,
        // which is this project's rule for a group of like controls. A stop
        // per tile would be as many stops as there are wallpapers on the way
        // to the next section. The handlers sit here and not on the page,
        // because the settings search field owns Up and Down for walking the
        // page list.
        GridLayout {
            id: grid
            Layout.fillWidth: true
            columns: Math.max(2, Math.floor(width / Metrics.wallpaperGridCell))
            columnSpacing: Metrics.spaceSm
            rowSpacing: Metrics.spaceSm

            activeFocusOnTab: root.shownImages.length > 0
            property int current: 0
            readonly property string currentPath: current >= 0 && current < root.shownImages.length
                ? root.shownImages[current] : ""

            function step(delta) {
                grid.current = Logic.moveIndex(grid.current, delta, root.shownImages.length, grid.columns)
            }

            // Settings scrolls the focused item into view, and the grid is one
            // item: taller than the view with a folder of pictures, Tab showed
            // its end while the ring sat on a tile near its top, and the
            // arrows, which only move `current`, never scrolled at all. The
            // current tile is brought into view instead, in the page's own
            // Flickable, with the panel's air around it.
            function revealCurrent() {
                const tile = thumbs.itemAt(grid.current)
                let flick = grid.parent
                while (flick && (flick.contentY === undefined || flick.contentItem === undefined)) flick = flick.parent
                if (!tile || !flick || flick.height <= 0) return
                const top = tile.mapToItem(flick.contentItem, 0, 0).y - Metrics.spaceLg
                const bottom = top + tile.height + Metrics.spaceLg * 2
                const maxY = Math.max(0, flick.contentHeight - flick.height)
                if (top < flick.contentY) flick.contentY = Math.max(0, top)
                else if (bottom > flick.contentY + flick.height) flick.contentY = Math.min(maxY, bottom - flick.height)
            }
            onCurrentChanged: if (activeFocus) revealCurrent()

            // Only the tiles near the page's view carry their picture (round
            // 22): each is a decoded thumbnail, a layer and a mask effect of
            // its own, and a folder of several hundred kept as many textures
            // and draw calls for as long as the page was kept - the page's
            // Flickable culls nothing. Near is a screen above and below the
            // view, in whole rows, so a scroll changes it only row by row.
            // Without a scrolling page around it (a test), every tile is near.
            property Item flick: null
            property real viewTop: 0
            property real viewBottom: -1
            readonly property real rowStep: tileHeight + rowSpacing
            function findFlick() {
                let item = grid.parent
                while (item && (item.contentY === undefined || item.contentItem === undefined)) item = item.parent
                flick = item
                updateView()
            }
            function updateView() {
                if (!flick) { viewTop = 0; viewBottom = Number.MAX_VALUE; return }
                if (flick.height <= 0 || rowStep <= 0) return
                const top = flick.contentY - grid.mapToItem(flick.contentItem, 0, 0).y
                viewTop = Math.floor((top - flick.height) / rowStep) * rowStep
                viewBottom = Math.ceil((top + flick.height * 2) / rowStep) * rowStep
            }
            // Once the page stands in its Flickable; a timer of its own goes
            // with the grid, where a callLater outlived a page let go at once.
            Timer { interval: 0; running: true; onTriggered: grid.findFlick() }
            onRowStepChanged: updateView()
            Connections {
                target: grid.flick
                function onContentYChanged() { grid.updateView() }
                function onContentHeightChanged() { grid.updateView() }
                function onHeightChanged() { grid.updateView() }
            }

            // Arriving from Tab lands on the image the chosen display already
            // shows, not on the first of several hundred - and shows it once
            // the panel has scrolled to the grid as a whole.
            onActiveFocusChanged: if (activeFocus) {
                const at = root.shownImages.indexOf(root.targetPath)
                if (at >= 0) grid.current = at
                Qt.callLater(grid.revealCurrent)
            }

            Keys.onLeftPressed: grid.step(-1)
            Keys.onRightPressed: grid.step(1)
            Keys.onUpPressed: grid.step(-grid.columns)
            Keys.onDownPressed: grid.step(grid.columns)
            Keys.onReturnPressed: if (grid.currentPath) WallpaperService.setWallpaper(grid.currentPath, root.target)
            Keys.onSpacePressed: if (grid.currentPath) WallpaperService.setWallpaper(grid.currentPath, root.target)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
                    if (grid.currentPath) WallpaperService.toggleFavourite(grid.currentPath)
                    event.accepted = true
                }
            }

            // Every tile is the same size, so they share one mask for their
            // rounded corners instead of each carrying its own layer for it:
            // RoundedImage's own mask was a second layer per tile, one more
            // texture for every picture in the folder for as long as the page
            // is kept. The chosen tile is inset by its ring and has a smaller
            // radius, so it has a mask of its own size. Neither is drawn:
            // they are only read.
            readonly property real activeInset: Metrics.focusBorderWidth + 1
            readonly property real tileWidth: (width - columnSpacing * (columns - 1)) / columns
            readonly property real tileHeight: (width / columns) * 10 / 16
            Rectangle {
                id: tileMask
                visible: false
                width: grid.tileWidth
                height: grid.tileHeight
                radius: Math.min(Metrics.radiusInner, Math.min(width, height) / 2)
                layer.enabled: true
                layer.smooth: true
            }
            Rectangle {
                id: activeMask
                visible: false
                width: grid.tileWidth - grid.activeInset * 2
                height: grid.tileHeight - grid.activeInset * 2
                // Concentric with the frame: a picture inset by the ring
                // needs a radius smaller by the same amount, or the two
                // curves cross.
                radius: Math.min(Metrics.radiusInner - grid.activeInset, Math.min(width, height) / 2)
                layer.enabled: true
                layer.smooth: true
            }

            Repeater {
                id: thumbs
                // Keyed by path: a rescan of the folder keeps the tiles of the
                // pictures still there (pitfall 75).
                model: ScriptModel { values: root.shownImages }
                Rectangle {
                    id: thumb
                    required property string modelData
                    required property int index
                    readonly property bool near: y + height >= grid.viewTop && y <= grid.viewBottom
                    readonly property bool active: modelData === root.targetPath
                    readonly property bool focused: grid.activeFocus && grid.current === index
                    Layout.fillWidth: true
                    implicitHeight: (grid.width / grid.columns) * 10 / 16
                    radius: Metrics.radiusInner
                    color: Colors.surface2
                    // RoundedImage's picture with the grid's shared mask: the
                    // layer crops it to the tile, the mask rounds it. Only
                    // while the tile is near the view (above).
                    Loader {
                        anchors.fill: parent
                        anchors.margins: thumb.active ? grid.activeInset : 0
                        active: thumb.near
                        sourceComponent: Item {
                            Image {
                                id: picture
                                anchors.fill: parent
                                visible: false
                                asynchronous: true
                                fillMode: Image.PreserveAspectCrop
                                // The picker's cached thumbnail, the same file.
                                source: WallpaperService.thumbFor(thumb.modelData) || Logic.folderUrl(thumb.modelData)
                                sourceSize.width: 320
                                layer.enabled: true
                            }
                            MultiEffect {
                                anchors.fill: picture
                                source: picture
                                maskEnabled: true
                                maskSource: thumb.active ? activeMask : tileMask
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1.0
                            }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: "transparent"
                        border.width: thumb.active ? Metrics.focusBorderWidth + 1
                            : thumbMouse.containsMouse ? Metrics.borderWidth : 0
                        border.color: thumb.active ? Colors.accentLine : Colors.borderStrong
                    }
                    Rectangle {
                        visible: thumb.active
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: Metrics.spaceSm
                        width: Metrics.thumbBadge
                        height: width
                        radius: width / 2
                        // The accent fill a switch wears, with its ink.
                        color: Colors.accentFill
                        ShellIcon { anchors.centerIn: parent; glyph: Icons.check; size: Metrics.iconXs; color: Colors.accentFillText }
                    }
                    // The same ring the Displays page puts on a monitor tile:
                    // a grey border is not a focus indicator, and the keyboard
                    // needs to be as visible here as it is everywhere else.
                    FocusRing { active: thumb.focused; controlRadius: thumb.radius }

                    MouseArea {
                        id: thumbMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: WallpaperService.setWallpaper(thumb.modelData, root.target)
                    }
                    Rectangle {
                        readonly property bool favourite: WallpaperService.isFavourite(thumb.modelData)
                        // Shown for the keyboard too, or Ctrl+F would be a key
                        // with nothing on screen to say what it did.
                        visible: favourite || thumb.focused || thumbMouse.containsMouse || starMouse.containsMouse
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.margins: Metrics.spaceSm
                        width: Metrics.thumbBadge
                        height: width
                        radius: width / 2
                        color: Colors.pill
                        ShellIcon { anchors.centerIn: parent; glyph: parent.favourite ? "󰓎" : "󰓒"; size: Metrics.iconXs; color: parent.favourite ? Colors.warning : Colors.text }
                        MouseArea {
                            id: starMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WallpaperService.toggleFavourite(thumb.modelData)
                        }
                    }
                    // The slideshow tick, only while the slideshow is taking a
                    // chosen list: a control for a question nobody is asking
                    // is a control in the way.
                    Rectangle {
                        readonly property bool picked: WallpaperService.isInSlideshow(thumb.modelData)
                        visible: WallpaperService.slideshowSource === "chosen"
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.margins: Metrics.spaceSm
                        width: Metrics.thumbBadge
                        height: width
                        radius: Metrics.radiusInner
                        color: picked ? Colors.accentFill : Colors.pill
                        ShellIcon {
                            anchors.centerIn: parent
                            glyph: Icons.check
                            size: Metrics.iconXs
                            color: parent.picked ? Colors.accentFillText : Colors.mutedText
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WallpaperService.toggleSlideshow(thumb.modelData)
                        }
                    }
                }
            }
        }
    }
}
