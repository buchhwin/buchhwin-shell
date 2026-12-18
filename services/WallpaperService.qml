pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import QtQml
import Qt.labs.folderlistmodel
import qs.theme
import "wallpaper/WallpaperLogic.js" as Logic

// Wallpaper selection and slideshow, which goes through every image in order. The folder is
// watched by FolderListModel, so no polling. Per-monitor choices, favourites and the
// picker's last chip live in ~/.config/buchhwin-shell/wallpapers.json.
Singleton {
    id: root
    readonly property string configuredFolder: SettingsService.value("wallpaper.folder")
    // Unknown until user-dirs.dirs has been read (or found missing): guessing ~/Pictures
    // first would scan the wrong folder and flash its first image on a localized system.
    readonly property string folder: configuredFolder.length ? SettingsService.expandHome(configuredFolder)
        : userDirsRead ? Logic.defaultFolder(picturesDir, Paths.home) : ""
    property bool userDirsRead: false
    readonly property bool folderIsDefault: !configuredFolder.length
    readonly property var recentFolders: Logic.recentFolders(SettingsService.value("wallpaper.recentFolders"))
        .filter(path => SettingsService.expandHome(path) !== folder)
    property string picturesDir: ""
    readonly property string configuredPath: SettingsService.expandHome(SettingsService.value("wallpaper.path"))
    readonly property bool slideshow: SettingsService.value("wallpaper.slideshow")
    readonly property int intervalMinutes: Math.max(1, SettingsService.value("wallpaper.intervalMinutes"))
    property var state: Logic.emptyState()
    property bool stateLoaded: false
    property var images: []
    readonly property var favourites: state.favourites
    // The picker's last chip ("" everything, Logic.FAVOURITES or a subfolder's name).
    readonly property string pickerFilter: state.pickerFilter || ""
    property string slideshowPath: ""
    readonly property string current: Logic.currentPath(slideshow ? slideshowPath : "", configuredPath, images,
                                                        checkedPath, missingPath)

    // The configured image when it is not there (a settings file from another machine, a
    // moved file): then the folder's first image is the wallpaper, or none. An image the
    // folder lists is there; any other is asked once with `test -f` when the path or the
    // folder's list changes. Until it answers the desktop shows nothing (Logic.currentPath).
    property string missingPath: ""
    property string checkedPath: ""
    readonly property bool configuredMissing: configuredPath.length > 0 && missingPath === configuredPath
    // Known to have no picture to show: folder and wallpapers.json read, nothing (existing)
    // configured, nothing in the folder. The desktop then draws its own - never before that
    // is known, so it does not precede a picture on its way.
    readonly property bool nothingToShow: imagesReady && stateLoaded && !current.length
        && (!configuredPath.length || configuredMissing)
    onConfiguredPathChanged: checkConfigured()
    // The folder's list is debounced: it changes in bursts while files move.
    Timer { id: existsDelay; interval: 1000; onTriggered: root.checkConfigured() }

    function checkConfigured() {
        if (!configuredPath.length || images.indexOf(configuredPath) >= 0) {
            missingPath = ""
            checkedPath = configuredPath
            return
        }
        if (existsProc.running) { existsProc.again = true; return }
        existsProc.path = configuredPath
        existsProc.command = ["test", "-f", configuredPath]
        existsProc.running = true
    }

    Process {
        id: existsProc
        stderr: ErrorLog { label: "WallpaperService.existsProc" }
        property string path: ""
        property bool again: false
        // 1 is test's "no"; anything else (it could not run) keeps the path.
        onExited: code => {
            if (path === root.configuredPath) {
                root.missingPath = code === 1 ? path : ""
                root.checkedPath = path
            }
            if (again) {
                again = false
                Qt.callLater(root.checkConfigured)
            }
        }
    }

    // A connector's monitor with its description, which a screen's own picture follows
    // (Logic.screenKey).
    function monitorOf(screen) {
        const found = (DisplayService.monitors || []).find(item => item && item.name === screen)
        return found || { name: String(screen || ""), description: "" }
    }

    // screen: "" for all monitors (also clears per-monitor choices).
    function setWallpaper(path, screen) {
        if (screen && screen.length) {
            saveState(Logic.withScreen(state, monitorOf(screen), path, DisplayService.monitors))
            return
        }
        SettingsService.set("wallpaper.path", path)
        slideshowPath = ""
        if (Object.keys(state.screens).length) {
            let next = state
            for (const name of Object.keys(state.screens)) next = Logic.withScreen(next, name, "")
            saveState(next)
        }
    }

    // Nothing for a moment at a start (Logic.pathFor): until wallpapers.json and the folder
    // are read it is not known whether a screen has its own wallpaper and whether it is there.
    function currentFor(screen) {
        return Logic.pathFor(state, monitorOf(screen), current, images, imagesReady, stateLoaded, DisplayService.monitors)
    }
    function hasOwn(screen) { return Logic.screenKey(state, monitorOf(screen), DisplayService.monitors) !== null }
    function resetScreen(screen) { saveState(Logic.withScreen(state, monitorOf(screen), "", DisplayService.monitors)) }
    function isFavourite(path) { return state.favourites.indexOf(path) >= 0 }
    function toggleFavourite(path) { saveState(Logic.toggleFavourite(state, path)) }
    // Written only when it changes.
    function setPickerFilter(key) {
        const next = Logic.withPickerFilter(state, key)
        if (next.pickerFilter !== pickerFilter) saveState(next)
    }

    function saveState(next) {
        state = next
        fileText = JSON.stringify(next, null, 2) + "\n"
        stateFile.setText(fileText)
    }

    // wallpapers.json as last read or written: the watch reads back every write of our own,
    // and parsing it again would rerun every tile's marks and every currentFor() per click.
    // Another program's write is a different text and loads.
    property string fileText: ""

    function load() {
        const text = stateFile.text()
        // Our own write coming back, also before the first read (no file at start).
        if (fileText.length && text === fileText) {
            stateLoaded = true
            return
        }
        // An empty read during a file replacement keeps the current state.
        if (stateLoaded && !text.trim().length) return
        fileText = text
        state = Logic.parseState(text)
        stateLoaded = true
    }

    // Copies chosen images into the wallpaper folder (KDE file dialog).
    function importImages() {
        if (!importProc.running) importProc.running = true
    }

    // Another folder, from the KDE folder dialog or from the recent list.
    // The FolderListModels follow `folder` on their own.
    function chooseFolder() {
        if (!chooseProc.running) chooseProc.running = true
    }
    function setFolder(path) {
        const value = Logic.contractHome(String(path || "").trim(), Paths.home)
        if (!value.length || value === "~") return false
        const recent = Logic.addRecentFolder(SettingsService.value("wallpaper.recentFolders"),
                                             Logic.contractHome(folder, Paths.home))
        return SettingsService.setAll({ "wallpaper.folder": value, "wallpaper.recentFolders": Logic.addRecentFolder(recent, value) })
    }
    function useDefaultFolder() {
        SettingsService.set("wallpaper.folder", "")
    }

    // screen: from that monitor's wallpaper, for that monitor alone; "" or none for all.
    function next(step, screen) {
        const list = images
        if (!list.length) return
        const one = !!screen && screen.length > 0
        const from = one ? currentFor(screen) : current
        const base = from.length ? list.indexOf(from) : -1
        const index = (base + (step || 1) + list.length) % list.length
        if (one) setWallpaper(list[index], screen)
        else if (slideshow) slideshowPath = list[index]
        else setWallpaper(list[index], "")
    }

    FileView {
        id: stateFile
        path: Paths.configDir + "/wallpapers.json"
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onLoaded: root.load()
        // No file yet is an empty state, and a known one: the screens wait for it
        // (currentFor).
        onLoadFailed: root.stateLoaded = true
        onFileChanged: reload()
    }

    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Paths.home + "/.config") + "/user-dirs.dirs"
        printErrors: false
        watchChanges: true
        onLoaded: { root.picturesDir = Logic.picturesDir(text(), Paths.home); root.userDirsRead = true }
        onLoadFailed: root.userDirsRead = true
        onFileChanged: reload()
    }

    Process {
        id: chooseProc
        stderr: ErrorLog { label: "WallpaperService.chooseProc" }
        // kdialog through launch-app.sh, for the session's environment; a scope keeps its
        // stdout, which is the answer.
        command: [Paths.script("launch-app.sh"), "org.kde.kdialog", "kdialog", "--title", "Wallpaper folder", "--getexistingdirectory", root.folder]
        stdout: StdioCollector {
            onStreamFinished: { const path = text.trim(); if (path.length) root.setFolder(path) }
        }
    }

    Process {
        id: importProc
        stderr: ErrorLog { label: "WallpaperService.importProc" }
        command: ["sh", "-c", "mkdir -p \"$1\" && \"$2\" org.kde.kdialog kdialog --title 'Add wallpapers' --multiple --separate-output --getopenfilename \"$HOME\" 'Images (*.png *.jpg *.jpeg *.webp)' | while IFS= read -r file; do [ -f \"$file\" ] && cp -n -- \"$file\" \"$1\"/; done", "sh", root.folder, Paths.script("launch-app.sh")]
    }

    readonly property var imageFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.PNG", "*.JPG", "*.JPEG", "*.WEBP"]

    // Whether the folder has been read once (the folder, its subfolders and each one's list),
    // or 2 s for a folder that never answers. Until then a screen's own wallpaper is not
    // known to be there (currentFor).
    property bool imagesReady: false
    function checkReady() {
        if (imagesReady || !folder.length) return
        if (folderModel.status !== FolderListModel.Ready || !Logic.listsFolder(folderModel.folder, folder)) return
        if (subfolders.every(path => subfolderImages[path] !== undefined)) imagesReady = true
    }
    Timer {
        interval: 2000
        running: root.folder.length > 0 && !root.imagesReady
        onTriggered: root.imagesReady = true
    }

    // The wallpaper folder and its subfolders, one level deep, one watching FolderListModel
    // per folder rather than a `find`: a subfolder is a group (the picker's chips), a folder
    // inside it is not looked at. One model lists both images and subfolders (name filters
    // apply to files only), so a new subfolder appears as a chip without a restart.
    FolderListModel {
        id: folderModel
        folder: Logic.folderUrl(root.folder)
        nameFilters: root.imageFilters
        showDirs: true
        showDotAndDotDot: false
        sortField: FolderListModel.Name
        onStatusChanged: if (status === FolderListModel.Ready) root.rebuildSubfolders()
        onCountChanged: root.rebuildSubfolders()
    }

    property var subfolders: []
    function rebuildSubfolders() {
        const found = []
        // A model listing another folder than the one asked for lists the working directory
        // (FolderListModel's fallback for an empty or missing folder): ignored. A zip's
        // __MACOSX never makes a chip.
        if (Logic.listsFolder(folderModel.folder, root.folder))
            for (let i = 0; i < folderModel.count; ++i) {
                if (!folderModel.get(i, "fileIsDir")) continue
                const path = folderModel.get(i, "filePath")
                if (Logic.isGroupFolder(path)) found.push(path)
            }
        // Only when it changed: the same list would restart every Repeater and scan.
        if (found.length !== subfolders.length || found.some((path, i) => path !== subfolders[i]))
            subfolders = found
        root.refresh()
        root.checkReady()
    }

    // One model per subfolder, coming and going with the folders. `Instantiator`, not
    // `Repeater`: a Repeater needs a visual parent, and a Singleton has none.
    property var subfolderImages: ({})
    Instantiator {
        model: root.subfolders
        delegate: Item {
            id: watcher
            required property string modelData
            FolderListModel {
                id: inner
                folder: Logic.folderUrl(watcher.modelData)
                nameFilters: root.imageFilters
                showDirs: false
                sortField: FolderListModel.Name
                onStatusChanged: if (status === FolderListModel.Ready) watcher.collect()
                onCountChanged: watcher.collect()
            }
            function collect() {
                const found = []
                // Not the working directory's, for a subfolder gone before its model was made
                // (rebuildSubfolders).
                if (Logic.listsFolder(inner.folder, watcher.modelData))
                    for (let i = 0; i < inner.count; ++i) found.push(inner.get(i, "filePath"))
                const next = Object.assign({}, root.subfolderImages)
                next[watcher.modelData] = found
                root.subfolderImages = next
            }
            Component.onDestruction: {
                const next = Object.assign({}, root.subfolderImages)
                delete next[watcher.modelData]
                root.subfolderImages = next
            }
        }
    }
    onSubfolderImagesChanged: refresh()

    // `images` is the union of everything scanned: `pathFor` filters against it, so an image
    // the picker offers but this list lacks would silently fall back to something else.
    function refresh() {
        const result = []
        // Not the working directory's images (rebuildSubfolders).
        if (Logic.listsFolder(folderModel.folder, root.folder))
            for (let i = 0; i < folderModel.count; ++i)
                if (!folderModel.get(i, "fileIsDir")) result.push(folderModel.get(i, "filePath"))
        for (const name of subfolders)
            for (const path of subfolderImages[name] || []) result.push(path)
        // Only when it changed: a folder is read in steps, and a new list recomputes the
        // screens' wallpapers, rebuilds the picker's grid and restarts the thumbnail wait.
        if (result.length !== images.length || result.some((path, i) => path !== images[i]))
            images = result
        checkReady()
    }

    // ---- thumbnails ------------------------------------------------------------
    // The picker's and Settings' tiles load a small JPEG instead of the image: Qt cannot
    // decode a PNG at a reduced size (~170 ms per large PNG vs 1-2 ms per thumbnail).
    // scripts/wallpaper-thumbs.py makes each once, named by path, mtime, size and width; a
    // rerun over a known folder only stats and hashes, so it runs whenever the set of images
    // changes, before anyone opens the picker.
    readonly property string thumbDir: Paths.cacheDir + "/wallpaper-thumbs"
    // Twice the picker's tile, wider than the overview card's 480. Qt does not multiply a
    // raster sourceSize by the devicePixelRatio, so on a scale-2 screen tiles draw from this.
    readonly property int thumbWidth: Metrics.wallpaperPickerTile * 2
    // image -> thumbnail file, from the last run that finished.
    property var thumbs: ({})
    property bool thumbsQueued: false
    // The image list the last run was started with: the picker re-reads the folder as it
    // opens, and the same list again is no reason to run.
    property string thumbsRunFor: ""

    // A file url, or "" while the image has none (the tile loads the image).
    function thumbFor(path) { return Logic.thumbUrl(thumbs, path) }

    // Debounced: a folder is read in steps, and copying ten images in is ten count changes.
    // The configured image is looked for again too (`checkConfigured`).
    onImagesChanged: { thumbDelay.restart(); existsDelay.restart() }
    Timer { id: thumbDelay; interval: 2000; onTriggered: root.makeThumbs() }

    // One run at a time; a change during a run is picked up after it.
    function makeThumbs() {
        if (thumbProc.running) { thumbsQueued = true; return }
        const key = JSON.stringify(images)
        if (key === thumbsRunFor) return
        thumbsRunFor = key
        if (!images.length) { thumbs = ({}); return }
        // Niced: the first run over a new folder decodes every image.
        thumbProc.command = ["nice", "-n", "10", "python3", Paths.script("wallpaper-thumbs.py"),
                             "--cache", thumbDir, "--width", String(thumbWidth), "--"].concat(images)
        thumbProc.running = true
    }

    Process {
        id: thumbProc
        stderr: ErrorLog { label: "WallpaperService.thumbProc" }
        // Read once output and exit are both in, in either order. A failed run keeps the
        // thumbnails there are and is retried on the next change, even to the same list.
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        function finish() {
            if (!outputDone || exitCode < 0) return
            const found = exitCode === 0 ? Logic.parseThumbs(output) : null
            if (found) root.thumbs = found
            else root.thumbsRunFor = ""
            const sized = found ? Logic.parseThumbSizes(output) : null
            if (sized) root.takeSizes(sized)
            if (root.thumbsQueued) {
                root.thumbsQueued = false
                Qt.callLater(root.makeThumbs)
            }
        }
        stdout: StdioCollector { onStreamFinished: { thumbProc.output = text; thumbProc.outputDone = true; thumbProc.finish() } }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        onExited: code => { exitCode = code; finish() }
    }

    // ---- the pictures' sizes ---------------------------------------------------
    // image -> [width, height], for the desktop's decode: the helper reads each picture's
    // size with its thumbnail. Cached between starts, because the desktop decodes its first
    // picture before the first run is in; a wrong size after a run (a file replaced in place)
    // is decoded again (WallpaperLayer). `sizesRead` once the cache file answered.
    property var sizes: ({})
    property bool sizesRead: false
    property string sizesStored: ""
    function sizeOf(path) {
        return Object.prototype.hasOwnProperty.call(sizes, path) ? sizes[path] : null
    }
    // A run knows the scanned folder's pictures only. Those on the screens now keep their
    // size when not in it (a picture from elsewhere): dropped, the next start would decode
    // it uncropped, ~10 MB more per 4K screen (WallpaperLogic.needsRedecode).
    function takeSizes(found) {
        const merged = Object.assign({}, Logic.parseSizes(found) || {})
        for (const path of [current].concat(Object.values(state.screens))) {
            if (path && !Object.prototype.hasOwnProperty.call(merged, path) && sizeOf(path) !== null)
                merged[path] = sizeOf(path)
        }
        const text = Logic.sizesText(merged)
        if (text === Logic.sizesText(sizes)) return
        sizes = Logic.parseSizes(merged) || ({})
        // One write per run at most, and never from the file's own read.
        if (text !== sizesStored) {
            sizesStored = text
            sizesFile.setText(text)
        }
    }
    FileView {
        id: sizesFile
        path: Paths.cacheDir + "/wallpaper-sizes.json"
        atomicWrites: true
        printErrors: false
        onLoaded: {
            root.sizesStored = text()
            let stored = null
            try { stored = Logic.parseSizes(JSON.parse(text())) } catch (error) { stored = null }
            // A run that finished first knows better.
            if (stored && !Object.keys(root.sizes).length) root.sizes = stored
            root.sizesRead = true
        }
        onLoadFailed: root.sizesRead = true
    }

    // Not under the lock or with the screens off: each step decodes the full-size image on
    // every screen (and may run the accent pipeline) for nobody; the next interval after.
    Timer {
        interval: root.intervalMinutes * 60000
        running: root.slideshow && root.images.length > 1 && !LockStateService.unseen
        repeat: true
        onTriggered: root.next(1)
    }
}
