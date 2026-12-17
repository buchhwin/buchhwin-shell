.pragma library

// The tray widget (shell/widgets/TrayWidget.qml) and the menu it opens out of an icon
// (shell/popups/TrayMenuPopup.qml). Pure functions, unit tested in TrayWidgetTest.qml. Items asking
// for attention get a dot.

// What an item is called: its tooltip's title, its title, or its id.
function label(item) {
    if (!item) return ""
    return String(item.tooltipTitle || item.title || item.id || "")
}

// What a click with `button` ("left", "middle", "right") does: "activate",
// "secondary" or "menu" - or "" for nothing. An item that says it has only a
// menu opens it on any click; a right click without a menu is the item's
// own activation, which some applications (KDE Connect's) use for their
// window.
function clickAction(button, onlyMenu, hasMenu) {
    if (button === "right") return hasMenu ? "menu" : "activate"
    if (button === "middle") return "secondary"
    if (onlyMenu) return hasMenu ? "menu" : ""
    return "activate"
}

// Where a layer surface sits on its screen, from its anchors and margins as wlr-layer-shell places
// it: against an anchored edge, centred along an axis anchored on neither or both sides (stretched,
// the margin its offset). The widget maps an icon into its window and adds this to open the menu below
// it - it cannot see the origin its host reports, and a bottom bar's window is not at the screen's top.
function surfaceOrigin(anchors, margins, size, screenSize) {
    const a = anchors || {}
    const m = margins || {}
    const width = Number(size && size.width) || 0
    const height = Number(size && size.height) || 0
    const screenWidth = Number(screenSize && screenSize.width) || 0
    const screenHeight = Number(screenSize && screenSize.height) || 0
    const along = (start, end, before, after, length, room) =>
        start ? (Number(before) || 0)
            : end ? room - length - (Number(after) || 0)
            : Math.round((room - length) / 2)
    return {
        x: along(a.left, a.right, m.left, m.right, width, screenWidth),
        y: along(a.top, a.bottom, m.top, m.bottom, height, screenHeight)
    }
}

// Which edge a surface hangs from: "top", "bottom", "left" or "right" for a bar, the notch or the
// dock, "" for one anchored on every side or on none.
function surfaceEdge(anchors) {
    const a = anchors || {}
    if (a.top && !a.bottom) return "top"
    if (a.bottom && !a.top) return "bottom"
    if (a.left && !a.right) return "left"
    if (a.right && !a.left) return "right"
    return ""
}

// The panel's arguments for a menu opened out of the icon at `rect` (screen coordinates): it grows
// out of the icon. In a bar or the notch (`barAtEdge`: one is on the edge the surface hangs from) the
// panel keeps its own place across it, as a pill's popup does (Pill.open); anywhere else it goes below
// the icon, or above it in the lower half of the screen.
function menuArgs(rect, screenHeight, gap, screenName, edge, barAtEdge) {
    const args = { originX: rect.x, originY: rect.y, originWidth: rect.width, originHeight: rect.height }
    if (edge === "left" || edge === "right") {
        args.anchorY = rect.y + rect.height / 2
    } else {
        args.anchorX = rect.x + rect.width / 2
        if (!(barAtEdge === true && (edge === "top" || edge === "bottom"))) {
            const lower = screenHeight > 0 && rect.y + rect.height / 2 > screenHeight / 2
            if (lower) args.anchorBottom = rect.y - gap
            else args.anchorTop = rect.y + rect.height + gap
        }
    }
    if (screenName) args.onScreen = screenName
    return args
}
