.pragma library
.import "../system/UserDirsLogic.js" as UserDirs
.import "../display/DisplayLogic.js" as DisplayLogic

// Per-monitor wallpapers, favourites and the picker's last chip (wallpapers.json). Unit tested.
// The file stays at version 1: `parseState` discards any other version, so a new key must read as
// empty when absent rather than bump it (`pickerFilter` reads as "", everything).

// `screens`: connector -> picture; `descriptions`: connector -> the monitor's description when it
// was chosen, so it follows the monitor as notch places and monitors.json do (`screenKey`). An entry
// written before has none and is matched by its connector.
function emptyState() {
    return { version: 1, screens: {}, descriptions: {}, favourites: [], pickerFilter: "" }
}

function isImagePath(path) {
    return typeof path === "string" && path.startsWith("/") && /\.(png|jpe?g|webp)$/i.test(path)
}

function parseState(text) {
    let data = null
    try { data = JSON.parse(text) } catch (error) { return emptyState() }
    if (!data || data.version !== 1) return emptyState()
    const state = emptyState()
    if (data.screens && typeof data.screens === "object")
        for (const name of Object.keys(data.screens))
            if (/^[A-Za-z0-9_.-]+$/.test(name) && isImagePath(data.screens[name])) state.screens[name] = data.screens[name]
    if (data.descriptions && typeof data.descriptions === "object")
        for (const name of Object.keys(state.screens))
            if (typeof data.descriptions[name] === "string" && data.descriptions[name].length)
                state.descriptions[name] = data.descriptions[name]
    if (Array.isArray(data.favourites)) {
        const seen = {}
        state.favourites = data.favourites.filter(path => isImagePath(path) && !seen[path] && (seen[path] = true))
    }
    state.pickerFilter = pickerFilterKey(data.pickerFilter)
    return state
}

// A screen as these take it: a monitor ({ name, description }) or a connector name alone.
function monitorOf(screen) {
    if (screen && typeof screen === "object") return { name: String(screen.name || ""), description: String(screen.description || "") }
    return { name: String(screen || ""), description: "" }
}

// The entry of `state.screens` that is this monitor's, or null: by description wherever both sides
// have one (DisplayLogic.matchKey, as the notch's places), so another desk's monitor on the same
// connector is another screen and a monitor back on another connector keeps its picture.
// `monitors`: the connected ones. Unit tested.
function screenKey(state, screen, monitors) {
    const entries = {}
    for (const name of Object.keys(state.screens)) entries[name] = { description: state.descriptions[name] || "" }
    return DisplayLogic.matchKey(entries, monitorOf(screen), monitors || [])
}

// The state with `screen`'s own picture (none: "" or no path), written under its connector now
// with its description; its entry under an older connector goes. Unit tested.
function withScreen(state, screen, path, monitors) {
    const next = parseState(JSON.stringify(state))
    const monitor = monitorOf(screen)
    const key = screenKey(next, monitor, monitors)
    for (const name of [key, monitor.name]) {
        if (name === null) continue
        delete next.screens[name]
        delete next.descriptions[name]
    }
    if (path) {
        next.screens[monitor.name] = path
        if (monitor.description.length) next.descriptions[monitor.name] = monitor.description
    }
    return next
}

function toggleFavourite(state, path) {
    const next = parseState(JSON.stringify(state))
    const index = next.favourites.indexOf(path)
    if (index >= 0) next.favourites.splice(index, 1)
    else if (isImagePath(path)) next.favourites.push(path)
    return next
}

// The shared wallpaper: the slideshow's image, then the configured one once it is known to exist (an
// image the folder lists, or its `test -f` answer, checkedPath; nothing meanwhile), so a configured
// file from another machine draws no failed decode. A missing one gives way to the folder's first image.
function currentPath(slideshowPath, configuredPath, images, checkedPath, missingPath) {
    if (slideshowPath) return slideshowPath
    const list = images || []
    if (configuredPath) {
        if (list.indexOf(configuredPath) >= 0) return configuredPath
        if (checkedPath !== configuredPath) return ""
        if (missingPath !== configuredPath) return configuredPath
    }
    return list.length ? list[0] : ""
}

// Wallpaper for one screen: its own choice if the file is still available. Until `stateRead`
// (default true) it is unknown whether the screen has a choice, until `settled` (the folder read,
// default true) whether it exists: "" meanwhile, which spares a decode of the shared picture and a
// cross-fade a moment later. A screen known to have no choice takes the shared one at once.
// `screen` and `monitors` as screenKey takes them.
function pathFor(state, screen, fallback, available, settled, stateRead, monitors) {
    const key = screenKey(state, screen, monitors)
    const own = key === null ? undefined : state.screens[key]
    if (stateRead === false) return ""
    if (own && (!available || available.indexOf(own) >= 0)) return own
    if (own && settled === false) return ""
    return fallback
}

// ---- folders -------------------------------------------------------------

// The subfolder an image sits in, relative to the wallpaper folder, "" directly in it. One level
// only: `root/nature/winter/ice.png` is "nature", the group you can see.
function groupOf(path, folder) {
    const full = String(path || "")
    const base = String(folder || "").replace(/\/+$/, "")
    if (!base.length || full.indexOf(base + "/") !== 0) return ""
    const rest = full.slice(base.length + 1)
    const cut = rest.indexOf("/")
    return cut < 0 ? "" : rest.slice(0, cut)
}

// The groups the picker offers: every subfolder that holds an image, sorted by name (an emptied
// folder would be a chip that selects nothing).
function groups(images, folder) {
    const found = []
    for (const path of images || []) {
        const name = groupOf(path, folder)
        if (name.length && found.indexOf(name) < 0) found.push(name)
    }
    return found.sort((a, b) => a.localeCompare(b))
}

// Basename without the extension: what the picker's search matches.
function baseName(path) {
    const file = String(path || "").split("/").pop()
    return file.replace(/\.(png|jpe?g|webp)$/i, "")
}

// The label of a wallpaper: the basename with underscores and dashes as spaces ("Desert_Color1.png"
// is "Desert Color1"), the one name the picker and Settings show. A name of only those keeps its stem.
function displayName(path) {
    const stem = baseName(path)
    const pretty = stem.replace(/[_-]+/g, " ").replace(/\s+/g, " ").trim()
    return pretty.length ? pretty : stem
}

// The picker's grid: favourites first, then the rest, each in the folder's order. `query` filters on
// the name. Unit tested. `filter` narrows it to one group ("" everything, "*favourites" the starred,
// else a subfolder) - a filter, not headings, so the grid stays one run of cells for the arrow keys.
// `folder` places a path in its group; left out, everything shows.
function pickerItems(images, favourites, query, filter, folder) {
    const marks = favourites || []
    const needle = String(query || "").trim().toLowerCase()
    const want = String(filter || "")
    const list = (images || []).filter(path => {
        // The label and the file's own name: "desert_c" still finds the
        // file the label calls "Desert Color1".
        if (needle.length && displayName(path).toLowerCase().indexOf(needle) < 0
                && baseName(path).toLowerCase().indexOf(needle) < 0) return false
        if (!want.length) return true
        if (want === FAVOURITES) return marks.indexOf(path) >= 0
        return groupOf(path, folder) === want
    })
    const starred = list.filter(path => marks.indexOf(path) >= 0)
    const rest = list.filter(path => marks.indexOf(path) < 0)
    return starred.concat(rest).map(path => ({ path: path, name: displayName(path),
                                               favourite: marks.indexOf(path) >= 0,
                                               group: groupOf(path, folder) }))
}

// The favourites chip is not a folder, and a folder could be called
// "favourites", so it is spelled with a character a path cannot contain.
var FAVOURITES = "*favourites"

// The chips above the grid: everything, the starred ones when there are any,
// then one per subfolder. `key` is what `pickerItems` takes as its filter.
function pickerFilters(images, favourites, folder) {
    const result = [{ key: "", label: "All" }]
    if ((favourites || []).length) result.push({ key: FAVOURITES, label: "Favorites" })
    for (const name of groups(images, folder)) result.push({ key: name, label: name })
    return result
}

// ---- the picker's last chip --------------------------------------------------
// The picker opens on the chip chosen last. Kept in wallpapers.json, not settings.json: a chip click is
// not a settings change for the undo history.

// A stored chip: "", FAVOURITES or one folder name (no "/", no NUL - nothing
// a subfolder's name can hold); anything else reads as everything.
function pickerFilterKey(value) {
    const key = typeof value === "string" ? value : ""
    if (key === FAVOURITES) return key
    return key.length <= 255 && !/[\/\x00]/.test(key) && key !== "." && key !== ".." ? key : ""
}

function withPickerFilter(state, key) {
    const next = parseState(JSON.stringify(state))
    next.pickerFilter = pickerFilterKey(key)
    return next
}

// Whether the picker offers a chip right now; everything ("") always is.
function offersFilter(filters, key) {
    const want = String(key || "")
    return !want.length || (filters || []).some(entry => !!entry && entry.key === want)
}

// The chip the picker opens on: the remembered one while it is offered, else everything.
function openingFilter(remembered, filters) {
    return offersFilter(filters, remembered) ? String(remembered || "") : ""
}

// The chip once the chips changed while the picker is open. `awaited`: a remembered chip the open
// could not show yet (the folders are read in steps at a start), taken as soon as it is offered.
// Otherwise the chip shown stays while offered, else falls back to everything.
function filterAfterChange(current, filters, awaited) {
    const waiting = String(awaited || "")
    if (waiting.length && offersFilter(filters, waiting)) return waiting
    return offersFilter(filters, current) ? String(current || "") : ""
}

// Index after moving `delta` places in a grid of `columns`. Left and right walk
// the whole list, up and down move by a row and stop at the ends, so the
// selection never jumps to the far side. Unit tested.
function moveIndex(index, delta, count, columns) {
    if (count <= 0) return 0
    const cols = Math.max(1, columns)
    const current = Math.max(0, Math.min(count - 1, index))
    if (delta === -1 || delta === 1) return Math.max(0, Math.min(count - 1, current + delta))
    const target = current + (delta / Math.abs(delta)) * cols
    return target < 0 || target >= count ? current : target
}

// ---- the folder --------------------------------------------------------------
// ~/.config/user-dirs.dirs → the pictures directory, "" when it does not say
// (services/system/UserDirsLogic.js reads the file's syntax).
function picturesDir(text, home) {
    return UserDirs.userDir(text, "PICTURES", home)
}

// The folder when the setting is empty: "Desktop" inside the pictures directory (~/Bilder on a
// German system).
function defaultFolder(pictures, home) {
    return (pictures || String(home || "") + "/Pictures") + "/Desktop"
}

// A local path as a file: url for FolderListModel, each segment encoded: "#", "?" or "%2F" in a
// name would read as fragment, query or escape. Works for a file just the same.
function folderUrl(path) {
    const value = String(path || "")
    if (!value.length) return ""
    return "file://" + value.split("/").map(encodeURIComponent).join("/")
}

// Whether a FolderListModel lists `path`: its `folder` reads back the url it was given, except where
// Qt put it in the working directory instead (a folder empty or missing as the model is made). Compared
// decoded, as the url may come back with "Ü" or a space unescaped.
function listsFolder(modelFolder, path) {
    const plain = value => value.length > 1 ? value.replace(/\/+$/, "") : value
    const want = plain(String(path || ""))
    if (!want.length) return false
    let have = ""
    try { have = decodeURIComponent(String(modelFolder || "")) } catch (error) { return false }
    return have.indexOf("file://") === 0 && plain(have.slice(7)) === want
}

// Whether a subfolder can be a group (a chip): not a hidden one, and not the
// __MACOSX a zip leaves behind, which holds only hidden "._" files.
function isGroupFolder(path) {
    const name = String(path || "").replace(/\/+$/, "").split("/").pop()
    return name.length > 0 && name.charAt(0) !== "." && name !== "__MACOSX"
}

// ---- thumbnails ----------------------------------------------------------------
// scripts/wallpaper-thumbs.py answers {"thumbs": {image: thumbnail}}. Anything
// else is null (keep what is there); an entry that is not an image path mapped
// to an absolute .jpg is dropped, since it becomes an Image url.
function parseThumbs(text) {
    let data = null
    try { data = JSON.parse(String(text || "")) } catch (error) { return null }
    const thumbs = data && data.thumbs
    if (!thumbs || typeof thumbs !== "object" || Array.isArray(thumbs)) return null
    const result = {}
    for (const path of Object.keys(thumbs)) {
        const thumb = thumbs[path]
        if (isImagePath(path) && typeof thumb === "string" && /^\/.+\.jpg$/.test(thumb)) result[path] = thumb
    }
    return result
}

// The thumbnail's url for an image, "" while it has none; encoded like
// folderUrl, because the cache lives under a home that may hold a "#".
function thumbUrl(thumbs, path) {
    const thumb = thumbs && Object.prototype.hasOwnProperty.call(thumbs, path) ? thumbs[path] : ""
    return thumb ? folderUrl(thumb) : ""
}

// ---- the picture's size and the desktop's decode ------------------------------
// `sourceSize` with PreserveAspectCrop alone decodes the picture to *cover* the screen and keeps what
// the crop cuts off (in RAM and on the GPU). With the picture's own size, `sourceClipRect` keeps only
// the screen's part, and a picture smaller than the screen is not enlarged on decode.

// {"sizes": {image: [width, height]}} from scripts/wallpaper-thumbs.py, or
// a sizes file the service kept: { image: [width, height] } for image paths
// with two whole sizes; null when it is no such map (keep what is there).
function parseSizes(value) {
    if (!value || typeof value !== "object" || Array.isArray(value)) return null
    const result = {}
    for (const path of Object.keys(value)) {
        const size = value[path]
        if (!isImagePath(path) || !Array.isArray(size) || size.length !== 2) continue
        const width = Number(size[0]), height = Number(size[1])
        if (Number.isInteger(width) && Number.isInteger(height) && width > 0 && height > 0
                && width <= 65535 && height <= 65535)
            result[path] = [width, height]
    }
    return result
}

// The helper's answer: its "sizes", or null while it gives none (a run that
// failed, or a helper from before sizes).
function parseThumbSizes(text) {
    let data = null
    try { data = JSON.parse(String(text || "")) } catch (error) { return null }
    return data && typeof data === "object" ? parseSizes(data.sizes) : null
}

// A sizes map as the file keeps it: sorted, so the same sizes are the same
// text and an unchanged run writes nothing.
function sizesText(sizes) {
    const map = parseSizes(sizes) || {}
    const sorted = {}
    for (const path of Object.keys(map).sort()) sorted[path] = map[path]
    return JSON.stringify(sorted) + "\n"
}

// How the desktop decodes a picture of `natural` [width, height] for a screen of `screenWidth` x
// `screenHeight` px: { width, height } for `sourceSize`, `clip` (in the scaled picture's pixels) or
// null, and what it was worked out from (`natural`, `screen`). Without a known size, the screen's.
// Qt scales by max(sw / w, sh / h) and rounds, so asking for the picture's cover size decodes the same
// pixels as asking for the screen's and keeps the clip inside the picture even when the known size is
// wrong (a file replaced in place); with the screen's size the clip could run past the edge (black).
function decodeGeometry(natural, screenWidth, screenHeight) {
    const W = Math.max(0, Math.round(Number(screenWidth) || 0))
    const H = Math.max(0, Math.round(Number(screenHeight) || 0))
    const size = parseSizes({ "/x.png": natural })
    const known = size ? size["/x.png"] : null
    const plain = { width: W, height: H, clip: null, natural: null, screen: [W, H] }
    if (!known || W <= 0 || H <= 0) return plain
    const w = known[0], h = known[1]
    const ratio = Math.max(W / w, H / h)
    if (ratio < 1) {
        const scaledWidth = Math.round(w * ratio), scaledHeight = Math.round(h * ratio)
        const clipWidth = Math.min(W, scaledWidth), clipHeight = Math.min(H, scaledHeight)
        return { width: scaledWidth, height: scaledHeight, natural: [w, h], screen: [W, H],
                 clip: { x: Math.floor((scaledWidth - clipWidth) / 2), y: Math.floor((scaledHeight - clipHeight) / 2),
                         width: clipWidth, height: clipHeight } }
    }
    // Not larger than the file: the screen's shape cut from the picture as it is, scaled up where drawn.
    const clipWidth = Math.max(1, Math.min(w, Math.round(h * W / H)))
    const clipHeight = Math.max(1, Math.min(h, Math.round(w * H / W)))
    return { width: w, height: h, natural: [w, h], screen: [W, H],
             clip: { x: Math.floor((w - clipWidth) / 2), y: Math.floor((h - clipHeight) / 2),
                     width: clipWidth, height: clipHeight } }
}

// Whether the picture on screen, decoded as `shown`, must be decoded again for `wanted` (both
// decodeGeometry): the screen's pixels or the picture's size changed. A size only learnt now is no
// reason (a second decode at a start for the few MB the crop saves).
function needsRedecode(shown, wanted) {
    if (!shown || !wanted) return false
    const same = (a, b) => !!a && !!b && a[0] === b[0] && a[1] === b[1]
    if (!same(shown.screen, wanted.screen)) return true
    return !!shown.natural && !!wanted.natural && !same(shown.natural, wanted.natural)
}

// ---- the displays ------------------------------------------------------------
// The "Set it on" choice: every display, then each one as Settings > Displays numbers them
// ("1 · eDP-1"); a screen without a number (0) keeps its bare name, last. `numberOf(name)` is
// DisplayService.displayNumber.
function screenChoices(names, numberOf) {
    const number = name => {
        const value = typeof numberOf === "function" ? Math.round(Number(numberOf(name))) : 0
        return isFinite(value) && value > 0 ? value : 0
    }
    const rank = screen => screen.number > 0 ? screen.number : Number.MAX_SAFE_INTEGER
    const screens = (names || []).map(name => String(name || "")).filter(name => name.length)
        .map(name => ({ name: name, number: number(name) }))
        .sort((a, b) => rank(a) - rank(b))
    return [{ value: "", label: "All displays" }].concat(screens.map(screen => ({
        value: screen.name, label: screen.number > 0 ? screen.number + " \u00b7 " + screen.name : screen.name })))
}

// "/home/a/x" → "~/x", so the setting survives a renamed home.
function contractHome(path, home) {
    const value = String(path || "")
    const base = String(home || "")
    if (base.length && value === base) return "~"
    return base.length && value.indexOf(base + "/") === 0 ? "~" + value.slice(base.length) : value
}

// The recently used folders, newest first, as the comma string
// SettingsService can store (a list would come back as {"0": ...}).
var RECENT_MAX = 5

function recentFolders(text) {
    const seen = {}
    return String(text || "").split(",").map(item => item.trim())
        .filter(item => item.length && !seen[item] && (seen[item] = true)).slice(0, RECENT_MAX)
}

function addRecentFolder(text, folder) {
    const value = String(folder || "").trim()
    if (!value.length || value.indexOf(",") >= 0) return recentFolders(text).join(",")
    return [value].concat(recentFolders(text).filter(item => item !== value)).slice(0, RECENT_MAX).join(",")
}
